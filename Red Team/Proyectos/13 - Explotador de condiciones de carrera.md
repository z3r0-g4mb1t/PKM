---
tags:
  - Proyectos
  - Go
  - Web/Red-Team
  - Race-Condition
  - Tipo/Proyecto
Descripción: "Saca el single-packet attack de Burp a un CLI en Go y le antepone la detección sistemática de ventanas explotables, para descubrir la carrera antes de dispararla"
Fecha de actualización: 2026-12-28
Nota previa: "[[12 - Fuzzer adversarial de clasificadores]]"
Nota siguiente: "[[14 - Orquestador de operación]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 5
Esfuerzo: 5 semanas
Lenguaje: Go
---

**Nombre propuesto**: `photofinish`

Una race condition web se gana o se pierde en una ventana que suele durar <mark style="background: #FFB86CA6;">menos de un milisegundo</mark>. El *single-packet attack* de James Kettle (DEF CON 31, 2023) resolvió el problema de sincronización que lo hacía inviable de forma remota —lograr que veinte peticiones lleguen al servidor a la vez sin importar el *jitter* de la red— y lo empaquetó en Turbo Intruder. Pero Turbo Intruder vive dentro de Burp, es explotación manual, y asume que ya sabes dónde disparar. Este proyecto saca esa precisión a un CLI independiente y, antes de explotar, se ocupa del paso que nadie automatiza: <mark style="background: #ADCCFFA6;">descubrir dónde hay una carrera que ganar</mark>.

# El problema que resuelve

Hay dos huecos, y son distintos:

- **La técnica está atada a Burp.** Turbo Intruder es excelente, pero es una extensión de Burp Suite con motor Jython: no encaja en un pipeline, no se orquesta desde fuera y no corre en un *runner* de CI. Un CLI que implemente el *single-packet attack* de forma *standalone* no existe maduro.
- **Es explotación, no detección.** Turbo Intruder dispara la carrera donde el operador le dice. Nadie sistematiza el paso previo: <mark style="background: #8000E1A6;">qué endpoints de la aplicación exhiben comportamiento de carrera</mark>. Los de semántica de límite —canjear un cupón, retirar saldo, aplicar un descuento, votar, confirmar un pago— son los candidatos naturales, y hoy se prueban de uno en uno a mano.

# Alcance del proyecto

Un CLI que implementa el *single-packet attack* en Go y le antepone una capa de detección. Dos modos:

- **Detección.** Dado un conjunto de endpoints candidatos —entregados por el operador o propuestos por una heurística de semántica de límite—, envía ráfagas sincronizadas y mide si el objetivo entra en estado inconsistente: dos respuestas de éxito donde debería haber una, un saldo que no cuadra, un contador que se pasa del tope. Y **puntúa la ventana**: si es explotable y cuánto vale.
- **Explotación.** Sobre un endpoint confirmado, dispara el *single-packet attack* con el número de peticiones y el payload que el operador defina, ganando la carrera de forma reproducible.

<mark style="background: #FF5582A6;">El reto técnico —y lo que lo hace un proyecto difícil— es el control de bajo nivel de HTTP/2</mark>: el *single-packet attack* consiste en enviar *N* peticiones por una sola conexión reteniendo el *frame* final de cada una, y liberar todos esos fragmentos en un único paquete TCP para que el servidor las procese a la vez. El `net/http` de Go no expone eso; hay que bajar al *framer* de HTTP/2 y gobernar el *flush* del socket. Contra un objetivo que solo habla HTTP/1.1, el *fallback* es el *last-byte sync*, con menos precisión.

# Dónde sincronizas no es dónde ocurre la carrera

Esta es la corrección más importante al planteamiento original y la que separa un resultado real de un falso negativo elegante.

El *single-packet attack* sincroniza la llegada de las peticiones **en el primer punto que termina la conexión**. En 2026, ese punto casi nunca es la aplicación: es un CDN o un balanceador que termina TLS y reorigina hacia el backend por su propio *pool* de conexiones. <mark style="background: #FF5582A6;">Has conseguido que veinte peticiones lleguen a la vez al borde, y el borde las reparte entre varias conexiones hacia el origen, reintroduciendo el jitter que tanto trabajo costó eliminar</mark>.

Las consecuencias de diseño son tres, y ninguna es opcional:

1. **Hay que detectar qué hay delante** antes de interpretar un resultado. Un «no hay carrera» contra un origen detrás de CDN puede ser «la hay y la sincronización no llegó».
2. **El calentamiento de conexión** deja de ser un detalle de rendimiento y pasa a ser parte del método: enviar tráfico previo por la conexión para que las rutas y los *pools* intermedios estén establecidos cuando llegue la ráfaga.
3. **El informe tiene que declarar dónde se sincronizó.** «Ventana explotable medida en el borde» y «ventana explotable medida en el origen» son hallazgos distintos, y confundirlos es prometer una explotabilidad que el operador no va a reproducir.

Y el corolario, que es útil en sí: el jitter que introduce el backend —colas, *workers*, arranques en frío de funciones sin servidor— no lo arregla ninguna sincronización de red. Por eso la puntuación de la ventana tiene que ser **estadística**: una carrera es un fenómeno probabilístico, y una sola ráfaga que no rompe nada no prueba absolutamente nada. Hacen falta *N* ráfagas y una distribución, no un intento.

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| --- | --- |
| *Single-packet attack* nativo | La sincronización sub-milisegundo de Kettle, fuera de Burp y scriptable |
| Detección de ventana explotable | Descubre la carrera en vez de exigir que ya sepas dónde está |
| Heurística de semántica de límite | Prioriza los endpoints con lógica de "una sola vez": canjear, retirar, aplicar, votar |
| Puntuación estadística de la ventana | *N* ráfagas y una distribución; distingue una race explotable de una idempotencia mal hecha |
| Detección del punto de sincronización | Dice si sincronizaste contra el borde o contra el origen — sin eso, el veredicto no es interpretable |
| Calentamiento de conexión | Parte del método, no una optimización: sin él se mide el jitter de establecer rutas |
| *Fallback* a *last-byte sync* | Degrada con honestidad cuando el objetivo no da HTTP/2, y lo dice |
| Salida reproducible | El disparo ganador se puede repetir y documentar como evidencia |

# Funcionalidades secundarias

- **Medición de la dispersión de llegada**: cuánto se separaron realmente las *N* peticiones según el propio servidor (cabeceras de fecha, identificadores de traza, tiempos de respuesta). Es la única forma de saber si la sincronización funcionó o solo se asumió.
- **Detección de clave de idempotencia**: si la API acepta —o exige— una cabecera de idempotencia, la carrera clásica está mitigada por diseño, y eso cambia el objetivo en vez de cerrarlo (¿qué pasa si dos peticiones llevan la **misma** clave? ¿y si una la lleva y otra no?).
- **Modo de solo lectura** para la fase de detección: restringir la ráfaga a operaciones declaradas como reversibles o sin efecto, que es lo que hace la detección usable en producción.
- **Generación del PoC** con la ráfaga exacta, el número de repeticiones y la tasa de éxito observada. Un reporte de carrera sin tasa de éxito se cierra por no reproducible.
- **Integración en CI** del cliente: la misma ráfaga como prueba de regresión después de que arreglen la carrera.

# Casos de uso y actores

**Actores:**

- **Bug hunter frente a una aplicación con lógica de límite**, el caso canónico.
- **Pentester web con una lista de endpoints** y sin tiempo para probarlos a mano uno por uno.
- **Equipo de backend del cliente** (uso defensivo), que necesita una prueba de regresión de la carrera que acaba de arreglar.
- **Auditor de una API de pagos**, donde la clave de idempotencia existe y hay que comprobar que se aplica de verdad.

**Casos de uso:**

- Descubrir cuál de treinta endpoints tiene comportamiento de carrera, en vez de probarlos uno a uno.
- Confirmar una carrera con tasa de éxito medida, no con una captura de pantalla de dos respuestas 200.
- Distinguir «el endpoint es idempotente» de «el endpoint está detrás de un CDN y no llegué a probarlo».
- Dejar la ráfaga en el CI del cliente para que la regresión no vuelva.

# Qué existe ya y dónde se queda corto

**Turbo Intruder** es la referencia y no se discute: implementa *single-packet attack* y *last-byte sync*, y su motor Jython lo hace muy adaptable. `PayloadsAllTheThings` y HackTricks documentan la técnica. Pero todo ese ecosistema es <mark style="background: #FFB8EBA6;">explotación manual dentro de Burp</mark>. `photofinish` no reinventa el *single-packet attack* —lo cita y lo respeta— sino que lo saca a un binario Go automatizable y le pone delante la fase de descubrimiento, exactamente el mismo movimiento que hace el `dyetrace` (03): descubrir el flujo antes de atacar el sumidero, en lugar de asumir que ya lo conoces.

# Lo que la defensa de 2026 te va a romper

- **La mitigación estructural ganó la batalla donde más dinero había.** Las claves de idempotencia son hoy el estándar de las APIs de pago, y donde están bien implementadas la carrera clásica no existe. <mark style="background: #8000E1A6;">Eso desplaza el valor del proyecto: los objetivos jugosos ya no son los endpoints de dinero sino los que nadie blindó</mark> — canjear invitaciones, contadores de intentos de 2FA, límites de uso de una funcionalidad, votaciones, cupones promocionales. La heurística de semántica de límite debería priorizar en ese orden, no en el de «parece que mueve dinero».
- **El borde reintroduce el jitter**, desarrollado arriba. Es el cambio que más falsos negativos produce y el que ninguna documentación de la técnica subraya lo suficiente.
- **La anti-automatización corta la ráfaga antes de que la carrera ocurra.** *Rate-limiting*, defensas de bot y detección de ráfaga pueden rechazar diecinueve de las veinte peticiones, y el resultado se parece mucho a «no hay carrera». La herramienta tiene que **contar cuántas de las N llegaron a procesarse** y negarse a emitir veredicto si no llegaron suficientes.
- **Las arquitecturas sin servidor difuminan la ventana por abajo.** Un endpoint con arranque en frío tiene una varianza de latencia de dos órdenes de magnitud por encima de la ventana que se busca. No es que la carrera no exista: es que la sincronización de red es irrelevante frente a esa dispersión, y hay que medirla antes de concluir nada.
- **HTTP/3 es hacia donde va la técnica, y hoy es el obstáculo.** Sobre QUIC la primitiva es, en teoría, **mejor**: un solo datagrama UDP puede transportar *frames* de varios *streams* independientes, lo que da una sincronización aún más limpia que el truco del *frame* retenido sobre TCP. El problema es práctico: las pilas QUIC de Go no exponen el control de empaquetado a nivel de datagrama que haría falta, así que implementarlo exige o parchear la pila o bajar a construir los paquetes. Es una línea de investigación legítima y **no** debe estar en el primer alcance; prometerla es la forma más rápida de no terminar el proyecto.

# Por qué Go

Dos argumentos, y el segundo es el que convierte este proyecto en ejemplar.

El primero es el control de bajo nivel: `golang.org/x/net/http2` expone el **framer** —escribir *frames* a mano sobre un `net.Conn` propio— y `net` permite gobernar exactamente cuándo se vacía el socket. Esa combinación es justo lo que el *single-packet attack* necesita y lo que `net/http` esconde. Hacerlo desde Python exige una librería que ceda ese control o bajar a sockets perdiendo el resto.

El segundo es la **testabilidad**, que en un proyecto cuyo dominio es el tiempo parece imposible y desde Go 1.25 no lo es. <mark style="background: #ADCCFFA6;">`testing/synctest` da un reloj virtual y la noción de «durablemente bloqueado»: el paquete espera a que **todas** las goroutines de la burbuja estén bloqueadas antes de avanzar el reloj</mark>. Traducido a este proyecto: se puede afirmar en un test, de forma determinista y sin dormir ni un milisegundo real, que las veinte goroutines llegaron al punto de vaciado **antes** de que ninguna continuara. Esa es exactamente la invariante que hace correcto al motor, y es la única forma de probarla sin un laboratorio y sin tests intermitentes.

```go
func TestRafagaLlegaSincronizada(t *testing.T) {
    synctest.Test(t, func(t *testing.T) {
        barrera := make(chan struct{})
        listas := make(chan int, 20)
        for i := range 20 {
            go func() {
                prepararPeticion(i)   // todo menos el frame final
                listas <- i
                <-barrera             // nadie pasa de aquí
                vaciarFrameFinal(i)
            }()
        }
        for range 20 { <-listas }
        synctest.Wait()               // todas durablemente bloqueadas
        close(barrera)                // liberación única
    })
}
```

El tercer motivo, menor pero real: el binario único hace que la herramienta corra en el *runner* de CI del cliente, que es uno de los casos de uso del proyecto y la razón por la que no es otra extensión de Burp.

# Arquitectura

La separación clave es **motor de sincronización / evaluador de resultados**. El motor es inevitablemente sucio —sockets, frames, tiempos— y se prueba con `synctest`. El evaluador —¿esto fue una carrera, o fue idempotencia, o no llegué a probar?— es puro y se prueba contra transcripciones guardadas.

```mermaid
flowchart TB
  CAND["Candidatos<br/>lista del operador · heurística de límite"] --> PRE
  subgraph PRE["Pre-vuelo · condiciona el veredicto"]
    PR1["¿Qué hay delante?<br/>CDN · LB · origen directo"]
    PR2["¿Idempotencia declarada?"]
    PR3["Dispersión base de latencia<br/>¿arranque en frío?"]
    PR4["Calentamiento de conexión"]
  end
  PRE --> MOT
  subgraph MOT["Motor de sincronización · probado con synctest"]
    M1["HTTP/2 · framer<br/>N frames retenidos"]
    M2["Vaciado único del socket"]
    M3["Fallback HTTP/1.1<br/>last-byte sync"]
    M1 --> M2
  end
  MOT --> TGT(["Objetivo"])
  TGT --> OBS["Observador<br/>respuestas · dispersión real · nº procesadas"]
  OBS --> NUC
  subgraph NUC["Evaluador puro · sobre transcripciones"]
    E1["¿Estado inconsistente?"]
    E2["Puntuación estadística<br/>N ráfagas → distribución"]
    E3{"Clasificador de veredicto"}
    E1 --> E2 --> E3
    E3 --> V1["Carrera explotable<br/>+ tasa de éxito"]
    E3 --> V2["Idempotente<br/>(control)"]
    E3 --> V3["NO CONCLUYENTE<br/>no llegaron suficientes peticiones"]
  end
  NUC --> REP["PoC reproducible<br/>+ dónde se sincronizó"]
```

El tercer veredicto —**no concluyente**— es la pieza que la versión anterior no tenía como estado de primera clase, y es la que evita el error más caro del dominio: reportar «no hay carrera» cuando lo cierto es «no llegué a probar».

# Stack de implementación (Go)

| Capa | Elección | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| HTTP/2 de bajo nivel | `golang.org/x/net/http2` (`Framer`) sobre `net.Conn` propio | Escribir *frames* a mano y decidir cuándo se vacía el socket es **el** requisito de la técnica | `net/http` con HTTP/2 — gestiona la conexión por ti y por tanto hace imposible el ataque |
| Control del socket | `net.Dialer` + `TCP_NODELAY` explícito, vaciado manual | Nagle agruparía o retrasaría justo lo que hay que liberar de golpe | Confiar en los valores por defecto — comportamiento distinto por plataforma |
| TLS | `crypto/tls` con ALPN forzado y sesión reutilizada | Hay que negociar `h2` deliberadamente y evitar que el handshake meta latencia en la ráfaga | `utls` — útil para huella, aquí añade complejidad sin aportar a la sincronización |
| Pruebas del motor | **`testing/synctest`** (Go 1.25+) | Prueba determinista de la invariante «todas listas antes de que una pase», sin dormir ni tests intermitentes | `time.Sleep` en los tests — intermitentes por definición, y prueban la máquina, no el código |
| Detección del borde | Análisis de cabeceras de respuesta y de comportamiento de conexión | Saber si hay CDN delante es lo que hace interpretable el veredicto | Asumir conexión directa — produce falsos negativos con aspecto de resultado |
| Estadística de la ventana | `gonum.org/v1/gonum/stat` | Tasa de éxito con intervalo, no un «funcionó una vez»; una carrera es probabilística | Un solo intento — no distingue éxito de casualidad |
| Transcripciones | JSON por ráfaga, versionadas en el repo | El evaluador se prueba en CI contra casos reales guardados, incluido el endpoint idempotente de control | Probar solo contra el laboratorio vivo — lento y no reproducible |
| Heurística de candidatos | Tabla de patrones en YAML embebida con `embed` | La semántica de límite cambia por aplicación; debe ser dato editable, no código | Lista en código — inútil fuera de la aplicación para la que se escribió |
| Concurrencia | Goroutines con barrera explícita (`chan struct{}`) | El patrón «todas preparadas, liberación única» es exactamente un canal cerrado como barrera | `sync.WaitGroup` — coordina el final, no el momento simultáneo de salida |
| CLI | `spf13/cobra` | `detect`, `exploit`, `replay`, `ci` | Flags a mano |

# Plan de implementación por fases

1. **Motor y su prueba (días 1-8).** Framer de HTTP/2 sobre conexión propia, barrera, vaciado único — y la suite con `synctest` que demuestra la invariante. Criterio: el test determinista pasa en CI sin red.
2. **Observador y evaluador (días 9-15).** Medición de dispersión real, conteo de peticiones procesadas, y el clasificador de tres veredictos incluido el **no concluyente**. Probado contra transcripciones guardadas.
3. **Pre-vuelo (días 16-21).** Detección de lo que hay delante, de idempotencia declarada y de la dispersión base, más el calentamiento de conexión. Es lo que hace interpretables los resultados de las fases anteriores.
4. **Detección sistemática (días 22-28).** Heurística de semántica de límite, barrido sobre candidatos, puntuación estadística con *N* ráfagas y el modo de solo lectura.
5. **Explotación, PoC y CI (días 29+).** Disparo dirigido con payload del operador, *fallback* a *last-byte sync*, PoC reproducible y el modo de prueba de regresión.

# Cosas a tener en cuenta

> [!warning]+ Ganar una carrera modifica el estado del cliente
> Disparar veinte "retirar saldo" simultáneos que ganan la carrera mueve dinero, duplica pedidos y gasta cupones reales. <mark style="background: #FF5582A6;">Esto no es una prueba pasiva</mark>: en detección hay que operar sobre acciones reversibles o en *staging*, y en producción solo con autorización explícita y sobre operaciones sin efecto económico. La herramienta debe hacer esa distinción evidente, no enterrarla en la documentación.

- **Necesita HTTP/2 para la precisión buena.** Contra un objetivo solo-HTTP/1.1 hay que degradar a *last-byte sync* y reconocer que la ventana efectiva se ensancha. HTTP/3 es mejor en teoría y hoy no está al alcance en Go, como se explica arriba.
- **El jitter del servidor no lo arregla la red.** Si el backend introduce su propia variabilidad —colas, *workers*, bloqueos, arranques en frío—, la ventana se difumina por mucho que las peticiones lleguen juntas. Hay que medir esa dispersión, no asumir que la sincronización de red basta.
- **Falsos positivos de detección.** Una respuesta duplicada puede ser idempotencia mal implementada, no una race explotable. La detección propone candidatos; la confirmación con el disparo real la hace el operador.
- **La anti-automatización puede matar la ráfaga.** *Rate-limiting* o defensas de bot pueden cortar la ráfaga antes de que la carrera ocurra. La herramienta tiene que distinguir "no hay race" de "no llegué a probar" —confundirlos es reportar un falso negativo con confianza—.
- **Una ráfaga no es una medición.** Las carreras son probabilísticas: si la ventana es de 200 µs y la dispersión de 1 ms, ganarás una de cada cinco veces. Reportar «no explotable» tras un intento es el error más común del dominio y el más fácil de evitar.
- **La reproducibilidad es el hallazgo.** Un triador que no puede repetir la carrera cierra el reporte. La tasa de éxito medida sobre *N* intentos **es** la evidencia, no un adorno.

# Dónde se tuerce

- **Se persigue HTTP/3 desde el principio.** Es la parte intelectualmente más atractiva, exige parchear o reimplementar una pila QUIC, y consume el proyecto entero sin haber entregado la parte que sí es viable.
- **Se empieza por la detección.** Sin el motor funcionando y **probado**, la detección dispara ráfagas mal sincronizadas y concluye que no hay carreras en ningún sitio. La fase 1 es el motor por eso.
- **No se mide dónde se sincronizó.** El resultado es una herramienta que da negativos confiados contra cualquier objetivo detrás de un CDN, es decir, contra casi todos.
- **Los tests usan `time.Sleep`.** El clásico: la suite pasa en el portátil, falla en el CI, y acaba desactivada. `synctest` existe exactamente para esto desde Go 1.25, y usarlo bien es, de paso, el mejor argumento técnico del README.
- **Se añade el crawler.** «Ya que detecto carreras, busco yo los endpoints». Otro DAST, y el proyecto se diluye.

# Fuera de alcance

No es un *crawler* ni un escáner web generalista: se le entregan los candidatos o una heurística acotada. No reimplementa Burp. No incluye HTTP/3 en el primer alcance. Y termina en "esta carrera es explotable y vale esto", no en un exploit de lógica de negocio completo —eso lo construye el operador con la ventana ya confirmada—.

# El entregable

**Criterio de terminado.** Sobre un laboratorio con una race explotable (aplicar el mismo cupón varias veces, o retirar un saldo dos veces), la detecta partiendo solo de la lista de endpoints y la confirma con el *single-packet attack* **con una tasa de éxito medida sobre N intentos**; **no** reporta falso positivo sobre un endpoint idempotente puesto ahí como control; emite «no concluyente» —y no «no vulnerable»— cuando la anti-automatización impide que lleguen suficientes peticiones; declara en el informe si sincronizó contra el borde o contra el origen; y su suite de `synctest` demuestra la invariante del motor de forma determinista en CI, sin red.

**La métrica de impacto.** <mark style="background: #FF5582A6;">La dispersión de llegada que consigue, en microsegundos, frente a una ráfaga concurrente ingenua</mark>, medida sobre el mismo objetivo. La forma de la cifra es «de 14 ms de dispersión con veinte goroutines sueltas a 180 µs con el *frame* retenido», que es el número que demuestra que el motor funciona de verdad y no por suerte. La métrica de apoyo, la del valor real: **cuántos endpoints de treinta resultaron tener comportamiento de carrera**, y cuántos de esos habrían pasado desapercibidos probándolos a mano con el tiempo disponible.

**El laboratorio.** `docker compose` con una aplicación que expone, a propósito, cinco comportamientos distintos: una carrera clásica de saldo, una de canje de cupón, un endpoint **idempotente de control** (que no debe dar positivo), uno con clave de idempotencia bien implementada, y uno protegido por límite de tasa agresivo (que debe producir «no concluyente»). Más dos despliegues del mismo backend: uno directo y otro detrás de un proxy que reorigina, para que la diferencia entre sincronizar en el borde y en el origen sea medible.

**La demo.** El veredicto de tres estados, en treinta segundos: la herramienta pasa por los cinco endpoints y devuelve *explotable con 38 % de éxito*, *idempotente*, *mitigado por clave de idempotencia* y *no concluyente — solo 3 de 20 peticiones llegaron a procesarse*. Ese último es el que vende el proyecto, porque es lo que cualquier otra herramienta habría reportado como «no vulnerable». El README abre con el problema: *tu escáner dijo que no había carrera; lo que pasó es que diecisiete de tus veinte peticiones nunca llegaron*.

# Conexiones en el vault

La base teórica está en [[00 - Fundamentos de Race Conditions (TOCTOU)]] y [[01 - Explotación clásica de Race Conditions]]; la técnica que `photofinish` implementa es literalmente [[02 - El single-packet attack (modernización 2023)]], y su cara defensiva, [[03 - Detección, prevención y arsenal de Race Conditions]]. La filosofía de descubrir la ventana antes de dispararla es la misma del [[03 - Rastreador de flujo de datos de caja negra]], y la disciplina de probar código cuyo dominio es el tiempo está en el [[35 - Estándar de ingeniería del catálogo Go]].

> [!info]+ Fuentes
> - James Kettle, [*Smashing the state machine — the true potential of web race conditions*](https://portswigger.net/research/smashing-the-state-machine), PortSwigger Research / DEF CON 31, 2023 — la investigación que introduce el *single-packet attack*, el calentamiento de conexión y el problema del jitter del backend (consultado 2026-08-04).
> - James Kettle, [*The single-packet attack — making remote race-conditions 'local'*](https://portswigger.net/research/the-single-packet-attack-making-remote-race-conditions-local) — el detalle de la sincronización sobre HTTP/2 que hay que reimplementar.
> - PortSwigger, [`Turbo Intruder`](https://github.com/PortSwigger/turbo-intruder) — la implementación de referencia dentro de Burp, de la que `photofinish` se diferencia por ser *standalone* y por detectar además de explotar.
> - Go, [documentación de `testing/synctest`](https://pkg.go.dev/testing/synctest) — reloj virtual y semántica de «durablemente bloqueado», estable desde Go 1.25; es la pieza que hace determinista la prueba del motor (consultado 2026-12-28).
