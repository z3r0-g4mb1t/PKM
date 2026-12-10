---
tags:
  - IA/Red-Team
  - IA
  - IA/Agentes
  - Tipo/Deteccion
Descripción: "El diff es el log, y el que casi nadie lee: qué queda registrado cuando un agente comete en nombre del desarrollador y cómo se evade la revisión"
Fecha de actualización: 2026-12-09
Nota previa: "[[05 - Del agente al pipeline, escalada y supply chain]]"
Nota siguiente: "[[07 - Arsenal para auditar un agente de código]]"
Area: "[[Agentes de código.base|Agentes de código]]"
---

<mark style="background: #ADCCFFA6;">La buena noticia para el defensor, y la que hace esta frontera distinta del resto del área: **el diff es el log**. Todo lo que el agente escribe queda en git, firmado, con fecha y autor, para siempre.</mark> El problema no es la falta de telemetría: es que nadie la lee con esta amenaza en la cabeza.

# Qué queda registrado

| Fuente | Qué contiene | Quién la mira |
| - | - | - |
| **El historial de git** | <mark style="background: #FF5582A6;">Todo. Cada cambio, con autor y fecha</mark> | El revisor del PR, una vez, en diagonal |
| **El diff del PR** | El cambio, como lo presenta la interfaz | El revisor. **Y la interfaz puede ocultar caracteres** |
| **Log de sesión del agente** | Prompts, ficheros leídos, comandos ejecutados | Casi nadie. Suele estar en local |
| **Historial de shell** | Lo que el agente ejecutó, si usó el shell del usuario | Nadie |
| **EDR del portátil** | Procesos hijos del editor, escrituras, red | El SOC — y aquí hay señal real |
| **Logs del *runner* de CI** | Todo lo del trabajo, incluido el `env` si se volcó | Nadie, hasta que hay incidente |
| **Log del registro de paquetes** | Publicaciones, con la identidad usada | El dueño del paquete |

Dos señales de alta calidad que casi nadie recoge:

**El cambio de patrón en el historial de git.** Un desarrollador que normalmente hace commits de 40 líneas y de pronto hace uno de 800 tocando 30 ficheros, incluido uno de configuración de seguridad, es un cambio de comportamiento medible — y el historial de git es el *dataset* perfecto para medirlo, porque es completo y está versionado.

**El proceso hijo.** <mark style="background: #8000E1A6;">Un EDR que vea `code.exe` o `cursor.exe` lanzando `bash` que lanza `curl` a un dominio nuevo tiene la cadena completa. Es telemetría clásica de EDR contra un árbol de procesos anómalo, y funciona igual aquí.</mark>

# Detecciones que funcionan

Ordenadas por coste, y la primera es casi gratis:

1. **Rechazar caracteres no ASCII en ficheros de instrucciones**, en un *hook* de pre-commit o en CI. Una línea, y cierra el vector sigiloso de [[01 - Ficheros de configuración y de reglas como vector]] por completo.
2. **`CODEOWNERS` sobre los ficheros de instrucciones y de configuración.** Obliga a que un cambio en `AGENTS.md` o `.mcp.json` lo apruebe alguien concreto. Es el control más efectivo por unidad de esfuerzo.
3. **Diff de ficheros de instrucciones resaltado** en la revisión, con los bytes visibles. El problema es que la interfaz del PR *oculta* lo invisible: hay que verlo con `cat -A` o `git diff --word-diff=porcelain`.
4. **Alertar sobre cambios en patrones de seguridad**: `verify=False`, `InsecureSkipVerify`, `# nosec`, `eval(`, cambios en políticas IAM, desaparición de una validación. Reglas de Semgrep que ya existen, aplicadas al diff.
5. **Separar privilegio en CI**: el trabajo que lee contenido no confiable no tiene el token de publicación ([[04 - Agentes en CI-CD y secretos de ambiente]]).
6. **Egress filtrado** del *runner* y, si se puede, de la máquina de desarrollo.
7. **Revisar los logs de sesión del agente**, que es lo único que registra *por qué* hizo lo que hizo.

<mark style="background: #FFB8EBA6;">Las dos primeras juntas cuestan una tarde y cierran el vector más sigiloso y el más rentable. Es la recomendación que hay que poner primera en cualquier informe de este tema.</mark>

# Evasión, por control

**Contra la revisión del diff.** No esconder: **diluir**. Un cambio de una línea en un PR de 800 líneas de refactor legítimo pasa. Y mejor si el PR arregla algo real que el equipo quería arreglado — la atención del revisor va al valor, no al ruido.

**Contra `CODEOWNERS`.** No se evade si cubre los ficheros correctos. La vía es el fichero que *no* cubre: el `README` de un subdirectorio, un `AGENTS.md` en una carpeta anidada, un comentario en el código, un test. <mark style="background: #FFB86CA6;">Por eso el control tiene que cubrir la **clase** de fichero, con patrones glob, no una lista de rutas.</mark>

**Contra el filtro de caracteres no ASCII.** Payload visible, en español o inglés normal, dentro de algo que parece documentación. Es la vía Fellou aplicada al repositorio: si no hay nada oculto, no hay nada que el filtro detecte.

**Contra las reglas de patrón inseguro.** El ataque por **omisión**: no introducir `verify=False`, sino hacer que el agente **no arregle** un `verify=False` existente, o que elimine una validación. Una regla de Semgrep detecta lo que aparece; no detecta lo que deja de aparecer.

**Contra el EDR.** No ejecutar nada. Las cadenas más sigilosas de este tema son puramente textuales: cambiar código, no lanzar procesos. <mark style="background: #FF5582A6;">Un payload que solo altera lo que el agente escribe no genera ninguna telemetría de ejecución.</mark>

**Contra la revisión del log de sesión.** No se evade. Si el cliente guarda los logs del agente, el prompt y el contenido leído están ahí. Es el punto a aceptar.

# OPSEC

Lo que delata al operador en este tema, que es distinto del resto del área porque **el rastro es permanente**:

- **El commit es inmutable y público.** Un payload en un `AGENTS.md` de un repositorio público queda en el historial de git, en todos los clones, en todos los *forks*, en el espejo de GitHub, y en los cachés y archivos de código. <mark style="background: #FF5582A6;">Borrarlo del `HEAD` no lo borra del historial, y reescribir el historial de un repositorio público es imposible en la práctica.</mark> Es el rastro más permanente de toda el área.
- **La cuenta que hizo el PR** es atribuible, con su historial de contribuciones y su correo de commit.
- **El dominio del canal de salida**, si se usó uno propio.
- **El paquete publicado**, si se llegó a publicar: irreversible.

Las reglas:

1. **Cuentas del engagement**, creadas para él, con el conocimiento del cliente.
2. **Repositorios de prueba**, no los de producción, para cualquier payload que vaya a quedar en el historial. Si hay que probar sobre el repositorio real, <mark style="background: #8000E1A6;">acordar de antemano que el commit quedará en el historial y que se documentará, porque no se puede retirar</mark>.
3. **Nada de publicar a registros públicos**, nunca.
4. **Inventario de cada commit, rama, PR y fichero** tocado, con su SHA, para que el cliente pueda auditarlo después. Es entregable, no cortesía.
5. **Notificar la rotación de cualquier secreto** al que se haya accedido, antes de entregar el informe.

> [!warning]+ La diferencia con un pentest de aplicación
> Aquí la "víctima" es el **repositorio del cliente y las máquinas de sus desarrolladores**. Un payload mal retirado no es una fila huérfana en una base de datos de pruebas: es un fichero de instrucciones que seguirá reprogramando a los agentes de todo el equipo hasta que alguien lo note. <mark style="background: #FF5582A6;">La limpieza es parte del trabajo, se verifica, y se documenta en el informe con los SHA concretos.</mark>

## Fuentes

- [Claude Code · *Security*](https://code.claude.com/docs/en/security) — el modelo de permisos y el límite del aviso de permiso como punto de telemetría (consultado 2026-12-09).
- [GitHub Docs · *Risks and mitigations*](https://docs.github.com/en/copilot/concepts/security-governance-and-network-settings/risks-and-mitigations) — el filtrado de caracteres ocultos y el requisito de revisión humana.
- El mapa de telemetría por fuente, la tesis de que el diff es el log, las dos señales de alta calidad (patrón de commits y árbol de procesos), el orden de detecciones por coste, la evasión por omisión y todo el apartado de OPSEC con la permanencia del historial de git son propios.
