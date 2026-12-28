---
tags:
  - Proyectos
  - Go
  - Pentesting/Reporting
  - Tipo/Proyecto
Descripción: "Grabadora de sesión con cadena de hashes que responde el deconflicting con certeza y convierte el trabajo del día en material de informe sin reescribir nada"
Fecha de actualización: 2026-12-28
Nota previa: "[[00 - Guardián de alcance para engagements]]"
Nota siguiente: "[[02 - Espejo de huella del atacante]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 1
Esfuerzo: 2 semanas
Lenguaje: Go
---

**Nombre propuesto**: `flightrec`

A media mañana el cliente llama: *"a las 14:32 de ayer alguien intentó autenticarse 40 veces contra el DC. ¿Fuisteis vosotros?"*. Esa pregunta —el **deconflicting**— se responde con certeza o no se responde. Si la respuesta es "creo que sí, déjame mirar mis notas", el SOC ya ha activado el plan de respuesta a incidentes por algo que hiciste tú, y la factura de esa confusión la paga el cliente en horas de su equipo.

El otro lado del mismo problema aparece dos semanas después, al redactar: <mark style="background: #FFB86CA6;">reconstruir a posteriori qué comando produjo qué salida es donde se pierden más horas de un engagement</mark>, y donde se cuelan los errores del informe.

# El problema que resuelve

Las herramientas actuales cubren los extremos y dejan el centro vacío. `script(1)` y `asciinema` graban la sesión, pero producen un blob que hay que ver en tiempo real para entenderlo: no se puede consultar *"qué toqué en el rango 10.20.5.0/24"*. Las plataformas de reporting como **Ghostwriter** o **SysReptor** sí tienen registro de actividad, pero se rellena a mano — y lo que se rellena a mano se rellena tarde, mal, o nunca.

Falta la pieza intermedia: <mark style="background: #ADCCFFA6;">un registro automático, indexado por objetivo y por tiempo, que nadie tiene que acordarse de escribir</mark>.

# Alcance del proyecto

Un envoltorio de terminal que se pone delante de la sesión de trabajo (`flightrec zsh`) y captura, por cada comando ejecutado: marca de tiempo en UTC, el comando literal, el directorio de trabajo, el usuario y host desde el que se lanzó, el código de salida, la duración y la salida (truncada por tamaño configurable, con el volcado completo en un adjunto aparte).

Sobre eso, tres capas que son las que le dan valor.

**Delimitación semántica de comandos.** Aquí está el cambio de diseño que distingue a esta herramienta de un `script(1)` con pretensiones. Adivinar dónde empieza y acaba un comando parseando el flujo del terminal —buscando el prompt con expresiones regulares entre secuencias ANSI— es frágil y se rompe con el primer `tmux`, el primer prompt multilínea o el primer programa interactivo. La vía correcta es que <mark style="background: #8000E1A6;">sea el propio shell quien marque las fronteras</mark>, con las secuencias **OSC 133** de *semantic prompt*: `OSC 133;A` abre el prompt, `;B` marca el inicio de lo que el operador escribe, `;C` el inicio de la salida y `;D;<exit>` el final del comando con su código de salida. `fish` las emite de serie, `bash` y `zsh` con un fragmento en el perfil, y las entienden Windows Terminal, Zellij y VS Code (que usa la variante OSC 633). El parser deja de adivinar y pasa a leer.

**Extracción de objetivos.** El registro no sirve de nada si hay que hacer `grep` sobre 4.000 líneas. El proyecto extrae de cada comando las **IPs, CIDRs, dominios y puertos** que aparecen, y los indexa. La consulta que importa es directa:

```shell-session
$ flightrec query --target 10.20.5.14 --from "2026-08-11 14:00" --to "2026-08-11 15:00"
14:31:58Z  netexec smb 10.20.5.14 -u users.txt -p 'Verano2026!'  (exit 0, 41s)
14:33:12Z  netexec smb 10.20.5.14 -u users.txt -p 'Otoño2026!'   (exit 0, 39s)
```

**Integridad encadenada y anclada.** Cada entrada incluye el hash de la anterior, de modo que el registro es *append-only* verificable: alterar o borrar una entrada del pasado invalida toda la cadena posterior. Es el esquema clásico de *secure audit log*, y su virtud aquí no es defenderse de un atacante sino <mark style="background: #8000E1A6;">poder afirmar ante el cliente que el registro que le entregas no se ha retocado</mark>.

# Funcionalidades principales

| Funcionalidad | Detalle |
| --- | --- |
| Captura por PTY | Envuelve la shell real, no la sustituye. Todo funciona igual: `vim`, `tmux`, colores, `Ctrl-C` |
| Delimitación por OSC 133 | El shell marca inicio, fin y código de salida de cada comando; el registro deja de inferirlos del flujo del terminal |
| Índice por objetivo y por tiempo | La consulta de deconflicting se responde en segundos, no reconstruyendo |
| Cadena de hashes | Cada entrada encadena con la anterior; `flightrec verify` comprueba la cadena entera |
| Anclaje temporal RFC 3161 | Sello firmado por una TSA cada N entradas: convierte "mi cadena es coherente" en "esto existía antes de esta hora, y no lo digo yo" |
| Exportación a informe | Markdown y JSON, con los comandos de una cadena de ataque en orden y sus salidas como evidencia |
| Redacción de secretos | Filtro configurable que enmascara contraseñas y hashes **antes** de escribirlos a disco |
| Marcadores manuales | `flightrec mark "primer acceso a DC01"` para anclar hitos que luego son la línea temporal del informe |

# Funcionalidades secundarias

- **Correlación con el guardián de alcance**: cruzar cada comando con el veredicto que `scopeguard` (00) dio a sus destinos, de modo que el registro diga no solo qué se hizo sino si estaba autorizado. Es la semilla de lo que el [[14 - Orquestador de operación]] convierte en plano de control.
- **Detección de comandos destructivos**: marcar en el índice los comandos que modifican estado (`DROP`, `rm`, `net user /add`, escritura de ficheros) para que la sección de «acciones con impacto» del informe se escriba sola. Es la primera pregunta que hace un cliente tras el deconflicting.
- **Reconstrucción de la cadena de ataque**: dado un host objetivo, devolver la secuencia ordenada de comandos que llevaron hasta él, que es literalmente la figura del informe.
- **Modo multi-operador**: varios registros de distintos operadores fusionados por tiempo, con el identificador de cada uno. Es lo que hace útil el deconflicting en un equipo de tres.
- **`flightrec purge`**: destrucción verificable al final del periodo de retención, emitiendo un certificado de borrado. Cumplir la política de retención es un compromiso contractual y conviene poder demostrarlo.

# Casos de uso y actores

**Actores:**

- **Pentester en engagement con SOC activo**, que es el caso canónico: el cliente vigila y va a preguntar.
- **Equipo de varios operadores** donde el deconflicting es también interno: saber quién tocó qué antes de responderle al cliente.
- **Redactor del informe**, que puede ser otra persona distinta de quien operó, y que hoy trabaja sobre capturas de pantalla y notas de otro.
- **Cliente y su equipo de IR**, destinatario final del registro: necesita una línea temporal que pueda cruzar con su SIEM.

**Casos de uso:**

- Responder una pregunta de deconflicting sobre una ventana de quince minutos y un host concreto, en menos de un minuto.
- Reconstruir la cadena de ataque hasta el DC para la sección correspondiente del informe, sin reescribir comandos a mano.
- Demostrar que el registro entregado no se ha retocado, y que existía antes de la fecha en que el cliente lo recibió.
- Entregar al equipo azul la lista de acciones con impacto para que valide su telemetría contra ellas, que es la mitad del valor de un ejercicio *purple*.

# Qué existe ya y dónde se queda corto

- **`script(1)` y `asciinema`** graban fielmente y no entienden nada: producen un flujo reproducible, no un registro consultable. No hay forma de preguntarles por un objetivo.
- **El historial del shell** (`HISTTIMEFORMAT`, `atuin`) sí indexa comandos con tiempo y a veces con código de salida — `atuin` incluso sincroniza y busca bien—, pero no captura la **salida**, que es la mitad de la evidencia, ni la encadena, ni la exporta a informe.
- **Ghostwriter** y **SysReptor** tienen *oplog* y gestión de evidencias, y son el destino natural de esta herramienta, pero su registro se alimenta a mano o por API desde el C2. El trabajo que se hace en una terminal —que es la mayoría del trabajo de un pentest de infraestructura— se queda fuera.
- **Las grabadoras de sesión corporativas** (Teleport, los *bastion* comerciales) hacen exactamente esto y muy bien, pero son infraestructura del cliente, se despliegan como servicio y no son algo que un operador lleve en el portátil.

<mark style="background: #FFB8EBA6;">El hueco es la pieza de operador</mark>: un binario que grabe la terminal, la indexe por objetivo, la selle y la exporte, sin desplegar una plataforma.

# Lo que la defensa de 2026 te va a romper

Este proyecto es el único del catálogo cuya principal fricción con la defensa no es la del cliente objetivo, sino la del host donde corre — que suele ser el *jump box* del propio cliente, con su EDR encima.

> [!danger]+ Tu grabadora es, conductualmente, un infostealer
> Un binario que abre un pseudo-terminal, lanza una shell hija, intercepta todo lo que se escribe y se imprime, y lo guarda en una base de datos local junto con contraseñas en claro, ejecuta **exactamente** la secuencia de comportamientos que un EDR moderno puntúa como robo de credenciales. Captura de entrada de terminal, proceso hijo bajo PTY y escritura de material sensible a disco son tres señales independientes que suman. <mark style="background: #FF5582A6;">Un `flightrec` desplegado sin avisar al equipo azul del cliente va a generar la primera alerta del engagement, y va a ser sobre tu propia herramienta de diligencia</mark>. La contramedida no es técnica: es que la herramienta esté en la lista de artefactos aprobados del RoE, con su hash, y que el kick-off la nombre.

Lo demás que rompe el diseño original:

- **El *jump box* del cliente es a menudo Windows, y `creack/pty` no lo cubre.** La nota original daba por hecho un PTY Unix. En Windows el mecanismo es **ConPTY** (`CreatePseudoConsole`, disponible desde Windows 10 1809), con una API y una semántica distintas. Es una decisión de arquitectura, no un detalle de portabilidad: o se abstrae el PTY detrás de una interfaz desde el día uno, o la herramienta nace sin la mitad de sus objetivos.
- **Cadena de hashes ≠ firma, y ahora hay respuesta concreta.** Encadenar demuestra coherencia interna, pero quien controla la cadena puede regenerarla entera. El escalón real es un **sello RFC 3161**: una *Timestamp Authority* firma el hash raíz cada N entradas, y como el sello va firmado, <mark style="background: #8000E1A6;">la hora deja de ser una afirmación tuya y pasa a ser verificable por un tercero</mark>. Hay TSAs públicas utilizables (`timestamp.sigstore.dev`, `timestamp.githubapp.com`, FreeTSA, DigiCert). Un escalón más allá está anclar en un log de transparencia tipo Rekor, con la advertencia de que el sello de tiempo interno de Rekor **no** es evidencia temporal fuerte por sí solo —no entra en la estructura Merkle— y por eso el patrón recomendado es TSA firmada *y además* anclada.
- **El DLP del cliente puede clasificar tu registro como exfiltración.** Un fichero local lleno de credenciales del dominio que luego se copia fuera por SCP es, para una solución de prevención de fuga, el caso de manual. Cifrado en reposo desde el primer día y salida por el canal acordado.

# Por qué Go

Por el binario único, y aquí el argumento es literal: <mark style="background: #FFB8EBA6;">el registro tiene que poder correr en la máquina de salto del cliente, donde no vas a instalar un intérprete</mark> ni pedir permiso para un `pip install`. Un ejecutable estático que se copia, se ejecuta y se borra es la única forma de que esta herramienta exista en ese entorno.

El segundo motivo es la concurrencia del problema: hay que multiplexar el PTY hacia el terminal del operador *y* hacia el parser sin añadir latencia perceptible —si la shell se siente lenta, el operador deja de usar la herramienta el segundo día—, y `io.Copy` sobre un `io.TeeReader` con una goroutine por sentido es exactamente eso, en veinte líneas.

# Arquitectura

El núcleo es un **constructor de eventos puro**: recibe fragmentos del flujo del terminal ya delimitados y emite entradas de registro. No toca disco ni PTY, y por eso se puede alimentar con una sesión grabada como *fixture* y probar el parser, la redacción y la cadena sin lanzar un solo proceso.

```mermaid
flowchart TB
  OP["Operador"] <-->|"stdin/stdout"| MUX
  subgraph adapt["Adaptadores de plataforma"]
    MUX["Multiplexor de PTY<br/>io.TeeReader + 2 goroutines"]
    PU["pty Unix<br/>creack/pty"]
    PW["ConPTY Windows<br/>CreatePseudoConsole"]
    MUX --- PU
    MUX --- PW
  end
  MUX <--> SH["Shell real<br/>zsh · bash · pwsh"]
  MUX -->|"copia del flujo"| PARSE
  subgraph nucleo["Núcleo puro · sin disco, sin PTY"]
    PARSE["Parser OSC 133<br/>A · B · C · D;exit"]
    EV["Constructor de evento<br/>cmd · cwd · exit · duración"]
    EXT["Extractor de objetivos<br/>netip + RE2"]
    RED["Redactor de secretos<br/>antes de escribir"]
    CH["Cadena de hashes<br/>H(n) = SHA-256(H(n-1) ‖ entrada)"]
    PARSE --> EV --> EXT --> RED --> CH
  end
  CH --> ST[("Índice local<br/>un fichero por engagement")]
  CH -->|"cada N entradas"| TSA["Sello RFC 3161<br/>TSA externa"]
  ST --> Q["query · verify · export"]
  Q --> OUT["Markdown · JSON<br/>Ghostwriter · SysReptor"]
  BIG["Volcado íntegro<br/>direccionado por hash"] -.adjunto.-> ST
```

El orden de las etapas del núcleo no es decorativo: **la redacción va antes que el hash**, porque si se encadena el secreto y luego se redacta, la verificación falla; y si se redacta después de persistir, el secreto ya tocó disco.

# Stack de implementación (Go)

| Capa | Elección | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| PTY Unix | `github.com/creack/pty` | Es el estándar del ecosistema y lo único que hace falta: abrir el par maestro/esclavo y propagar el tamaño de ventana | Reimplementar sobre `x/sys/unix` — `TIOCSWINSZ` y el manejo de señales son más sutiles de lo que parecen |
| PTY Windows | ConPTY vía `golang.org/x/sys/windows` | `CreatePseudoConsole` es la única vía soportada desde Windows 10 1809; sin esto el proyecto no corre en medio parque de *jump boxes* | Asumir Unix — deja fuera el caso de uso que la propia nota declara como motivo |
| Índice | `modernc.org/sqlite` | La consulta de deconflicting es un `WHERE objetivo = ? AND ts BETWEEN ?` con índice: eso es SQL. Y es puro-Go, así que el binario sigue siendo único | `mattn/go-sqlite3` — exige compilador C y rompe la promesa del proyecto. `bbolt` — excelente clave-valor, pero el rango temporal por objetivo hay que indexarlo a mano |
| Extracción de objetivos | `regexp` (RE2) + `net/netip` | RE2 es de tiempo lineal garantizado: **la salida de una herramienta contra un objetivo hostil es entrada no confiable**, y un motor con *backtracking* ahí es un ReDoS esperando | PCRE por cgo — más expresivo, pero vuelve a traer cgo y añade una superficie de ReDoS |
| Hash y cadena | `crypto/sha256` (stdlib) | `H(n) = SHA-256(H(n-1) ‖ entrada canónica)`. La parte difícil no es el hash, es la **canonicalización** de la entrada: serializar siempre igual o la verificación falla por un espacio | Hash sobre el JSON tal cual se imprime — el orden de claves de un mapa en Go no está garantizado |
| Sello temporal | Cliente RFC 3161 contra una TSA pública | Hora firmada por un tercero; es lo que convierte la cadena en evidencia y no en afirmación | Solo la cadena — honesto pero débil. Solo Rekor — su sello interno no es evidencia temporal fuerte |
| Cifrado en reposo | `crypto/aes` en GCM con clave derivada por `argon2id` | El registro es el objeto más sensible del engagement; la clave no vive junto al fichero | Confiar en el cifrado de disco del portátil — no cubre la copia que se manda al cliente |
| Trazas y export | `log/slog` + plantillas `text/template` | El export a informe es una plantilla, no un generador | Construir Markdown por concatenación — se rompe con el primer backtick en una salida |
| CLI | `spf13/cobra` | `run`, `query`, `verify`, `export`, `mark`, `purge` | Flags a mano |

# Plan de implementación por fases

1. **Multiplexor de PTY transparente (días 1-3).** Envolver la shell sin que se note: colores, `tmux`, `Ctrl-C`, redimensionado. El criterio de esta fase es que el operador **no pueda distinguir** la sesión envuelta de la normal. Sin captura todavía.
2. **Parser OSC 133 y constructor de eventos (días 4-6).** Fragmentos de shell para `bash` y `zsh`, parser de las cuatro secuencias, y el evento con comando, `cwd`, código de salida y duración. Probado sobre sesiones grabadas como *fixtures*, sin lanzar procesos.
3. **Índice, extracción y consulta (días 7-9).** Esquema SQLite, extracción de IPs/CIDR/dominios/puertos y el subcomando `query`. Al final de esta fase la pregunta de deconflicting ya se responde.
4. **Redacción, cadena y verificación (días 10-12).** Redactor antes del hash, canonicalización, `verify` que detecta una entrada modificada a mano, y cifrado en reposo.
5. **Anclaje, export y endurecimiento (días 13+).** Sello RFC 3161 cada N entradas, export a Markdown/JSON hacia Ghostwriter y SysReptor, `purge` con certificado, y soporte ConPTY si no se abordó en la fase 1.

# Cosas a tener en cuenta

> [!warning]+ El registro se convierte en el objeto más sensible del engagement
> Contiene credenciales en claro, hashes, rutas internas y la topología del cliente. <mark style="background: #FF5582A6;">Un registro de operación filtrado es peor que no haber hecho el pentest</mark>. Cifrado en reposo desde el primer día, y la política de destrucción tras la retención acordada debe estar implementada, no documentada.

- **La marca de tiempo va en UTC, siempre, y con la zona registrada aparte.** El SOC del cliente correlaciona en su huso; tú operas quizá en otro; una mezcla de horarios de verano convierte el deconflicting en una discusión. Es un detalle de una línea de código que evita el problema entero.
- **Cuidado con presentarlo como requisito regulatorio.** TIBER-EU y DORA exigen que el equipo rojo documente su actividad y aporte evidencia, y el deconflicting es parte del proceso; pero <mark style="background: #FFB8EBA6;">ninguno de los dos especifica cadenas de hash ni formato técnico</mark>. La herramienta encaja con lo que piden, no implementa una obligación que exista con ese nombre.
- **Truncar la salida es una decisión de diseño, no un atajo.** Un `nmap -A` de un `/16` genera megabytes que nadie va a leer. El patrón que funciona es guardar las primeras y últimas N líneas en el índice y el volcado íntegro en un adjunto direccionado por hash.
- **La redacción de secretos falla en los dos sentidos y hay que elegir cuál.** Un filtro agresivo borra un hash NTLM que era la evidencia del hallazgo; uno laxo deja la contraseña del dominio en claro. El criterio sano es redactar por **posición conocida** (el argumento de `-p`, `--password`, `-H`) antes que por heurística de contenido, y dejar constancia en el registro de que se redactó algo y de qué longitud — un `[redactado:14]` sigue siendo evidencia útil.
- **Un comando no es una unidad semántica.** Un `netexec` dentro de un bucle `for` de bash es un solo comando con cuarenta destinos, y OSC 133 lo delimita como uno. El extractor tiene que entenderlo; si no, el índice por objetivo se queda con el primero y pierde los otros treinta y nueve.

# Dónde se tuerce

- **Se empieza por el parser y no por la transparencia.** Si la fase 1 no deja una shell indistinguible de la normal, la herramienta muere por fricción antes de que la cadena de hashes importe. Nadie usa una terminal que se siente rara.
- **Se persigue el parseo del flujo en vez de delegarlo en el shell.** El camino «parseo el prompt con una regex» funciona en la demo y falla en la primera sesión real con `tmux` y un prompt de dos líneas. OSC 133 existe precisamente para no tener que hacerlo, y renunciar a ello es el error de diseño más caro del proyecto.
- **Se vende más garantía de la que hay.** Decir «registro inmutable» cuando lo que hay es una cadena que el propio operador puede regenerar es el fallo de honestidad que un revisor técnico detecta en el primer minuto. Con el sello RFC 3161 la afirmación se sostiene; sin él, hay que decir exactamente qué se demuestra.
- **Se convierte en plataforma.** Añadir interfaz web, multiusuario y gestión de proyectos lo transforma en un Ghostwriter peor. Exporta hacia ellas y se acabó.

# Fuera de alcance

No es una plataforma de reporting ni pretende sustituir a SysReptor. Exporta hacia ellas y se acabó. Tampoco captura tráfico de red —eso es un `pcap` y ya existe—, ni graba sesiones gráficas, ni sustituye al historial del shell para uso diario. Y no es una herramienta de vigilancia de operadores: graba la sesión de quien la lanza, con su conocimiento.

# El entregable

**Criterio de terminado.** Una pregunta de deconflicting real —un host y una ventana de quince minutos— se responde con una sola consulta en menos de un minuto; `verify` detecta una entrada modificada a mano e identifica cuál; el sello RFC 3161 se valida contra la TSA; y el export produce la sección de cadena de ataque del informe sin reescribir un solo comando. La sesión envuelta soporta `tmux`, `vim` y redimensionado sin diferencias observables.

**La métrica de impacto.** <mark style="background: #FF5582A6;">El tiempo de respuesta a una pregunta de deconflicting, medido contra el método actual</mark>: reconstruir a mano desde el *scrollback* y las notas frente a una consulta indexada. La forma de la cifra es «de 25 minutos buscando en tres terminales a 40 segundos», y se mide sobre una sesión de laboratorio de ocho horas con 400 comandos reales. La segunda cifra, la que pedirá un revisor: cero falsos negativos en la extracción de objetivos sobre un corpus de comandos del arsenal real (`nmap`, `netexec`, `ffuf`, `impacket`, bucles de bash incluidos).

**El laboratorio.** Un `docker compose` con dos o tres objetivos y un script que reproduce una sesión de pentest de ocho horas comprimida: recon, spraying, acceso, movimiento lateral. Grabada una vez, sirve de *fixture* para toda la suite y de material para la demo. Los casos difíciles van plantados a propósito: un prompt de dos líneas, una sesión `tmux` anidada, un bucle `for` con cuarenta destinos, un comando con la contraseña en `-p`, y una entrada alterada a posteriori para que `verify` la cace.

**La demo.** El `verify` que caza la manipulación, en treinta segundos: se edita una línea del registro con un editor, se ejecuta `flightrec verify`, y la salida señala la entrada exacta y todas las posteriores como inválidas, con el sello de la TSA que fija la hora. El README abre con la llamada del cliente: *«¿fuisteis vosotros a las 14:32?»* — y debajo, la consulta que la contesta.

# Conexiones en el vault

El procedimiento de deconflicting y por qué el cliente necesita esta respuesta rápido está en [[03 - Coordinación de operadores y deconflicting]]; la exigencia de evidencia por nivel de evasividad, en [[12 - Niveles de evasividad y testing dirigido por amenazas (TLPT)]]. La salida alimenta [[02 - Evidencias, capturas y redacción]] y [[04 - Componentes de un informe I (cadena de ataque y resumen ejecutivo)]]. Las plataformas con las que integra están en [[08 - Arsenal de herramientas de documentación y reporting]]. Se integra con el [[00 - Guardián de alcance para engagements]] y ambos convergen en el [[14 - Orquestador de operación]]. El contrato de ingeniería del tramo está en el [[35 - Estándar de ingeniería del catálogo Go]].

> [!info]+ Fuentes
> - Banco Central Europeo, [TIBER-EU Framework](https://www.ecb.europa.eu/paym/cyber-resilience/tiber-eu/html/index.en.html) — requisitos de documentación y evidencia del equipo rojo (consultado 2026-08-04).
> - Schneier & Kelsey, *Secure Audit Logs to Support Computer Forensics* (1999) — el esquema de encadenado con evolución de clave que sigue siendo la referencia.
> - `creack/pty`, [documentación del paquete](https://pkg.go.dev/github.com/creack/pty) — captura de PTY en Go.
> - Microsoft, [*Shell integration in the Windows Terminal*](https://learn.microsoft.com/en-us/windows/terminal/tutorials/shell-integration) y Zellij, [*Shell Integration (OSC 133 and OSC 633)*](https://zellij.dev/documentation/shell-integration.html) — las secuencias `133;A/B/C/D`, el código de salida en `;D` y el estado de soporte por shell y terminal (consultado 2026-12-28).
> - Sigstore, [*Trusted Time in Sigstore*](https://blog.sigstore.dev/trusted-time/) y [*Verifying timestamps*](https://docs.sigstore.dev/verifying/timestamps/) — por qué un sello RFC 3161 firmado es evidencia temporal y el sello interno de Rekor no, y el patrón de usar ambos.
