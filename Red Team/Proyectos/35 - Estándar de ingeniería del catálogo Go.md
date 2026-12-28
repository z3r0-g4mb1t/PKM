---
tags:
  - Proyectos
  - Go
  - Pentesting
Descripción: "El contrato común del tramo Go del catálogo: qué problemas merecen Go y no Python, el stack, el tiempo virtualizado como herramienta de test, y la huella doble que deja un binario Go en 2026"
Fecha de actualización: 2026-12-28
Nota previa: "[[34 - Estándar de ingeniería del catálogo Python]]"
Nota siguiente: "[[36 - Perfilador pasivo de puerto de acceso]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Referencia
Esfuerzo: —
Lenguaje: Go
---

El tramo Go del catálogo —de la [[00 - Guardián de alcance para engagements]] a la [[16 - Explotador unificado de inyección SQL y NoSQL]], diecisiete notas contiguas— se escribió antes que el tramo Python y nunca recibió la capa de ingeniería que aquel sí tiene. Esta nota es su equivalente, no su traducción: el criterio de admisión, la disciplina de portfolio y los niveles de publicación ya están resueltos en el [[34 - Estándar de ingeniería del catálogo Python]] y **valen igual aquí**, así que no se repiten. Lo que sí es propio del tramo Go, y es lo que contiene esta nota, son cuatro cosas: por qué estos diecisiete problemas son de Go y no de Python, el stack con sus decisiones duras, el tiempo virtualizado como herramienta de test, y una huella que en Python no existe porque Python no se deja en el endpoint del cliente.

# La línea que divide el catálogo

La pregunta «¿Go o Python?» se contesta mal casi siempre, porque se contesta por gusto. El catálogo la contesta por la **naturaleza del problema duro**, y la división resultante es nítida:

<mark style="background: #ADCCFFA6;">Go va donde el problema duro es de sistemas, red o despliegue; Python va donde el problema duro es la decisión</mark>. Un proxy que valida cada conexión antes de reenviarla, un agente que se deja en un host comprometido, un motor que sincroniza veinte peticiones en un solo paquete TCP, un demonio que mantiene un canal: eso es Go. Un modelo de *yield* de cracking, un solver SMT que decide si hay escape de un sandbox, un ataque adversarial *query-efficient*, una reevaluación de ACEs en orden canónico: eso es Python, porque lo caro de escribir es el razonamiento y no el transporte.

| Lo que decide | Tramo | Por qué |
| - | - | - |
| Hay que dejarlo corriendo en una máquina del cliente | **Go** | Binario estático único; no hay `python3` ni `uv` en un *jump box* endurecido |
| El valor está en el control exacto de los bytes en el cable | **Go** | `net/http` se puede puentear; una librería de alto nivel «arregla» la malformación que quieres probar |
| El valor está en barrer una superficie grande en paralelo | **Go** | Goroutines + `errgroup` con cancelación limpia, sin GIL ni `asyncio` contagioso |
| El valor está en un modelo, un solver o una estadística | **Python** | `scipy`, `z3`, `scikit-learn`; en Go eso se construye a mano o no existe |
| El valor está en parsear un formato raro ya resuelto en pip | **Python** | Reimplementar un parser de DOCX en Go es coste sin ganancia |

> [!important]+ El test de una línea
> Si la herramienta tiene que **correr en un sitio donde tú no controlas el entorno**, es Go. Si tiene que **pensar**, es Python. El [[16 - Explotador unificado de inyección SQL y NoSQL]] es el caso límite y por eso es el único proyecto del catálogo que dedica una sección entera a justificar su lenguaje: barre superficie (Go) pero su oráculo ciego es estadística pura (Python). Ganó Go porque la estadística es el 10 % del proyecto y el barrido es el 70 %.

# El contrato de ingeniería

El mapa general tarea → librería ya vive en [[00 - Arsenal de librerías Go ofensivas]] y no se duplica. Esto son solo las decisiones **transversales al catálogo**, las que un proyecto no puede cambiar sin romper la promesa que todos hacen.

| Capa | Elección | El porqué senior |
| - | - | - |
| Toolchain | Go 1.25 como mínimo, 1.26 preferido | 1.25 estabiliza `testing/synctest`, que es la pieza que hace testeable medio catálogo. 1.26 (febrero 2026) trae `crypto/hpke` —la primitiva de ECH— y activa el GC *Green Tea* por defecto |
| Enlazado | `CGO_ENABLED=0`, siempre | **No es un flag de build, es un requisito de producto.** Con cgo pierdes el binario único, la cross-compilación desde tu portátil y la portabilidad a una base sin `libc` compatible. El proyecto que «necesita cgo» tiene que justificarlo o rediseñarse |
| Persistencia local | `modernc.org/sqlite` o `go.etcd.io/bbolt` | Corolario del anterior: `mattn/go-sqlite3` exige compilador C y rompe el binario único. La traducción pura-Go cuesta del orden de **2× el tiempo de CPU de SQLite en C** (benchmark propio de `modernc`, septiembre 2026, SQLite 3.53.4) — irrelevante para un índice de engagement, decisivo si el proyecto hiciera analítica |
| Concurrencia y ritmo | `x/sync/errgroup` + `x/time/rate` | <mark style="background: #FFB8EBA6;">El presupuesto de ruido es una primitiva de primera clase, no una opción</mark>. Un limitador por token-bucket es lo que separa «sondeo calibrado» de «generador de alertas con grafo bonito» |
| Tiempo | Reloj inyectado, nunca `time.Now()` directo | Requisito para que `synctest` funcione. Ver la sección siguiente, que es la que más cambia el diseño |
| Trazas | `log/slog` (stdlib desde 1.21) | Igual que `structlog` en Python: no es higiene, es **cadena de custodia**. JSON estructurado, append-only, con la petición y la respuesta crudas |
| Estadística | `gonum.org/v1/gonum/stat` y `.../graph` | En Go no hay `scipy`. `gonum/stat` da los tests (Mann-Whitney para oráculos temporales) y `gonum/graph/network` la centralidad que necesita el cartógrafo de red |
| CLI | `spf13/cobra` + `spf13/viper` | Subcomandos y configuración en capas; es lo que esperan los usuarios del ecosistema (`nuclei`, `subfinder`, `ffuf` son todos así) |
| Distribución | `goreleaser` | Binarios multiplataforma firmados y con SBOM, desde una etiqueta de git. El artefacto de portfolio es el *release*, no el `go install` |
| Calidad | `go test -race`, `golangci-lint`, `go vet` | `-race` es obligatorio: todos estos proyectos son concurrentes y el bug caro es la carrera que solo aparece en el engagement |

> [!warning]+ La ausencia de `mypy --strict` hay que compensarla
> El tramo Python se apoya en `mypy --strict` y `pydantic` para que un `None` no convierta un «no vulnerable» en un falso negativo. Go tipa estáticamente de serie, pero <mark style="background: #FF5582A6;">su agujero equivalente es el valor cero</mark>: una `struct` sin inicializar no es un error, es un objeto lleno de `0`, `""` y `nil` que parece válido. Un `Veredicto{}` vacío se lee como «no explotable». La contramedida es la misma disciplina de frontera: constructores que validan y devuelven `(T, error)`, nunca campos exportados que cualquiera rellena a medias.

# La arquitectura por defecto, y el antipatrón que la mata

El tramo Python describe su forma como hexagonal: núcleo puro rodeado de adaptadores. En Go **la intención es la misma y la forma es distinta**, y confundirlas produce el peor código Go que existe.

La regla que gobierna: <mark style="background: #ADCCFFA6;">las interfaces se declaran en el paquete que las consume, no en el que las implementa</mark>, y son pequeñas —una o dos funciones—. El núcleo de decisión son funciones sobre tipos de valor, sin estado y sin red; todo lo sucio entra por un parámetro.

```mermaid
flowchart LR
  subgraph nucleo["Núcleo · puro y determinista"]
    DEC["Decidir(ctx, Entrada) (Veredicto, error)"]
  end
  subgraph puertos["Interfaces declaradas AQUÍ, en el consumidor"]
    P1["Clock<br/>Now() · After(d)"]
    P2["Transport<br/>Send(ctx, raw) (Resp, error)"]
    P3["Sink<br/>Emit(Veredicto) error"]
  end
  nucleo --> puertos
  P1 -.implementan.-> R1["realClock"]
  P1 -.-> R2["synctest · reloj virtual"]
  P2 -.-> R3["rawhttp · bytes exactos"]
  P2 -.-> R4["uTLS · huella de navegador"]
  P2 -.-> R5["replayTransport · pcap/fixtures"]
  P3 -.-> R6["slog JSON · evidencia"]
  P3 -.-> R7["informe markdown"]
```

Las tres implementaciones de la derecha que importan son las **falsas**: `synctest` para el reloj, el transporte de *replay* para la red y el `Sink` de memoria para los asertos. Son lo que hace que la suite corra sin objetivo, sin laboratorio y sin esperar — el `AdaptadorOffline` del tramo Python, con otro nombre.

> [!danger]+ El antipatrón: Go escrito como si fuera Java
> Paquetes `interfaces/`, `models/`, `services/`, `utils/`; una interfaz por cada struct «por si acaso»; constructores `NewXServiceImpl`. Produce indirección sin ganancia y es la señal que un revisor con experiencia en Go detecta en treinta segundos. <mark style="background: #8000E1A6;">En un portfolio, la estructura del repo se lee antes que el código</mark>: paquetes por dominio (`scope/`, `resolver/`, `proxy/`), `internal/` para lo que no es API pública, y `cmd/<binario>/main.go` con lo mínimo.

El patrón que más se repite en el tramo Go es la **estrategia sobre el paso central**, igual que en Python: los motores de datastore del `janus` (16), los módulos de auditoría del `mcphound` (08), las fuentes de telemetría del `blindspot` (11). Todas declaran una interfaz de dos métodos y se recorren ordenadas por coste.

# El tiempo es el dominio: `testing/synctest`

Esta es la sección que debería cambiar cómo se escribe el tramo Go, y la razón por la que el mínimo de toolchain es 1.25.

Cuenta cuántos de estos diecisiete proyectos tienen el **tiempo** en el centro de su lógica, no en los bordes: la ventana temporal del engagement y el TTL de la caché DNS del `scopeguard` (00); el perfil de intervalos del `mirror` (02); la *observation window* y la cadencia por política del `sprayplan` (04); el espaciado de sondas del `reachmap` (06); el modelo de *primera vez visto* del `fresheye` (09); el TTL corto del rebinding del `farside` (10); la cadencia con presupuesto del `perturbo` (12); la ventana sub-milisegundo del `photofinish` (13); el jitter del beacon del `lowprofile` (15); el oráculo temporal del `janus` (16). <mark style="background: #FFB86CA6;">Once de diecisiete</mark>.

La forma tradicional de probar eso es `time.Sleep` en el test, y tiene dos consecuencias que se pagan siempre: la suite tarda minutos y **es inestable**, porque un `Sleep(100ms)` que valida una ventana de 100 ms falla una vez de cada cincuenta en un *runner* cargado. El resultado práctico es que esos tests acaban desactivados, y la lógica temporal —el valor del proyecto— queda sin cubrir.

`testing/synctest` —experimento en Go 1.24, estable en 1.25— resuelve justo eso: ejecuta el test en una **burbuja** donde el reloj es virtual. Cuando todas las goroutines de la burbuja quedan *durablemente bloqueadas*, el reloj salta hacia delante instantáneamente. Una ventana de observación de 30 minutos se prueba en microsegundos y de forma determinista.

```go
func TestVentanaDeBloqueoExpira(t *testing.T) {
    synctest.Test(t, func(t *testing.T) {
        p := NuevoPlanificador(Politica{Umbral: 5, Ventana: 30 * time.Minute})
        p.RegistrarFallo("a.ferrer", time.Now())

        time.Sleep(29 * time.Minute)      // instantáneo: reloj virtual
        synctest.Wait()                    // espera a que todo quede quieto
        if p.Presupuesto("a.ferrer") != 4 {
            t.Fatal("la ventana no debería haber expirado todavía")
        }

        time.Sleep(2 * time.Minute)
        synctest.Wait()
        if p.Presupuesto("a.ferrer") != 5 {
            t.Fatal("tras la ventana, el presupuesto se restaura")
        }
    })
}
```

> [!important]+ Lo que `synctest` NO hace, y por qué eso es bueno
> La burbuja falla si una goroutine se bloquea en algo de fuera —un socket real, un fichero—, porque eso no es «durablemente bloqueado». <mark style="background: #FFB8EBA6;">Esa limitación es la que fuerza la arquitectura correcta</mark>: para poder usar `synctest` tienes que haber separado la decisión temporal de la E/S real, es decir, tienes que haber metido el reloj y el transporte detrás de interfaces. No prueba la red; prueba el **razonamiento** sobre el tiempo, que es donde viven los bugs caros de este catálogo.

La contrapartida honesta: `synctest` no sustituye la medición real. El `photofinish` (13) tiene que medir el jitter real del backend y el `mirror` (02) la distribución real de intervalos; eso exige el laboratorio. `synctest` cubre la mitad determinista —que el planificador no solape ventanas, que el limitador respete la cadencia, que el TTL caduque cuando toca— y esa mitad hoy no la cubre nadie.

# La huella del tramo Go: dos planos, no uno

El tramo Python tiene un problema de huella: su cliente HTTP. El tramo Go tiene **dos**, y el segundo no existe en Python porque Python no se deja corriendo en el endpoint del cliente.

## En la red: tu JA4 no dice «script», dice «herramienta ofensiva»

La situación de Go es peor que la de Python, y de forma contraintuitiva. Un JA4 de `python-requests` identifica *un script*, que podría ser cualquier cosa, incluido un cliente de integración legítimo. El JA4 del `crypto/tls` de Go identifica *un binario Go*, y en el tráfico que llega a un WAF los binarios Go que escanean son, abrumadoramente, `nuclei`, `httpx`, `ffuf`, `katana`, `subfinder` y compañía. <mark style="background: #FF5582A6;">La huella por defecto de Go no te hace parecer genérico: te clasifica como tooling de pentesting</mark>. La consecuencia de diseño es la misma que en Python: el transporte es un puerto, y detrás caben `crypto/tls` (laboratorio), `refraction-networking/utls` (huella de navegador) y `projectdiscovery/rawhttp` (bytes crudos del fuzzer).

Tres hechos de 2026 que el tramo Go escribió en agosto y que hay que incorporar:

- **Chrome permuta las extensiones del `ClientHello`** desde la versión 110 (enero de 2023): el orden es aleatorio por conexión, con del orden de 15! permutaciones posibles, así que cada conexión de Chrome produce un **JA3 distinto**. JA4 lo tolera porque **ordena** la lista de extensiones antes de hashear; la variante `JA4_r` conserva el orden original. Corolario operativo: <mark style="background: #8000E1A6;">comparar «el orden literal de las extensiones» contra un perfil de navegador no significa nada</mark> — lo comparable es el JA4 ordenado, y el orden solo sirve como señal cuando el cliente **no** permuta, que es precisamente el caso de las herramientas.
- **ECH es ya RFC 9849** (Proposed Standard, marzo de 2026) y cifra el `ClientHello` entero, SNI incluido. Para el `scopeguard` (00) eso rompe la validación por nombre en el proxy; para el `mirror` (02) cambia la superficie, porque lo fingerprinteable pasa a ser el `ClientHello` **externo**. El despliegue real sigue concentradísimo —una medición de IFIP Networking 2026 lo cifra en torno al millón de despliegues activos, el 99,99 % bajo Cloudflare—, así que hoy es un caso a modelar, no la norma. Go 1.26 trae `crypto/hpke` (RFC 9180), que es la primitiva sobre la que ECH se construye.
- **HTTP/3 dejó de ser opcional como señal.** Un cliente que se declara Chrome y nunca intenta `h3` contra un servidor que lo ofrece es una incoherencia barata de detectar, y el fingerprint de QUIC se calcula antes de la primera petición HTTP/3. En Go, `quic-go` es la pieza; dejarlo fuera de la primera versión es razonable, dejarlo fuera de la arquitectura no.

## En el host: el binario es la firma

[[02 - OPSEC del binario Go]] ya cubre el detalle —`gopclntab` que reconstruye nombres tras el *strip*, `go version -m` que extrae módulos y *build settings*, `GoReSym`, `garble` y su límite honesto— y aquí no se repite. Lo que añade este estándar es la **consecuencia para el catálogo**: los proyectos que se despliegan en el host del cliente —`flightrec` (01), los agentes del `reachmap` (06), `blindspot` (11), `lowprofile` (15)— arrastran una huella que los proyectos de red no tienen, y eso cambia el criterio de terminado. Un agente desplegado sin `-trimpath` lleva tu ruta de compilación —y tu nombre de usuario— dentro.

> [!danger]+ El cambio de 2026 que reescribe el proyecto 11
> Microsoft está sacando a los productos de seguridad del kernel con el **Windows Endpoint Security Platform**: un componente de kernel propio (`wesp.sys`) recoge los eventos y la lógica de detección del fabricante pasa a espacio de usuario (`espclient.dll`). Las primeras versiones de fabricante se esperan para finales de 2026 y el grueso en 2027, con convivencia larga de los dos modelos. Para el `blindspot` (11) eso no es un detalle: <mark style="background: #FF5582A6;">el diff `.text` memoria ↔ disco deja de ser la señal principal</mark> y aparece una superficie nueva que enumerar —qué productos están registrados contra WESP y qué eventos consumen—. Un auditor de visibilidad que solo mire *hooks* de `ntdll` medirá, dentro de poco, el modelo antiguo.

Y en el otro sistema operativo, el que el tramo Go ignora por completo: en Linux el sensor es eBPF, enganchado a *tracepoints* de syscall y a *hooks* LSM, con sus propios puntos ciegos documentados —`io_uring` como vía de E/S que no pasa por las sondas de syscall, y rootkits eBPF que evaden `ss` y `bpftool`—. Un auditor de visibilidad que solo hable Windows cubre media realidad de 2026.

# El entregable de portfolio, en versión Go

Rige lo del [[34 - Estándar de ingeniería del catálogo Python]] —la métrica de dominio, el laboratorio reproducible, el README de treinta segundos, la demo del caso difícil— con tres añadidos que son del lenguaje:

1. **El *release*, no el repo.** `goreleaser` produciendo binarios para `linux/amd64`, `linux/arm64`, `windows/amd64` y `darwin/arm64`, con *checksums* y SBOM. Que un reclutador pueda descargar un binario y ejecutarlo en treinta segundos vale más que cualquier sección de arquitectura.
2. **La suite que corre sin nada.** `go test ./...` en un *runner* limpio, sin red, sin Docker, en segundos. Es lo que `synctest` y los transportes de *replay* compran, y es verificable de un vistazo en el badge de CI.
3. **`-race` en CI, visible.** Un proyecto concurrente con el detector de carreras activo en cada *push* es una afirmación que se puede comprobar.

# Dónde se tuercen los proyectos Go

A los cuatro modos de fallo del tramo Python —la fase 3 que nunca llega, el alcance que se ensancha, la herramienta que solo funciona en el laboratorio, medir lo fácil— el tramo Go añade tres propios:

- **Reimplementar lo que la stdlib ya hace.** Go invita a escribirlo todo desde cero porque es cómodo hacerlo. Un *pool* de workers a mano cuando `errgroup.SetLimit` ya está, un limitador propio cuando `x/time/rate` existe. Cada línea reinventada es una línea que hay que mantener y que un revisor va a leer preguntándose por qué.
- **El goroutine leak silencioso.** Un `for` que lanza goroutines y no propaga `context.Context` funciona en el test y acumula memoria durante las ocho horas del engagement. Es el bug caro específico de este lenguaje, y el que `-race` **no** caza: para eso están `goleak` y pasar `ctx` como primer parámetro siempre.
- **La deriva hacia el framework.** El `overwatch` (14) y el `lowprofile` (15) son los candidatos obvios: en cuanto se les añade *tasking* o una capa de plugins, dejan de ser el proyecto y se convierten en un Sliver peor. La sección «Fuera de alcance» de cada nota existe por esto, y en el tramo Go hay que defenderla más, porque Go hace fácil crecer.

# Conexiones en el vault

Rige sobre el tramo Go del catálogo, de la [[00 - Guardián de alcance para engagements]] a la [[16 - Explotador unificado de inyección SQL y NoSQL]] — diecisiete notas contiguas desde la renumeración del 2026-12-28, que sacó el `janus` del rango Python en el que había quedado. Su gemela y complemento es el [[34 - Estándar de ingeniería del catálogo Python]], que conserva lo común: criterio de admisión, métrica de impacto, laboratorio y niveles de publicación.

La base del lenguaje está en [[00 - Por qué Go para el hacking]] y [[13 - Goroutines, channels y concurrencia]]; la toolchain y sus flags, en [[02 - Toolchain y compilación]]; el mapa de librerías, en [[00 - Arsenal de librerías Go ofensivas]] y [[01 - Herramientas del ecosistema Go ofensivo]]; y la huella del binario, en [[02 - OPSEC del binario Go]]. La doctrina de huella de red que sostiene toda la sección de fingerprint vive en [[08 - Cómo te ve el defensor]], [[27 - Evasión en recon y fuzzing]] y [[01 - Frameworks de threat intelligence y la Pyramid of Pain]].

> [!info]+ Fuentes
> - Go, [notas de la versión 1.26](https://go.dev/doc/go1.26) y [anuncio de Go 1.26](https://go.dev/blog/go1.26) (10 de febrero de 2026) — `crypto/hpke` (RFC 9180), *Green Tea GC* por defecto y la reescritura de `go fix` (consultado 2026-12-28).
> - Go, [`testing/synctest`](https://pkg.go.dev/testing/synctest) — `Test` y `Wait`, añadidos en 1.25.0; la semántica de «durablemente bloqueado» y el reloj virtual de la burbuja.
> - Fastly, [*A first look at Chrome's TLS ClientHello permutation in the wild*](https://www.fastly.com/blog/a-first-look-at-chromes-tls-clienthello-permutation-in-the-wild) — la permutación desde Chrome 110, el volumen de permutaciones y el efecto sobre JA3.
> - IETF, [RFC 9849 — *TLS Encrypted Client Hello*](https://datatracker.ietf.org/doc/rfc9849/) (Proposed Standard, marzo 2026) y el [draft de consideraciones de despliegue](https://www.ietf.org/archive/id/draft-campling-ech-deployment-considerations-12.txt) — el cifrado del `ClientHello` completo y la pérdida de visibilidad del SNI.
> - Microsoft, [*The Windows Resiliency Initiative*](https://blogs.windows.com/windowsexperience/2025/06/26/the-windows-resiliency-initiative-building-resilience-for-a-future-ready-enterprise/) y Jonathan Johnson, [*A first look inside the Windows Endpoint Security Platform*](https://jonny-jhnson.dev/blog/a-first-look-inside-the-windows-endpoint-security-platform/) — `wesp.sys`, `espclient.dll` y el movimiento de la lógica de detección a espacio de usuario.
> - Datadog Security Labs, [*Detection primitives for eBPF rootkits*](https://securitylabs.datadoghq.com/articles/detection-primitives-for-ebpf-rootkits/) (julio 2026) — *tracepoints* de syscall, *hooks* LSM y el punto ciego de `io_uring` en el sensor de Linux.
> - [`modernc.org/sqlite`](https://pkg.go.dev/modernc.org/sqlite) — driver SQLite sin cgo y su propio benchmark de coste de CPU frente a la implementación en C.
