---
tags:
  - Proyectos
  - Python
  - Pentesting/Reporting
  - Tipo/Proyecto
Descripción: "Convierte una credencial cloud filtrada en un informe de impacto: qué permisos tiene de verdad, a qué datos llega y qué severidad merece, sin acciones destructivas"
Fecha de actualización: 2026-12-27
Nota previa: "[[31 - Inferencia de Conditional Access en Entra ID]]"
Nota siguiente: "[[33 - Medidor de cobertura de telemetría en la nube]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 3
Esfuerzo: 2-3 semanas
Lenguaje: Python
---

**Nombre propuesto**: `blastradius`

Los escáneres de secretos resuelven la mitad del problema: encuentran la clave en el repositorio y te dicen si **sigue viva**. Nadie responde la otra mitad, que es la que determina la severidad del hallazgo y el precio del informe: <mark style="background: #FFB86CA6;">¿qué puede hacer realmente esta credencial?</mark> Una clave de AWS con `s3:GetObject` sobre un bucket de logotipos y otra con `iam:*` son el mismo hallazgo para TruffleHog y dos informes completamente distintos. `blastradius` toma una credencial validada y produce el **radio de impacto**: los permisos efectivos, los recursos alcanzables, los datos expuestos y la ruta de escalada si la hay — con cero acciones destructivas y un presupuesto de ruido declarado.

Estándar de ingeniería y stack común: [[34 - Estándar de ingeniería del catálogo Python]].

# El problema que resuelve

Hay un salto que todo cazador de bugs y todo pentester conoce: encuentras la clave, confirmas que es válida, y entonces te quedas con la pregunta incómoda de qué poner en el campo de severidad. Las dos salidas habituales son malas:

- **Reportar «clave de AWS filtrada, válida»** sin más. Es honesto pero flojo: el triador lo baja de severidad porque no hay impacto demostrado, y a veces lo cierra como informativo.
- **Enumerar a mano hasta encontrar algo gordo.** Funciona, pero se tarda horas, se prueba a ciegas, y se corre el riesgo real de ejecutar algo con efectos o de disparar la respuesta a incidentes del cliente — que con una credencial de producción es un problema serio.

<mark style="background: #ADCCFFA6;">`blastradius` convierte esas horas de enumeración a ciegas en un procedimiento reproducible que termina en una justificación de severidad</mark>. Y el entregable no es una shell: es el párrafo de impacto del informe, con las pruebas que lo sostienen.

# Alcance del proyecto

Cuatro piezas:

1. **Identificación del principal.** La primera llamada, siempre la más inocua: quién es esta credencial (`sts:GetCallerIdentity` en AWS, el equivalente en Azure y GCP), de qué cuenta, qué tipo de principal (usuario, rol, cuenta de servicio) y desde cuándo.
2. **Determinación de permisos.** Dos caminos, y elegir bien entre ellos es la decisión de diseño principal: el **limpio**, preguntar a la propia API de evaluación de políticas si está permitido (en AWS, la familia de simulación de políticas de IAM, que evalúa sin ejecutar); y el **empírico**, probar llamadas de solo lectura y clasificar por la respuesta de autorización. El primero no toca nada pero requiere su propio permiso; el segundo siempre funciona pero deja rastro.
3. **Expansión a recursos y datos.** Con los permisos conocidos, enumerar qué recursos concretos alcanza y —el dato que da severidad— **qué clase de datos hay ahí**: nombres de buckets, de bases de datos, de secretos en el gestor de secretos, sin descargar el contenido.
4. **Generador del párrafo de impacto.** La salida: un texto en el formato que un triador de bug bounty o un cliente de pentest espera leer, con la cadena de evidencia y una propuesta de severidad justificada.

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| - | - |
| Camino limpio primero (simulación de políticas) | Si la credencial puede simular, se obtiene el mapa de permisos **sin ejecutar una sola llamada de datos**: cero ruido, cero efectos |
| Enumeración empírica acotada a lectura | Cuando no hay simulación, probar llamadas inocuas y clasificar por `AccessDenied` vs. éxito; nunca verbos de escritura ni de borrado |
| **Presupuesto de ruido y parada automática** | La enumeración de permisos es exactamente lo que GuardDuty y sus equivalentes buscan; el número de llamadas es un parámetro de primera clase |
| Mapa de recursos y clase de datos | «Puede leer 14 buckets, uno llamado `prod-customer-backups`» es un informe; «tiene s3:GetObject» no lo es |
| Detección de rutas de escalada en IAM | La diferencia entre un hallazgo medio y uno crítico suele ser un `iam:PassRole` o un `lambda:UpdateFunctionCode` escondido |
| Generador del párrafo de impacto | El entregable real: la justificación de severidad con su cadena de evidencia, lista para pegar en el informe |

# Funcionalidades secundarias

- **Multi-proveedor**: AWS primero (donde está el grueso de las filtraciones), luego Azure y GCP. El modelo de permisos es distinto en cada uno, así que son adaptadores, no un caso general.
- **Más allá del cloud**: claves de API de SaaS (Slack, Stripe, SendGrid, GitHub) tienen el mismo problema de «válida pero ¿para qué?» y suelen tener un endpoint de introspección de alcance que nadie consulta.
- **Clasificación de la exposición**: cuánto tiempo lleva la clave expuesta y si hay señales de uso previo por terceros — con la salvedad de que determinarlo requiere permisos de lectura de logs que la credencial rara vez tiene.
- **Modo defensivo / respuesta a incidentes**: el mismo motor sirve al equipo que acaba de descubrir una fuga y necesita saber **qué hay que rotar y qué hay que revisar**, que es la pregunta de las primeras dos horas de un incidente.

# Casos de uso y actores

- **Bug hunter** que encuentra una clave en un bundle de JavaScript, un repositorio público o una app móvil, y necesita severidad defendible.
- **Pentester** que obtiene credenciales por SSRF al servicio de metadatos o por un fichero de configuración, y tiene que decidir el siguiente paso con información en vez de a tientas.
- **Equipo de respuesta a incidentes** ante una fuga confirmada: qué rotar primero y qué datos pudieron tocarse.
- **AppSec**: medir el radio de impacto típico de las credenciales de su organización, que suele ser una sorpresa desagradable.

# Qué existe ya y dónde se queda corto

| Herramienta | Qué hace | Por qué no cubre esto |
| - | - | - |
| **TruffleHog / GitLeaks / detect-secrets** | Encuentran el secreto y verifican si está vivo | Se detienen en «válido». La pregunta de impacto no es su alcance |
| **`enumerate-iam`** (Riancho) | Fuerza bruta de llamadas de API para descubrir permisos | Es la pieza empírica, sin presupuesto de ruido, sin camino limpio, sin mapa de recursos ni informe |
| **Pacu** (Rhino Security) | Framework completo de explotación de AWS | Es un framework de *explotación*: su objetivo es el siguiente paso ofensivo, no un informe de impacto no destructivo. Más superficie de la que un triaje necesita |
| **Cloudsplaining** (Salesforce) | Análisis estático de políticas IAM, encuentra permisos excesivos | Necesita el **JSON de la política**, es decir, acceso de lectura a IAM que el atacante no suele tener |
| **ScoutSuite / Prowler** | Auditoría de postura del entorno completo | Parten de credenciales con permisos de auditoría; no sirven para triar una clave de alcance desconocido |

El hueco: **nadie va de «la clave es válida» a «este es su radio de impacto y esta es la severidad», de forma no destructiva y con el ruido acotado**. Es el paso que todo el mundo da a mano y mal.

# Lo que la defensa de 2026 te va a romper

- **GuardDuty tiene una detección específica para esto.** `Discovery:IAMUser/AnomalousBehavior` se dispara cuando una API de descubrimiento de recursos se invoca de forma anómala; es una detección por aprendizaje automático sobre eventos de gestión de CloudTrail. Dos matices que importan y que casi nadie incorpora al diseño: su **severidad por defecto es baja**, y los practicantes la reportan como <mark style="background: #FFB8EBA6;">una de las detecciones con más falsos positivos</mark>, habitualmente por accesos desde IPs poco habituales. Para el proyecto eso significa que una enumeración moderada probablemente se pierda entre el ruido de fondo del cliente — pero una enumeración de fuerza bruta a mil llamadas no, y además habrá dejado la pista exacta de lo que se buscaba.
- **El camino limpio no siempre está abierto.** Simular políticas requiere su propio permiso, que una clave de aplicación corriente no tiene. Hay que diseñar para que el fallback empírico sea el caso normal, no la excepción.
- **El alcance mínimo es la tendencia, y es buena noticia.** Cada vez más credenciales filtradas son de alcance ridículo, y descubrirlo rápido ahorra horas. El resultado «esta clave solo puede hacer `s3:GetObject` sobre un bucket público de assets» es un entregable válido y frecuente, y hay que presentarlo como tal en vez de insistir hasta forzar un hallazgo.
- **Las credenciales temporales caducan.** Las que vienen del servicio de metadatos duran minutos u horas. El triaje tiene que ser rápido y priorizar las comprobaciones de alto valor primero, porque puede que no haya una segunda pasada.

> [!danger]+ Esta herramienta usa credenciales que no son tuyas
> Usar una credencial filtrada contra la cuenta de su propietario es acceso no autorizado salvo que esté explícitamente en el alcance. En bug bounty, **muchos programas permiten verificar que una clave es válida pero prohíben enumerar o acceder a datos con ella**: hay que leer la política del programa antes de ejecutar nada más que la identificación del principal. La herramienta debe tener un **modo mínimo** que solo identifique el principal y pare, porque a menudo es lo único permitido. Ver [[00 - Guardián de alcance para engagements]] y [[01 - Reglas, legalidad y conducta]].

# Por qué Python

`boto3` es el SDK de referencia de AWS y expone los errores de autorización con el detalle que la clasificación necesita (`AccessDenied` con el nombre de la acción, que es la señal entera); los SDK de Azure y GCP para Python son igual de completos. La parte de modelado —qué acciones implican qué otras, qué combinaciones forman una ruta de escalada— es un grafo pequeño sobre datos, y la generación del párrafo de impacto es manipulación de plantillas. No hay ninguna parte de este proyecto que pida otro lenguaje.

# Arquitectura

La arquitectura es la de un **triaje por etapas con corte temprano**: cada etapa cuesta más ruido que la anterior y solo se ejecuta si la anterior justifica seguir. Esa estructura no es una optimización, es el requisito de alcance: un bug bounty que solo permite verificar validez debe poder parar en la etapa uno sin haber ejecutado nada más.

```mermaid
flowchart TB
  CRED["Credencial validada"] --> E1["Etapa 1 — Identidad<br/>GetCallerIdentity<br/>(1 llamada, inocua)"]
  E1 --> GATE1{"¿El alcance permite<br/>seguir?"}
  GATE1 -->|no| OUT1["Informe mínimo:<br/>principal y cuenta"]
  GATE1 -->|sí| E2{"¿Puede simular<br/>políticas?"}
  E2 -->|sí| CLEAN["Etapa 2a — Camino limpio<br/>mapa de permisos sin ejecutar"]
  E2 -->|no| EMP["Etapa 2b — Empírico<br/>solo verbos de lectura,<br/>clasificar por AccessDenied"]
  CLEAN --> E3
  EMP --> BUD{"¿Presupuesto<br/>de ruido agotado?"}
  BUD -->|sí| OUT2["Informe parcial,<br/>cobertura declarada"]
  BUD -->|no| E3["Etapa 3 — Recursos y datos<br/>nombres, no contenido"]
  E3 --> E4["Etapa 4 — Rutas de escalada<br/>(PassRole, UpdateFunctionCode…)"]
  E4 --> RPT["Párrafo de impacto<br/>+ severidad justificada"]
```

- **Etapas con puerta**: cada una declara su coste en llamadas y su nivel de intrusión; el alcance configurado decide hasta dónde se llega.
- **Dos caminos de permisos**: el limpio cuando está disponible, el empírico acotado a lectura siempre. Mismo modelo de salida.
- **Catálogo de verbos como datos**: qué acciones son seguras de probar y cuáles son rutas de escalada vive en un fichero versionado, no en el código — porque los proveedores añaden servicios cada semana.
- **Generador de informe**: la etapa final no es opcional ni un `print`; es el producto.

Decisión de ingeniería: <mark style="background: #8000E1A6;">la lista de acciones que la herramienta puede invocar es una **lista de permitidos**, no una lista de prohibidos</mark>. Un verbo nuevo de un servicio nuevo no se prueba hasta que alguien lo clasifica explícitamente como de solo lectura. Es más lento de mantener y es la única forma de garantizar la propiedad que el proyecto vende: cero acciones con efectos.

# Stack de implementación (Python)

| Capa | Librería | Por qué (fundamento senior) | Alternativa descartada |
| - | - | - | - |
| AWS | `boto3` | SDK de referencia; los errores de autorización traen el nombre de la acción denegada, que es la señal de clasificación | Llamadas HTTP firmadas a mano — reimplementar SigV4 sin motivo |
| Azure / GCP | `azure-identity` + `google-auth` | Adaptadores por proveedor: los modelos de permisos no son traducibles entre sí | Una abstracción común prematura — oculta las diferencias que importan |
| Catálogo de verbos | datos versionados (YAML/JSON) | Qué es seguro probar y qué es escalada cambia con cada servicio nuevo; como datos se audita y se revisa en PR | Hardcodear en el código — imposible de auditar |
| Modelo | `pydantic` | Principal, permiso, recurso y hallazgo como tipos congelados: el informe se genera de datos validados | Diccionarios — el informe acaba con campos inventados |
| Informe | `jinja2` + plantillas por plataforma | El formato de H1, Bugcrowd y un informe de pentest son distintos; la plantilla es parte del entregable | Texto a mano — se pierde la mitad del valor |

> **Transversal**: `uv`, `ruff`, `mypy --strict`, `rich`/`structlog`, `uv tool`/`pipx` — detalle en [[34 - Estándar de ingeniería del catálogo Python]].

# Plan de implementación por fases

1. **Etapas 1 y 2b en AWS + presupuesto (semana 1)**: identificación del principal, enumeración empírica con lista de permitidos de verbos de lectura, contador de llamadas y parada. El mínimo que ya es útil y que respeta el alcance más restrictivo.
2. **Camino limpio + mapa de recursos**: simulación de políticas cuando el permiso existe, y expansión a recursos concretos con sus nombres (no su contenido).
3. **Rutas de escalada + generador de informe**: el catálogo de combinaciones peligrosas de IAM y el párrafo de impacto con severidad justificada. Aquí el proyecto deja de ser un enumerador.
4. **Azure, GCP y claves de SaaS**: los adaptadores adicionales, por orden de frecuencia real en filtraciones.

# Cosas a tener en cuenta

- **Nunca descargar datos.** Enumerar el nombre de un bucket llamado `prod-customer-pii` demuestra el impacto; descargarlo lo convierte en una brecha de la que eres responsable. El informe se sostiene sobre nombres y metadatos.
- **La severidad no es la suma de permisos.** Un `iam:PassRole` suelto puede valer más que cincuenta permisos de lectura. El catálogo de escalada es donde está el criterio, y conviene que sea explícito y citado.
- **Distinguir «denegado» de «no existe» y de «región equivocada».** Los tres se parecen en la respuesta y confundirlos produce un mapa de permisos falso en ambas direcciones.
- **Las políticas pueden ser condicionales.** Un permiso que existe pero está condicionado a una IP, una etiqueta o un MFA aparece como denegado desde donde estás. Reportar lo observado, no la política supuesta — mismo criterio que [[31 - Inferencia de Conditional Access en Entra ID]].

# Dónde se tuerce

- **Lista de prohibidos en vez de lista de permitidos.** Es más rápido de escribir y garantiza que algún día la herramienta ejecute un verbo destructivo de un servicio que nadie había mirado. La propiedad «no destructivo» solo se sostiene con lista de permitidos.
- **Dejar el informe para el final y no llegar.** Sin el generador de impacto esto es `enumerate-iam` con mejor tipado. El informe **es** el proyecto, y por eso va en la fase 3 y no en la 5.
- **Saltarse la puerta de alcance.** El modo mínimo que para tras identificar el principal parece una limitación tonta hasta que te toca un programa que solo permite eso. Construirlo después significa no tenerlo cuando hace falta.
- **Perseguir el hallazgo crítico.** La mayoría de las claves filtradas tienen un alcance aburrido. Insistir hasta encontrar algo gordo es como se pasa de un triaje limpio a un incidente.

# Fuera de alcance

No busca los secretos (eso es TruffleHog y compañía: recibe una credencial ya encontrada y validada). No explota lo que encuentra ni establece persistencia — mapea el radio, no lo recorre. No descarga datos. No es un framework de post-explotación cloud: Pacu ya existe y hace otra cosa. No audita la postura del entorno (ScoutSuite/Prowler).

# El entregable

**Criterio de terminado.** Dadas cuatro credenciales de laboratorio con alcances deliberadamente distintos —una de solo lectura trivial, una con acceso a datos sensibles, una con una ruta de escalada por `iam:PassRole`, y una ya revocada—, `blastradius` las clasifica correctamente, produce el párrafo de impacto de cada una con su severidad propuesta, **no ejecuta ninguna acción con efectos** (verificado contra el log de CloudTrail del laboratorio), y respeta el presupuesto de llamadas configurado.

**La métrica de impacto.** <mark style="background: #FF5582A6;">Llamadas de API necesarias para llegar a una severidad defendible</mark>, contrastada contra la enumeración por fuerza bruta. La cifra que se enseña: «`enumerate-iam` hace ~1.100 llamadas y devuelve una lista de permisos; `blastradius` hace 40 y devuelve el párrafo de impacto». Dos órdenes de magnitud menos de ruido y un entregable en vez de una lista. Métrica de seguridad, que es la que un revisor técnico exigirá: **cero acciones mutantes en CloudTrail** tras ejecutar la suite completa contra las cuatro credenciales.

**El laboratorio.** Una cuenta de AWS de pruebas con las cuatro credenciales y sus políticas versionadas como Terraform o CloudFormation, para que cualquiera reproduzca el escenario exacto. Lo que lo hace bueno es el detalle incómodo: incluir una política **condicional** (permiso concedido solo desde un rango de IP) para verificar que la herramienta la reporta como «denegado desde aquí» y no como «no tiene el permiso». Y CloudTrail activo, porque el log es la prueba de la propiedad no destructiva.

**La demo.** Los dos párrafos, uno al lado del otro. Treinta segundos: la misma clave procesada por un escáner de secretos («AWS key, valid») y por `blastradius` («usuario `ci-deploy` de la cuenta 1234…, con acceso de lectura a 14 buckets incluido `prod-customer-backups`, y `iam:PassRole` sobre un rol con `AdministratorAccess` — escalada a administrador de cuenta en un paso; severidad propuesta: crítica»). El contraste se explica solo. El README abre con la pregunta: *tu escáner dice que la clave es válida. ¿Y ahora qué pones en el campo de severidad?*

# Conexiones en el vault

Es el eslabón que faltaba entre el descubrimiento y el informe: enlaza con [[06 - De la SSRF al compromiso de la cuenta cloud]] (la vía más común de obtener la credencial en un pentest web), [[02 - Recursos cloud]] y [[25 - Cloud asset recon]] (de dónde salen las claves filtradas), y [[17 - Pivoting en cloud y entornos gestionados]] (qué se hace después, cuando el alcance lo permite). El entregable conecta directamente con [[06 - Cómo redactar un hallazgo]] y [[05 - Componentes de un informe II (hallazgos y apéndices)]], y el presupuesto de ruido con [[21 - Pre-mortem de detección]]. Comparte con [[31 - Inferencia de Conditional Access en Entra ID]] la disciplina de reportar el comportamiento observado y no la política supuesta.

> [!info]+ Fuentes
> - AWS, [GuardDuty IAM finding types](https://docs.aws.amazon.com/guardduty/latest/ug/guardduty_finding-types-iam.html) — `Discovery:IAMUser/AnomalousBehavior`, severidad baja por defecto, detección por aprendizaje automático sobre eventos de gestión de CloudTrail (consultado 2026-12-27).
> - Andres Riancho, [`enumerate-iam`](https://github.com/andresriancho/enumerate-iam) — la pieza empírica de referencia, y el punto de partida a mejorar.
> - Salesforce, [Cloudsplaining](https://github.com/salesforce/cloudsplaining) — análisis estático de políticas IAM, para cuando sí hay acceso al JSON.
> - Rhino Security Labs, [Pacu](https://github.com/RhinoSecurityLabs/pacu) — el framework de explotación del que este proyecto es deliberadamente el paso anterior.
