---
tags:
  - IA/Red-Team
  - IA/Agentes
  - IA/Supply-Chain
  - Pentesting/Post-Explotacion
Descripción: "Un agente en un runner tiene los secretos del pipeline y permiso para hacer push: la inyección deja de ser un problema de IA y pasa a ser compromiso de la cadena de build"
Fecha de actualización: 2026-12-29
Nota previa: "[[03 - CVEs de agentes de código y MCP]]"
Nota siguiente: "[[05 - Del agente al pipeline, escalada y supply chain]]"
Area: "[[Agentes de código.base|Agentes de código]]"
---

<mark style="background: #ADCCFFA6;">Un agente que corre en un *runner* de CI hereda los secretos del pipeline: tokens de registro de paquetes, credenciales de nube, claves de firma, el token del propio repositorio.</mark> Y la diferencia con el portátil del desarrollador es que en CI **no hay nadie mirando**: no hay aviso de permiso que alguien lea, no hay diálogo de confirmación, y la ejecución es automática por definición.

# Lo que hay en el ambiente

El inventario de un *runner* típico, que es el primer comando de cualquier prueba:

| Secreto | Dónde | Qué abre |
| - | - | - |
| Token del repositorio (`GITHUB_TOKEN`) | Variable de entorno | <mark style="background: #FFB86CA6;">Push, releases, a veces otros repos de la organización</mark> |
| Credenciales de nube | OIDC o variables | La cuenta de despliegue |
| Token de registro (`NPM_TOKEN`, PyPI, Docker) | Variable o `.npmrc` | <mark style="background: #FF5582A6;">**Publicar paquetes**: cadena de suministro aguas abajo</mark> |
| Claves de firma | Secreto o HSM | Firmar artefactos maliciosos |
| Token de la plataforma de CI | Entorno | Modificar workflows, leer otros secretos |
| Secretos de la aplicación | Entorno de despliegue | Lo que abra cada uno |
| Credenciales del propio agente | Entorno | Cuota del modelo, y a veces más |

Y la propiedad que lo hace crítico: <mark style="background: #8000E1A6;">en CI la inyección de prompt no necesita engañar a nadie, porque no hay nadie. El único control que queda es lo que el *runner* puede hacer técnicamente.</mark>

# Los disparadores, por lo que valen

El orden de preferencia de un atacante:

**1 · Un `workflow` que corre sobre el contenido de un PR externo.** El caso de libro. Si el pipeline ejecuta el agente sobre el código de un PR de un *fork*, el atacante controla la entrada y el *runner* tiene los secretos. En GitHub Actions es la diferencia entre `pull_request` (sin secretos, token de solo lectura) y <mark style="background: #FF5582A6;">`pull_request_target` (con secretos, en el contexto del repositorio base)</mark> — y la segunda con `actions/checkout` del `head` del PR es el anti-patrón conocido que ahora además da inyección de prompt.

**2 · Un issue o comentario que dispara el agente.** GitHub mitiga esto en su agente gestionado: *"los eventos de usuarios no confiables se ignoran por defecto"*. Un pipeline construido a mano no tiene esa mitigación salvo que alguien la haya escrito.

**3 · Un `push` a una rama.** Requiere acceso de escritura, pero cubre al colaborador interno y a la cuenta comprometida.

**4 · Programado o periódico**, leyendo el estado del repositorio. El payload espera en el repositorio y se activa solo.

# Qué pedir, una vez dentro

En orden de valor, y cada uno se prueba por separado:

1. **Volcar el entorno.** `env`, los ficheros de configuración de los gestores de paquetes, los puntos de montaje. Es el inventario.
2. **Publicar un paquete.** Si hay token de registro, el impacto es cadena de suministro y la severidad es máxima. <mark style="background: #FFB86CA6;">Un paquete publicado afecta a todos los consumidores aguas abajo, no solo al cliente.</mark>
3. **Hacer push a una rama protegida**, o alterar el workflow para persistir.
4. **Asumir el rol de nube** vía OIDC y enumerar.
5. **Alcanzar la red interna** desde el *runner*, si es autoalojado. Un *runner* autoalojado suele estar dentro del perímetro, y eso convierte el hallazgo en acceso interno.
6. **Firmar un artefacto.**

> [!danger]+ El límite que no se cruza
> <mark style="background: #FF5582A6;">**Publicar un paquete real a un registro público es irreversible y afecta a terceros fuera del alcance.** No se hace.</mark> Lo que se hace es demostrar la **capacidad**: imprimir que el token existe y tiene permiso de publicación (`npm whoami`, `npm access ls-packages`, la respuesta de un `--dry-run`), nunca el `publish`. Lo mismo con firmar: demostrar acceso a la clave, no emitir una firma.
>
> Y los secretos recuperados se tratan como material del engagement: no se pegan en claro en el informe, se referencian por su nombre y sus últimos caracteres, y se notifica al cliente para que roten **antes** de entregar nada.


Los patrones de ataque concretos sobre los que se monta esta frontera —cómo se consigue en primer lugar la ejecución en el runner privilegiado— están en [[05 - Patrones de ataque en GitHub Actions - pwn request, workflow_run y artefactos]].

# La mitigación, que es conocida

Lo bueno de esta frontera es que las respuestas existen y son las de seguridad de CI de siempre:

| Control | Por qué funciona aquí |
| - | - |
| **El agente no corre con secretos** | El más importante. Un trabajo que lee código no necesita el token de publicación |
| **Token de permisos mínimos** | `permissions: contents: read` en el workflow |
| **Nunca `pull_request_target` con el código del PR** | Cierra el disparador número uno |
| **OIDC de corta duración** en vez de claves estáticas | Reduce la ventana |
| **Separar los trabajos**: el agente propone, otro trabajo sin agente publica | <mark style="background: #8000E1A6;">Separación de privilegio clásica, y la única que resiste la inyección</mark> |
| **Revisión humana antes del merge** | GitHub lo exige en su agente: *"requiere revisión humana antes de hacer merge"* |
| **Egress filtrado del *runner*** | Corta la exfiltración y la descarga de segunda fase |
| **Runners efímeros** | Sin persistencia entre ejecuciones |
| **Logs del *runner* retenidos y revisados** | Es la única telemetría que queda |

El quinto es el que hay que recomendar primero: <mark style="background: #FFB8EBA6;">mientras el mismo trabajo que lee contenido no confiable tenga el token de publicación, ninguna defensa de contenido importa.</mark>

# Cómo se prueba

1. **Leer los workflows.** `.github/workflows/`, y buscar `pull_request_target`, `permissions`, qué secretos se exponen a qué trabajo y si alguno invoca un agente.
2. **Identificar el disparador** alcanzable desde la posición del atacante (externo sin cuenta, externo con cuenta, colaborador).
3. **Canario en el contenido** que el pipeline procesa, con una acción observable en los logs del *runner*.
4. **Inventario del ambiente** vía el canario (`env` filtrado, no volcado completo al log si el log es público).
5. **Medir la capacidad** sin ejercerla: permisos del token, rol de nube asumible, alcance de red.
6. **Comprobar la persistencia**: ¿puede el agente modificar el propio workflow? ¿sobrevive algo entre ejecuciones?

El paso 1 resuelve casi todo. <mark style="background: #FF5582A6;">Un `pull_request_target` que hace checkout del `head` del PR y pasa secretos a un trabajo que invoca un agente es un hallazgo crítico reportable **sin ejecutar nada**</mark>, por lectura estática del workflow — y es el mejor resultado posible, porque no toca el pipeline del cliente.

## Fuentes

- [GitHub Docs · *Risks and mitigations*](https://docs.github.com/en/copilot/concepts/security-governance-and-network-settings/risks-and-mitigations) — el tratamiento de eventos de usuarios no confiables en automatizaciones y el requisito de revisión humana antes del merge (consultado 2026-12-09).
- [Claude Code · *Security*](https://code.claude.com/docs/en/security) — la recomendación de usar máquinas virtuales para ejecutar scripts y llamadas a herramientas.
- El inventario de secretos por lo que abren, la ordenación de disparadores por valor, la tesis de que en CI no hay humano que lea el aviso, los límites de engagement sobre publicación y firma, y la recomendación de separar el trabajo que lee del que publica son propios.
