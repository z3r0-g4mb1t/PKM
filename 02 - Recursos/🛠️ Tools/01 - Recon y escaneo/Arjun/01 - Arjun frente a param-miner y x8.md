---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Fuzzing
  - Tipo/Arsenal
Descripción: "Las tres herramientas del nicho comparadas por lo que de verdad las diferencia: plantillas de inyección, modo cabeceras y verificación de hallazgos"
Fecha de actualización: 2026-12-14
Nota previa: "[[00 - Arjun y el descubrimiento de parámetros ocultos]]"
Nota siguiente:
Area: "[[Arjun.base|Arjun]]"
---

Las tres hacen lo mismo de lejos —adivinar nombres de parámetros— y son muy distintas de cerca. <mark style="background: #ADCCFFA6;">La diferencia no es la velocidad: es dónde pueden inyectar y qué hacen con lo que encuentran</mark>.

| | **arjun** 2.2.7 | **param-miner** | **x8** 4.3.1 |
| - | - | - | - |
| Lenguaje | Python | Java (extensión de Burp) | Rust |
| Dónde corre | CLI | <mark style="background: #FFB8EBA6;">Dentro de Burp</mark> | CLI |
| Parámetros de URL y cuerpo | Sí | Sí | Sí |
| Cabeceras | No | **Sí** | **Sí** (`--headers`) |
| Cookies | No | **Sí** | Vía plantilla |
| Puntos de inyección arbitrarios | No | No | <mark style="background: #FF5582A6;">**Sí** (plantillas con `%s`)</mark> |
| Fuentes pasivas | **Sí** (Wayback, CommonCrawl, OTX) | No | No |
| Verificación de hallazgos | No | No | **Sí** (`--verify`) |
| Valores no aleatorios (`admin=true`) | No | No | **Sí** |
| Enfoque característico | Rápido y masivo | Cache poisoning | Precisión y casos difíciles |

# arjun: el barrido inicial

Lo que no tienen las otras dos es **`--passive`**: nombres que el endpoint recibió de verdad, recuperados de archivos históricos, a coste cero de peticiones. En un programa con cientos de endpoints, esa pasada es la primera y la que más rinde por unidad de esfuerzo.

Su límite es el alcance: solo query y cuerpo, y nada de cabeceras ni cookies.

```shell-session
$ arjun -i endpoints.txt --passive -oJ pasivo.json
$ arjun -i endpoints.txt -m JSON -t 10 --rate-limit 20 -oJ activo.json
```

# param-miner: el nicho del cache poisoning

Extensión de Burp de PortSwigger, nacida de la investigación de James Kettle sobre [envenenamiento de caché](https://portswigger.net/research/practical-web-cache-poisoning). Su diferencial no es encontrar parámetros de formulario sino <mark style="background: #FFB86CA6;">encontrar **cabeceras** y parámetros que la aplicación procesa pero la caché **no** incluye en su clave</mark> — los llamados *unkeyed inputs*.

Esa es una clase de hallazgo distinta: no "hay un parámetro oculto" sino "hay una entrada que afecta a la respuesta y queda cacheada para todos los usuarios", que convierte un XSS reflejado en uno persistente y de alcance global.

Ventajas operativas por vivir dentro de Burp:
- Hereda la **sesión, las cabeceras y el alcance** ya configurados en el proxy.
- Se lanza desde el menú contextual sobre cualquier petición del historial.
- Los hallazgos aparecen en el panel de *Issues* con la petición y respuesta completas.

Su límite: necesita Burp (Pro para un uso cómodo) y no sirve para barridos de miles de URLs desde un script.

# x8: el que inyecta donde quieras

La herramienta más capaz de las tres, y la peor conocida. Su diferencial es el **sistema de plantillas**: en lugar de asumir que los parámetros van en la query o en un cuerpo plano, le das la forma exacta de la petición y un marcador `%s` donde debe inyectar.

```shell-session
# Parámetros dentro de un objeto JSON anidado
$ x8 -u https://target/api/v2/search --body '{"filters":{%s},"page":1}' -w params.txt

# Modo cabeceras
$ x8 -u https://target/ --headers -w headers.txt --mimic-browser

# Barrido grande, con verificación y cuidado por host
$ x8 -u https://target/ -w large.txt --verify --strict --one-worker-per-host -L
```

| Opción | Qué resuelve |
| - | - |
| `-b` / `--body '{"x":{%s}}'` | <mark style="background: #8000E1A6;">Inyección en cualquier estructura</mark>: JSON anidado, XML, GraphQL |
| `--headers` | Cambia a descubrimiento de cabeceras |
| `--verify` | **Revalida** cada parámetro encontrado |
| `--strict` | Solo reporta los que cambian partes distintas de la página |
| `--reflected-only` | Desactiva la comparación y busca solo reflejo |
| `--mimic-browser` | Añade las cabeceras que pone un navegador real |
| `--one-worker-per-host` | Un hilo por host: evita castigar a uno solo |
| `--encode` | Codifica query o cuerpo (`&` → `%26`) |
| `-B` | Equivale a `-x http://localhost:8080` (a Burp) |
| `--disable-custom-parameters` | Desactiva la prueba automática de `admin=true` y similares |

Dos cosas que solo hace x8:

**Parámetros con valores no aleatorios.** Las otras dos envían `param=valoraleatorio` y buscan una anomalía. Pero `debug=cadenaaleatoria` no hace nada, mientras que `debug=true` sí. <mark style="background: #FF5582A6;">x8 prueba automáticamente los pares valor-booleano típicos</mark> (`admin=true`, `debug=1`), y eso descubre banderas que arjun y param-miner declaran como inexistentes.

**`--verify` y `--strict`.** El problema crónico de esta familia de herramientas son los falsos positivos: una página con un contador, un anuncio rotatorio o un timestamp genera anomalías continuamente. `--verify` repite cada hallazgo, y `--strict` solo reporta los que alteran partes de la página distintas entre sí.

> [!warning]+
> Las tres comparten el mismo talón de Aquiles: <mark style="background: #FF5582A6;">una página inestable produce decenas de parámetros falsos</mark>. El síntoma es inconfundible: la herramienta reporta 40 parámetros con nombres sin relación entre sí. Ninguno es real.
>
> Qué hacer, por orden: (1) repetir con `--stable` en arjun o `--verify --strict` en x8; (2) bajar el tamaño de bloque (`-c 50`); (3) comprobar a mano si la respuesta cambia entre dos peticiones idénticas — si cambia, ninguna de las tres puede funcionar y el descubrimiento hay que hacerlo contra una parte estable de la respuesta (un código, una cabecera) con un script propio.

# El flujo que usa las tres

```mermaid
flowchart TD
    A[Endpoints descubiertos] --> B["arjun --passive<br/>nombres históricos, 0 peticiones"]
    B --> C["arjun -m JSON<br/>barrido masivo del diccionario"]
    C --> D{¿Endpoint interesante?}
    D -- No --> E[Siguiente endpoint]
    D -- Sí --> F["x8 --verify --strict<br/>precisión y valores booleanos"]
    F --> G["x8 --headers<br/>cabeceras procesadas"]
    G --> H{¿Hay caché delante?}
    H -- Sí --> I["param-miner en Burp<br/>unkeyed inputs"]
    H -- No --> J[Parámetros confirmados]
    I --> J
    J --> K["Fuzzing de inyección<br/>nuclei -dast / sqlmap"]
```

<mark style="background: #FFB8EBA6;">No son alternativas: son fases</mark>. arjun barre barato y amplio, x8 afina sobre lo que merece la pena, param-miner cubre la clase de hallazgo que las otras dos no ven. Elegir una sola es renunciar a una capa de superficie.

> [!important]+
> El parámetro encontrado no es el hallazgo. Lo que sigue es probarlo: inyección ([[00 - Introducción a SQLMap|sqlmap]], `nuclei -dast`), control de acceso (¿`user_id` acepta otro valor?), y lógica (¿`price` o `discount` llegan al cálculo?). <mark style="background: #8000E1A6;">Un `debug=true` que devuelve trazas con consultas SQL completas es un hallazgo por sí mismo, y además el mapa para la inyección siguiente</mark>.

> [!info]+ Fuentes
> - arjun: `arjun/__init__.py`, `arjun/__main__.py` y `arjun/core/anomaly.py` de [s0md3v/Arjun](https://github.com/s0md3v/Arjun) `2.2.7`.
> - x8: versión `4.3.1` en `Cargo.toml`; opciones y características verificadas sobre el `README.md` de [Sh1Yo/x8](https://github.com/Sh1Yo/x8).
> - param-miner: [PortSwigger/param-miner](https://github.com/PortSwigger/param-miner) y la investigación original [Practical Web Cache Poisoning](https://portswigger.net/research/practical-web-cache-poisoning) (James Kettle, PortSwigger).
> - Todo consultado 2026-12-14.
