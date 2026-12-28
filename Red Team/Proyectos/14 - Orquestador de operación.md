---
tags:
  - Proyectos
  - Go
  - Pentesting
  - Tipo/Proyecto
Descripción: "Une el guardián de alcance, el registro de operación y el cartógrafo de red en un plano de control que correlaciona cada acción y responde al deconflicting en segundos"
Fecha de actualización: 2026-12-28
Nota previa: "[[13 - Explotador de condiciones de carrera]]"
Nota siguiente: "[[15 - Implante C2 con OPSEC medible]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 5
Esfuerzo: 6-8 semanas
Lenguaje: Go
---

**Nombre propuesto**: `overwatch`

Los proyectos 00, 01 y 06 resuelven por separado tres problemas de todo engagement: no salirte del alcance, no perder el registro de lo que hiciste, y no operar a ciegas por la red interna. Pero en un engagement real <mark style="background: #ADCCFFA6;">esos tres no son independientes</mark>: cada acción ocurre **desde** un punto de la red, **contra** un destino, y queda **registrada**. Tenerlos en tres herramientas que no comparten estado es tener tres cuadernos que no se hablan, y hacer la correlación entre ellos —a mano, en la cabeza del operador— hasta que el engagement termina y ese conocimiento se pierde. Este es el proyecto que los une en un solo plano de control.

# El problema que resuelve

Un operador maneja media docena de herramientas sin estado común: el alcance vive en un PDF firmado, el registro en el *scrollback* de una terminal, el mapa de la red en capturas sueltas. La pregunta que importa —<mark style="background: #FFB86CA6;">¿esta acción registrada estaba en alcance, desde qué pivote salió, hacia qué segmento fue?</mark>— no la responde ninguna herramienta: la ensambla el operador mentalmente y se evapora al cerrar el portátil.

Las plataformas que existen resuelven la colaboración y el reporting, pero <mark style="background: #8000E1A6;">están construidas alrededor del C2 y la post-explotación</mark>, no hacen cumplir el alcance como control técnico, y no modelan la red. El hueco es un plano de gobernanza que sí lo haga.

# La pregunta que justifica el proyecto entero: «¿eso fuisteis vosotros?»

Hay un momento en todo engagement serio en que suena el teléfono. El SOC del cliente ha visto algo, el analista está a punto de declarar un incidente, y alguien del otro lado pregunta por una IP, una máquina y una hora. <mark style="background: #FF5582A6;">La calidad de tu respuesta en los siguientes dos minutos determina si el ejercicio continúa o se detiene</mark>.

Hoy esa respuesta se improvisa buscando en el *scrollback*. Y hay dos respuestas posibles, de dificultad muy distinta:

- **«Sí, fuimos nosotros»** es la fácil: hay que encontrar la entrada. Un buen registro la encuentra.
- **«No, eso no fuimos nosotros»** es la que de verdad importa y la que nadie puede dar con confianza, porque <mark style="background: #8000E1A6;">afirmar una ausencia exige un registro completo y demostrablemente no manipulado</mark>. Si tu log es un fichero de texto que podrías haber editado, tu negativa no vale nada; si es una cadena sellada con una TSA y cubre el intervalo entero sin huecos, tu negativa es **evidencia**, y el cliente acaba de descubrir que tiene un intruso de verdad.

Esa segunda respuesta es el producto diferencial de `overwatch` y la razón por la que el sellado temporal del `flightrec` (01) deja de ser una curiosidad criptográfica y pasa a tener valor operativo medible. Es, además, lo que los marcos de *testing* dirigido por amenazas —TIBER-EU y su traslación regulatoria— exigen por escrito: ejecución controlada, trazabilidad y capacidad de *deconflicting* con el equipo defensor.

El diseño que se deriva: una **interfaz de consulta de deconflicting** de primera clase. Entra un indicador —hora, IP de origen, nombre de host, identificador de alerta— y sale un veredicto con su evidencia: *«sí: acción X, operador Y, a las T, en alcance, desde el pivote Z»*, o *«no: en ese intervalo no hubo actividad nuestra contra ese destino; aquí está el tramo de registro sellado que lo cubre»*.

# Alcance del proyecto

Un plano de control que une los tres controles técnicos del catálogo y expone una consola única. No reimplementa ninguno: los orquesta.

- **Alcance en línea** (`scopeguard`, 00): el guardián como servicio central por el que salen todas las herramientas.
- **Registro con integridad** (`flightrec`, 01): el *oplog* automático y encadenado que alimenta el plano sin que nadie lo escriba a mano.
- **Grafo de red** (`reachmap`, 06): el mapa de alcanzabilidad, vivo y consultable.
- **Correlación.** Cada entrada del registro se cruza con el alcance (¿dentro o fuera?) y con el grafo (¿desde qué agente, hacia qué segmento?). <mark style="background: #FF5582A6;">Esa correlación es lo que ninguna herramienta suelta puede producir</mark>, porque requiere las tres fuentes a la vez.
- **Deconflicting.** La consulta descrita arriba, con veredicto y evidencia, incluida la capacidad de afirmar una ausencia.
- **Consola.** El estado de la operación de un vistazo —qué está en alcance, qué se ha tocado, dónde estás en la red, qué denegó el guardián—, exportable hacia la plataforma de reporting (Ghostwriter, SysReptor).

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| --- | --- |
| Guardián de alcance como servicio central | El alcance deja de ser un dato y pasa a ser el control por el que fluye todo |
| *Oplog* correlacionado con alcance y grafo | Cada acción sabe si estaba autorizada y desde dónde se lanzó |
| Consulta de deconflicting | Responde «sí fuimos» y, sobre todo, «no fuimos» con evidencia sellada |
| Estado de operación en tiempo real | El operador ve la foto completa sin reconstruirla de memoria |
| Orden causal entre operadores | Con varios operadores, el reloj de pared miente; el orden del registro tiene que ser demostrable |
| Exportación a reporting | La línea temporal sale hacia Ghostwriter/SysReptor sin trabajo manual |
| Custodia unificada | Un solo punto de cifrado y destrucción para todo lo sensible del engagement |
| Binario único | Corre en la máquina de salto del cliente sin desplegar una plataforma entera |

# Funcionalidades secundarias

- **Detección de huecos en la cobertura del registro**: si un operador trabajó treinta minutos con el agente caído, el plano lo sabe y lo marca, porque <mark style="background: #FFB8EBA6;">un hueco no declarado destruye la capacidad de afirmar una ausencia</mark> en todo el intervalo.
- **Ventana de actividad declarada**: avisar al operador cuando está a punto de actuar fuera de la franja horaria acordada en el RoE, que es la violación de alcance más frecuente y la menos vigilada.
- **Resumen de huella acumulada**: cuántas acciones ruidosas se han lanzado y contra qué, cruzado con el mapa de visibilidad del `blindspot` (11). Es la pregunta «¿cuánto ruido llevo hecho?» que nadie puede responder a mitad de ejercicio.
- **Informe de denegaciones**: qué intentó el equipo que el guardián bloqueó. Para el cliente es una prueba de control, y para el equipo, una lección sobre dónde está el borde del alcance.
- **Modo multi-operador con atribución por acción**, que es lo que convierte el registro en algo defendible cuando alguien pregunta quién hizo qué.

# Casos de uso y actores

**Actores:**

- **Líder del engagement**, que necesita saber el estado sin interrumpir a nadie.
- **Operador**, que necesita que el alcance se cumpla sin tener que recordarlo.
- **SOC del cliente**, el consumidor real del deconflicting y el actor que la mayoría de las herramientas olvidan.
- **Auditor o regulador**, en un ejercicio dirigido por amenazas donde la trazabilidad es un requisito, no una cortesía.

**Casos de uso:**

- Responder en dos minutos, con evidencia, a «¿esa conexión a las 03:14 fuisteis vosotros?».
- Demostrar que una actividad detectada por el SOC **no** era del equipo, y convertir el ejercicio en un hallazgo real.
- Entregar la línea temporal del ejercicio sin reconstruirla a mano al final.
- Saber a mitad de ejercicio cuánto ruido se ha generado y contra qué segmentos.

# Qué existe ya y dónde se queda corto

**Ghostwriter** (SpecterOps), con su **Oplog**, automatiza el registro de comandos vía API e integra con los C2 (Mythic, Cobalt Strike); gestiona además el proyecto y el reporting. El **team server** de Cobalt Strike da colaboración y *logging* centrados en el C2, y **RedEye** visualiza los *logs* de esa actividad. Son plataformas maduras.

Pero todas comparten el mismo centro de gravedad —la post-explotación y el C2— y <mark style="background: #FFB8EBA6;">ninguna hace cumplir el alcance como control técnico, ninguna modela la topología de la red, y ninguna puede demostrar una ausencia</mark>. `overwatch` no compite con Ghostwriter como plataforma de reporting: **exporta hacia ella**. Lo que añade es la capa de gobernanza que le falta —el alcance como enforcement en línea, no como campo de formulario, la correlación con el grafo de red, y el deconflicting con evidencia—, empaquetada en un plano ligero para el operador que no despliega un *team server* completo. El valor del proyecto no es una técnica: es <mark style="background: #8000E1A6;">demostrar que sabes diseñar un sistema coherente a partir de piezas propias</mark>.

# Lo que la defensa de 2026 te va a romper

- **La contención es automática, así que el deconflicting es síncrono.** El argumento con el que se venden las plataformas de respuesta es que aíslan el host antes de que un humano mire. Eso significa que para cuando suena el teléfono, tu punto de apoyo puede estar ya aislado y el ejercicio detenido. <mark style="background: #FF5582A6;">Un deconflicting que tarda veinte minutos en consultarse llega tarde por diseño</mark>: la consulta tiene que ser un comando de un segundo, no una reconstrucción.
- **La telemetría del cliente tiene más resolución que tu registro.** El SOC va a preguntar por un identificador de proceso, un hash o un ID de alerta, no por «una conexión». Si tu registro solo guarda comandos, no puedes correlacionar con lo que ellos ven. El modelo de evento tiene que admitir **indicadores de su vocabulario**, no solo del tuyo.
- **Varios operadores, varios relojes.** Con dos o tres portátiles, la deriva de reloj basta para que la línea temporal reordene acciones y para que una correlación «antes/después» sea falsa. El registro necesita un **orden causal demostrable** —encadenamiento y contador lógico— y el sellado temporal externo como ancla, no el `time.Now()` de cada máquina.
- **El plano de control es el objetivo ideal.** Ya estaba apuntado y en 2026 se agrava: concentra el alcance, el grafo de la red interna del cliente y —si se integra el `blindspot`— el mapa de sus puntos ciegos. No existe un conjunto de datos más dañino que perder en un engagement.
- **Nada de puertos de entrada en la red del cliente.** Los agentes tienen que iniciar la conexión hacia el plano, nunca al revés. Un plano que exige abrir un puerto entrante en el *jump box* es, él mismo, un hallazgo del informe.

# Por qué Go

El argumento de integración es el obvio y el correcto: **las tres piezas que orquesta son Go**, así que el plano comparte formatos, tipos y estilo de CLI con ellas, y puede incluso enlazar sus paquetes directamente en vez de hablar por procesos. Y como las tres se despliegan sobre la máquina de salto del cliente, el plano tiene que hacer lo mismo: un binario, `scp`, listo.

El segundo argumento es la **consola sin cadena de suministro**. La preocupación legítima es que un *dashboard* web se convierta en superficie de ataque durante el propio engagement; con `embed`, `html/template` y HTML renderizado en servidor, la consola entera vive dentro del binario, con cero dependencias de JavaScript que auditar y cero construcción de *frontend*. <mark style="background: #ADCCFFA6;">Es la diferencia entre una consola con dos dependencias y una con quinientas</mark>, y en una herramienta que custodia el grafo de red del cliente eso no es estética.

El tercero es la forma del trabajo: ingestión concurrente de eventos de varios agentes, consultas de correlación sobre el estado compartido, y apagado limpio con purga de material sensible. Un `errgroup` por agente, un almacén con transacciones y un `context` raíz cubren el esqueleto completo.

# Arquitectura

El plano es un **bus de eventos con un modelo de correlación encima**. Las tres piezas entran como puertos, de modo que el núcleo se prueba contra registros y grafos guardados, sin agentes ni red — que es la única forma de tener CI en un integrador.

```mermaid
flowchart TB
  subgraph FUENTES["Puertos · las tres piezas y el vocabulario del cliente"]
    F1["scopeguard · 00<br/>veredictos de alcance"]
    F2["flightrec · 01<br/>oplog sellado y encadenado"]
    F3["reachmap · 06<br/>grafo de alcanzabilidad"]
    F4["Indicadores del SOC<br/>alert id · hash · PID · IP"]
  end
  FUENTES --> BUS["Bus de eventos<br/>orden causal: cadena + contador lógico"]
  BUS --> NUC
  subgraph NUC["Núcleo puro · sobre registros guardados"]
    C1["Correlador<br/>acción × alcance × ruta"]
    C2["Motor de deconflicting<br/>¿fuimos nosotros? ¿y la ausencia?"]
    C3["Detector de huecos de cobertura"]
    C4["Acumulador de huella"]
    C5["Ventana de actividad del RoE"]
    C1 --> C2
    C3 -.invalida ausencias.-> C2
  end
  NUC --> SAL
  subgraph SAL["Salidas"]
    S1["Consola embebida<br/>embed + html/template · 0 deps JS"]
    S2["Respuesta de deconflicting<br/>veredicto + evidencia sellada"]
    S3["Export a Ghostwriter / SysReptor"]
    S4["Informe de denegaciones"]
  end
  CUST[("Custodia única<br/>cifrado en reposo · purga tras retención")] --- BUS
  NOTA["Los agentes SIEMPRE inician la conexión<br/>cero puertos entrantes en el cliente"]:::n --- FUENTES
  classDef n fill:#fff,stroke:#999,stroke-dasharray: 3 3
```

Las dos decisiones que la versión anterior no tomaba: **el orden es causal, no horario** —encadenamiento y contador lógico, con el sello temporal externo como ancla—, y **el detector de huecos puede invalidar una afirmación de ausencia**. Sin la segunda, el motor de deconflicting puede afirmar «no fuimos nosotros» sobre un intervalo que en realidad no tenía registro, que es la forma más grave posible de equivocarse en este proyecto.

# Stack de implementación (Go)

| Capa | Elección | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Integración de las piezas | Paquetes Go importados directamente, no subprocesos | Comparten tipos y formatos; evita serializar y volver a parsear, y elimina una clase entera de errores | Invocar los binarios y parsear su salida — frágil y pierde el tipado |
| Almacén | `modernc.org/sqlite` con transacciones | Consultas de correlación por intervalo y por destino; puro-Go mantiene el binario único en el *jump box* | Postgres — obliga a desplegar un servicio, que es justo lo que el proyecto evita |
| Orden de eventos | Encadenamiento por hash + contador lógico por operador | Permite demostrar el orden sin confiar en el reloj de ninguna máquina | `time.Now()` como orden — con dos operadores produce una línea temporal falsa |
| Ancla temporal | Sello RFC 3161 contra una TSA pública, heredado del 01 | Es lo que convierte una negativa en evidencia; sin él, el registro es solo tu palabra | Sello propio — es exactamente lo que la otra parte no tiene por qué creer |
| Consola | `embed` + `html/template`, renderizado en servidor | Cero dependencias de JavaScript que auditar en una herramienta que custodia el grafo del cliente | SPA con framework — quinientas dependencias y una construcción que mantener |
| Autenticación agente↔plano | mTLS con CA propia del engagement | Los agentes se autentican con certificado emitido para ese engagement y caducan con él | Token compartido — se filtra en un log y no caduca |
| Dirección de conexión | Agentes iniciando hacia el plano, siempre | No pedir ningún puerto entrante en la red del cliente; es un requisito, no una preferencia | Plano llamando a los agentes — exige abrir puertos y se convierte en hallazgo |
| Cifrado en reposo | Clave por engagement, derivada y nunca persistida en claro | Un solo punto de custodia para alcance, oplog y grafo, con purga verificable | Cifrar solo algunas fuentes — el grafo de red es tan sensible como las credenciales |
| Consultas | SQL con índices por tiempo y por destino | El deconflicting es «qué pasó entre T1 y T2 contra X», que es exactamente una consulta indexada | Recorrer el log en memoria — inviable en el minuto que da el SOC |
| Export | `text/template` + cliente de la API de Ghostwriter | La línea temporal sale en el formato que la plataforma de reporting ya consume | Formato propio — obliga a trabajo manual al final, que es lo que se quería eliminar |
| CLI | `spf13/cobra` | `serve`, `deconflict`, `status`, `export`, `purge` | Flags a mano |

# Plan de implementación por fases

1. **Bus, orden causal y almacén (días 1-8).** El modelo de evento, el encadenamiento con contador lógico, el almacén con sus índices, y el detector de huecos de cobertura. Probado contra registros sintéticos con huecos deliberados.
2. **Correlador (días 9-16).** Acción × alcance × ruta, con la regla de que la correlación se hace por el destino efectivo y nunca por inferencia sobre el grafo.
3. **Motor de deconflicting (días 17-24).** Las dos respuestas, con la evidencia sellada y la negativa a afirmar ausencias sobre intervalos con hueco. Criterio: la consulta responde en menos de un segundo sobre un registro de un engagement completo.
4. **Consola embebida (días 25-31).** Estado de operación, huella acumulada, denegaciones y ventana del RoE, todo renderizado en servidor desde el binario.
5. **Integración real, export y custodia (días 32+).** Las tres piezas conectadas de verdad, mTLS con la CA del engagement, export a Ghostwriter y la purga verificable.

# Cosas a tener en cuenta

> [!warning]+ El plano de control concentra todo lo sensible del engagement
> Alcance, credenciales del *oplog* y topología de la red del cliente, en un solo sitio. <mark style="background: #FF5582A6;">Es el objetivo más valioso que un adversario podría querer, y su compromiso es el peor desenlace posible del engagement</mark>. Cifrado en reposo, autenticación fuerte entre agentes y consola, y destrucción tras la retención acordada —heredado de los proyectos 01 y 06, y aquí multiplicado porque todo converge—.

- **Es un integrador; su valor depende de lo integrado.** Si `scopeguard`, `flightrec` o `reachmap` no están sólidos, `overwatch` amplifica sus fallos en vez de taparlos. Se construye **después** de los tres, nunca antes —es, literalmente, el último proyecto que tiene sentido abordar—.
- **No debe convertirse en un C2.** La tentación de añadir ejecución de comandos o *tasking* de agentes lo transforma en un framework de post-explotación, con otro perfil de riesgo y otra conversación legal. `overwatch` **gobierna y observa; no ejecuta el ataque**. Esa frontera es el diseño.
- **La consola es superficie de ataque nueva.** Un *dashboard* web mal hecho es una vulnerabilidad que te expone durante el propio engagement. Minimalismo y binario único, no una SPA con cincuenta dependencias que auditar.
- **Correlación no es certeza.** Que el *oplog* diga "acción X desde el agente Y" y el grafo diga "Y alcanza Z" no prueba que X tocara Z. La correlación se hace por datos reales —el destino efectivo de la conexión—, no por inferencia sobre el grafo, o se convierte en una conjetura con aspecto de hecho.
- **Una ausencia solo se afirma sobre cobertura completa.** Es el matiz más importante del proyecto: si hubo un hueco en el registro, la respuesta correcta a «¿fuisteis vosotros?» es «no puedo afirmarlo para ese intervalo», no «no». Equivocarse aquí arruina la confianza que todo lo demás construye.
- **El reloj de pared no ordena nada con dos operadores.** Y la línea temporal es el entregable. Orden causal desde la fase 1.

# Dónde se tuerce

- **Se construye antes que sus piezas.** El error estructural: un integrador sin nada sólido que integrar es una consola bonita sobre datos inventados. Es el último proyecto del catálogo por una razón.
- **Se le añade el *tasking*.** Está a dos funciones de ser un C2, y cruzar esa línea cambia el perfil legal del proyecto, su conversación con el cliente y su presentabilidad.
- **La consola se come el proyecto.** Es lo visible y lo demostrable, y es la fase 4. El motor de deconflicting —lo que nadie más tiene— es la fase 3.
- **Se afirman ausencias sin comprobar cobertura.** El fallo que convierte el producto diferencial en un riesgo: la primera vez que el plano diga «no fuimos nosotros» sobre un intervalo que no registró, se acabó su credibilidad.
- **Se correlaciona por inferencia.** Cruzar el oplog con el grafo y presentar el resultado como hecho es cómodo, rápido y falso.

# Fuera de alcance

No es un C2 y no ejecuta el ataque. No es una plataforma de reporting: exporta hacia las que existen. No reimplementa `scopeguard`, `flightrec` ni `reachmap` —los orquesta—. No sustituye al proceso humano de deconflicting: lo instrumenta. Es el pegamento con criterio, no un sustituto de sus piezas.

# El entregable

**Criterio de terminado.** En un engagement simulado con los tres componentes activos, la consola muestra en tiempo real qué está en alcance, qué se ha tocado y desde qué punto de la red; una denegación del guardián aparece correlacionada con el intento exacto que la provocó; la consulta de deconflicting responde en **menos de un segundo** tanto el «sí» como el «no», y se **niega a afirmar una ausencia** sobre un intervalo con hueco de registro; la línea temporal es correcta aunque los relojes de dos operadores difieran; y el *export* produce el material para el informe sin una sola línea escrita a mano.

**La métrica de impacto.** <mark style="background: #FF5582A6;">El tiempo hasta responder un deconflicting, con evidencia</mark>. La forma de la cifra es «de doce minutos buscando en el *scrollback* a 0,4 segundos con el tramo de registro sellado adjunto», cronometrado sobre un registro de engagement completo. Es la métrica que un cliente entiende sin explicación, porque es su propio dolor. La métrica de apoyo, la que demuestra que el sistema es honesto: **cero ausencias afirmadas sobre intervalos sin cobertura**, verificada contra un registro al que se le han abierto huecos a propósito.

**El laboratorio.** Un engagement simulado completo: dos operadores en máquinas distintas **con relojes deliberadamente desincronizados**, los tres componentes activos, un alcance con un destino prohibido que alguien intentará tocar, y un generador de «consultas del SOC» —horas, IPs y hosts— del que la mitad corresponde a actividad real del equipo y la otra mitad a actividad de un tercero simulado. Más un intervalo con el agente caído, para ejercitar la negativa a afirmar ausencias.

**La demo.** La respuesta imposible, en treinta segundos: el SOC pregunta por una conexión a las 03:14 desde una IP interna, y `overwatch` responde *«no fuimos nosotros: entre las 03:00 y las 03:30 nuestra única actividad fue contra 10.20.5.7, aquí está el tramo de registro sellado por TSA que cubre el intervalo completo sin huecos»*. En ese instante el ejercicio ha producido el hallazgo más valioso posible: el cliente tiene un intruso que no eres tú. El README abre con el problema: *cuando el SOC pregunta si fuisteis vosotros, decir «sí» es fácil; decir «no» y que te crean es el problema real*.

# Conexiones en el vault

Los tres proyectos que integra son [[00 - Guardián de alcance para engagements]], [[01 - Registro de operación a prueba de manipulación]] y [[06 - Cartógrafo de pivoting y alcanzabilidad]]; el acumulador de huella consume además el mapa del [[11 - Auditor de visibilidad de EDR]]. El RoE que alimenta el alcance está en [[04 - Pre-engagement II - RoE y kick-off]]; la exigencia de evidencia por nivel de evasividad y el marco que pide trazabilidad y deconflicting, en [[12 - Niveles de evasividad y testing dirigido por amenazas (TLPT)]]; el arsenal de la fase, en [[13 - Arsenal de gestión del engagement]]. La salida alimenta [[02 - Evidencias, capturas y redacción]] y las plataformas de [[08 - Arsenal de herramientas de documentación y reporting]]. El contrato de ingeniería del tramo está en el [[35 - Estándar de ingeniería del catálogo Go]].

> [!info]+ Fuentes
> - SpecterOps, [*Updates to Ghostwriter — UI and Operation Logs*](https://posts.specterops.io/updates-to-ghostwriter-ui-and-operation-logs-d6b3bc3d3fbd) — el modelo de *oplog* automático vía API hacia el que `overwatch` exporta (consultado 2026-08-04).
> - Ghostwriter, [*Setting up Automated Logging*](https://www.ghostwriter.wiki/features/operation-logs/setting-up-automated-logging) — cómo se alimenta un *oplog* desde las herramientas, el precedente de integración.
> - CISA, [`RedEye`](https://github.com/cisagov/RedEye) — visualización de la actividad de una operación, la cara de *dashboard* que `overwatch` cubre sin depender de un C2.
> - Banco Central Europeo, [*TIBER-EU framework*](https://www.ecb.europa.eu/paym/cyber-resilience/tiber-eu/html/index.en.html) — el marco de *testing* dirigido por amenazas que exige ejecución controlada, trazabilidad y deconflicting con el equipo defensor; es el que da valor regulatorio a lo que este proyecto instrumenta (consultado 2026-12-28).
> - Adams, Cain, Pinkas & Zuccherato, [RFC 3161 — *Time-Stamp Protocol*](https://www.rfc-editor.org/rfc/rfc3161) — el ancla temporal heredada del proyecto 01, y lo que convierte una negativa en evidencia.
