---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - HTTP/H3
Descripción: "Una conexión HTTP/3 sin autenticar puede agotar la memoria de 7 de cada 10 pilas QUIC abusando de la compresión QPACK, con ratios medidos de hasta 4064:1"
Fecha de actualización: 2026-12-18
Nota previa: "[[02 - Downgrade de HTTP-3 y smuggling en la conversión]]"
Nota siguiente: "[[04 - 0-RTT, replay y migración de conexión]]"
Area: "[[HTTP3-QUIC.base|HTTP3/QUIC]]"
---

La clase de bug más específica de HTTP/3, y la más devastadora en relación coste/impacto. QPACK comprime cabeceras: el atacante envía **pocos bytes** y el servidor los **expande** en memoria. Si la implementación cuenta mal lo que va a expandir, <mark style="background: #FFB86CA6;">una sola conexión sin autenticar agota la memoria o clava la CPU del servidor</mark>. Se llaman **header accordions** y, según la investigación que las publicó, afectaban a **7 de 10** implementaciones probadas.

> [!info]+ Procedencia de los datos de esta nota
> Investigación original: **Sébastien Féry (FoxIO)**, *Header Accordions: QPACK Amplification Attacks Against HTTP/3 Servers*, [foxio.io/blog](https://foxio.io/blog/header-accordions-qpack-amplification-attacks-against-http-3-servers), **20-oct-2026**. Las cifras, versiones y CVEs de esta nota provienen del análisis detallado de [lilting.ch](https://lilting.ch/en/articles/http3-qpack-header-amplification) (Ikesan, 22-oct-2026, act. 26-oct-2026), que es la fuente que se consultó. <mark style="background: #FFB8EBA6;">Verifica siempre la versión concreta del objetivo contra el advisory del vendor</mark> antes de reportar: el espacio de versiones cambió varias veces durante 2026.

# El mecanismo base: la aritmética de la expansión

El fundamento está en [[HTTP3 (QUIC)|QPACK]] y en una regla concreta del RFC. El tamaño de una sección de campos **no** son los bytes que viajan por el cable: el [RFC 9114 §4.2.2](https://www.rfc-editor.org/rfc/rfc9114#section-4.2.2) lo define como la suma, para cada campo, de

```text
len(nombre) + len(valor) + 32 bytes de overhead
```

<mark style="background: #ADCCFFA6;">Ese `+32` por campo es el corazón del ataque</mark>. Representa el coste real de almacenar un campo en memoria (punteros, cabeceras de estructura, alineación). Una implementación que mida solo los bytes comprimidos, o que sume solo `nombre+valor`, está **subestimando por 32 bytes cada campo** — y el atacante puede enviar cientos de miles de campos.

Sobre esa base hay cuatro variantes, de menor a mayor amplificación.

## Variante 1 — Accordion por número de campos

Se mete en **un solo** `HEADERS` frame tantos nombres de cabecera cortos y distintos como quepan: `a`, `b`, … `z`, luego `aa`, `ab`, … y después nombres de 3 y 4 caracteres. (Se salta `te`, porque es un nombre que HTTP/3 prohíbe.)

```text
Frame HEADERS de 1.000.000 bytes  →  ~160.000 campos distintos
   medido contra quic-go: 160.075 campos, ~15 MiB de heap RETENIDOS tras el GC
```

Lo relevante es el *retenidos tras el GC*: no es un pico transitorio, es memoria que el proceso <mark style="background: #FFB86CA6;">sigue sin devolver</mark>. Repítelo en N conexiones y el proceso muere.

## Variante 2 — Amplificación por tabla dinámica

La de verdad. La tabla dinámica de QPACK existe justamente para que una cabecera repetida cueste **1 byte** (una referencia por índice). El abuso es directo:

1. Insertar **una** entrada de ~4 KiB en la tabla dinámica, por el *encoder stream*.
2. Enviar **miles de referencias de 1 byte** a esa misma entrada.

Si la implementación **asigna y copia** la entrada completa por cada referencia, cada byte del atacante se convierte en ~4 KiB de memoria del servidor. <mark style="background: #FF5582A6;">El ratio medido contra `lsquic` y Bun fue de **4064:1**</mark>.

## Variante 3 — `HEADERS` encadenados (el caso `lsquic`)

Una vuelta de tuerca contra una comprobación que *sí* existía. `lsquic` validaba un límite de 64 KiB, pero <mark style="background: #FFB8EBA6;">reiniciaba el contador **por bloque** en vez de **por stream**</mark>. Encadenando muchos frames `HEADERS` con 15 referencias de 1 byte cada uno, cada bloque quedaba cómodamente bajo el límite y el total era ilimitado. Es el patrón clásico: *la comprobación existe pero su ámbito es el equivocado*.

## Variante 4 — Desbordamiento de entero (el caso Bun)

En Bun, la capacidad en `us_quic_hsi_prepare` era un `unsigned int`. Pasados **2 GiB**, el valor **envuelve a 0** y el bucle de duplicación de capacidad no termina nunca. Un bug de memoria clásico, alcanzado por el camino de QPACK.

# Las cifras que importan para calibrar el impacto

| Implementación | Ratio de amplificación medido |
| - | - |
| `quic-go` | ~15× de heap retenido |
| Cloudflare `quiche` (Rust) | ~20× |
| `lsquic` | **~600–1800×** |
| **Bun** | **~4000×** (4064:1 medido) |
| `aioquic` / `mitmproxy` | ~20–30× |
| `hyperium/h3` (Rust) | *panic* del hilo |

Y los PoC concretos, que es lo que convierte un número en un hallazgo defendible:

- **`lsquic`**: **50 conexiones** y **menos de 10 MiB** de tráfico llevaron un contenedor a su tope de 5 GiB de cgroup <mark style="background: #FF5582A6;">en menos de un segundo</mark>; `memory.events` registró más de 900 impactos contra el límite.
- **Bun (memoria)**: **1 conexión**, 100 streams × 60.000 referencias por stream = **5,8 MiB en el cable** → el OOM killer mató un contenedor de 2 GiB.
- **Bun (CPU)**: **un solo stream** de ~516 KiB (528.500 referencias indexadas) dejó el servidor al **100 % de CPU**.
- **`quiche`**: bajo un límite de 1 MiB, la especificación permitiría ~32.000 cabeceras de 1 byte; `quiche` aceptaba ~1.000.000. Además, **la cabecera sola** de un frame `SETTINGS` o `GOAWAY` de 16 MiB provocaba una reserva de 16 MiB.
- **`hyperium/h3`**: `HeaderMap::append` entra en *panic* a las **32.768** entradas con `size overflows MAX_SIZE`.

# Estado por implementación

| Implementación | Estado | Corregido en |
| - | - | - |
| `quic-go` | Vulnerable | **0.57.0** (21-nov-2025) · `CVE-2025-64702`, CVSS 5.3 |
| Cloudflare `quiche` (Rust) | Vulnerable desde 0.1.0 | **0.29.3** (14-jul-2026) · `CVE-2026-12523`, CVSS 7.5 |
| `lsquic` | Vulnerable | **4.9.0** (15-jul-2026), añade `es_max_header_sets`. OpenLiteSpeed **1.9.2+** |
| **Bun** | Vulnerable 1.3.14 → <1.4.4 | **1.4.4** (22-oct-2026) · `GHSA-cf8x-9m69-3gg3` (High), sin CVE |
| `aioquic` / `mitmproxy` | Vulnerable | Sin versión de fix publicada |
| `hyperium/h3` | Vulnerable | Sin fix a 26-oct-2026 (PRs #377/#378 abiertos) |
| **Wireshark** | Vulnerable (crash) | **4.6.2** y **4.4.12** (3-dic-2025) · `CVE-2025-13945` |
| Google `quiche` | **No afectada** | Aplica un tope de 60K **durante** el decodificado |
| IIS (`http.sys`) | **No afectada** | Comprueba incrementalmente; tabla QPACK de 4K |
| `ngtcp2` / `nghttp3` | **No afectada** | Trata el límite como señalización; la app lo aplica |

> [!danger]+ Wireshark en esa tabla no es una errata
> `Wireshark` aparece porque **el disector también decodifica QPACK**. <mark style="background: #FFB86CA6;">Abrir un `.pcap` malicioso lo tumba</mark>. Y Bun es vulnerable **también como cliente**: un `fetch` por HTTP/3 contra un servidor malicioso ataca al cliente. Corolario operativo serio: <mark style="background: #FF5582A6;">tus propias herramientas son superficie de ataque</mark>. Si analizas capturas de un objetivo hostil con un Wireshark 4.6.0–4.6.1 o 4.4.0–4.4.11, el objetivo te puede atacar a ti. Actualiza antes de un engagement.

# Las seis causas raíz (la parte que se generaliza)

FoxIO catalogó por qué falla cada pila. Esta lista es la verdadera lección transferible, porque describe **antipatrones de validación** que reaparecen fuera de QPACK:

1. **No comprobar el tamaño** en absoluto.
2. Comprobar **solo el tamaño comprimido** del frame — ignora que el ataque es la expansión.
3. Omitir el **overhead de 32 bytes por campo** del RFC 9114 §4.2.2.
4. Comprobar **solo después** de decodificar — el daño ya está hecho.
5. Tener como **valor por defecto** "sin límite".
6. <mark style="background: #FF5582A6;">**Anunciar** un límite (`SETTINGS_MAX_FIELD_SECTION_SIZE`) y **no aplicarlo** nunca</mark>.

La sexta es la más instructiva para un pentester: <mark style="background: #8000E1A6;">que el servidor **anuncie** un límite no significa que lo respete</mark>. Los `SETTINGS` son una declaración de intenciones, no una garantía — y el único modo de saberlo es probarlo.

# Detección sin disparar el ataque

Esto es DoS: fuera de un laboratorio propio **no se lanza**. El entregable profesional es demostrar que la pila es la vulnerable, no tumbarla:

1. **Fingerprintea la build.** `JA4Scan-QUIC` (FoxIO) identifica software y versión desde la respuesta QUIC, y la publicación lista fingerprints que distinguen builds afectadas de parcheadas. Es la vía limpia: identificas la versión sin enviar un solo byte de ataque.
2. **Lee los `SETTINGS`.** Captura el handshake y mira `SETTINGS_QPACK_MAX_TABLE_CAPACITY` y `SETTINGS_MAX_FIELD_SECTION_SIZE`. Una capacidad distinta de 0 significa tabla dinámica activa → la variante 2 es aplicable.
3. **Sonda de dosis mínima** (solo con autorización de DoS): unas pocas decenas de referencias, no 60.000, midiendo si el tiempo de respuesta o el `RSS` del proceso crecen de forma desproporcionada. Es la diferencia entre una prueba y un incidente.
4. **PoC de referencia**: el directorio `headeraccordions` del repo [FoxIO-LLC/blog_poc](https://github.com/FoxIO-LLC/blog_poc). <mark style="background: #FF5582A6;">Úsalo solo contra infraestructura propia</mark>.

> [!warning]+ Vecino de 2026: XRING en XQUIC
> La misma familia golpeó a **XQUIC** (la librería QUIC de Alibaba) en julio de 2026: según el reporte, **~260 bytes de tráfico QPACK perfectamente legal** bastaban para tumbar el servidor, y a 10-jul-2026 no había ni parche ni CVE. La mitigación propuesta era poner la capacidad de la tabla dinámica QPACK a **0** o desactivar HTTP/3. Fuente secundaria: [The Hacker News](https://thehackernews.com/2026/07/unpatched-xring-flaw-in-xquic-lets.html) — <mark style="background: #FFB8EBA6;">no he podido verificar este caso contra el advisory del vendor</mark>, trátalo como pista, no como dato firme.

# Defensa

La corrección correcta, según la propia investigación, es una sola cosa bien hecha: <mark style="background: #FF5582A6;">llevar un **total acumulado durante** el decodificado, incluyendo los 32 bytes por campo, y **abortar en cuanto se supere** el límite</mark>. No después, no solo del tamaño comprimido, no solo por bloque.

Medidas concretas:

- **Actualizar**: `quic-go` ≥ 0.57.0 · `quiche` ≥ 0.29.3 · `lsquic` ≥ 4.9.0 (OpenLiteSpeed ≥ 1.9.2) · Bun ≥ 1.4.4 · Wireshark ≥ 4.6.2 / 4.4.12.
- `mitmproxy`: `--set http3=false` como mitigación inmediata.
- `hyperium/h3`: fijar un `max_field_section_size` razonable a mano.
- **Bun compilado**: tras actualizar hay que **recompilar** los ejecutables de `bun build --compile`, porque **empotran el runtime** y conservan la versión vulnerable. Es el fallo de parcheo que más se escapa.
- Y la medida estructural: límites de concurrencia y de recursos **por conexión**, no solo por petición.

## Fuentes

- **Primaria**: Sébastien Féry (FoxIO) — [Header Accordions: QPACK Amplification Attacks Against HTTP/3 Servers](https://foxio.io/blog/header-accordions-qpack-amplification-attacks-against-http-3-servers), 20-oct-2026 · PoC en [FoxIO-LLC/blog_poc](https://github.com/FoxIO-LLC/blog_poc)
- **Análisis consultado** (de donde salen las cifras y la tabla de versiones): [QPACK Header Accordions Exhaust Memory in 7 of 10 Tested HTTP/3 Implementations](https://lilting.ch/en/articles/http3-qpack-header-amplification) — Ikesan, 22-oct-2026
- [RFC 9114 §4.2.2 — Field Section Size](https://www.rfc-editor.org/rfc/rfc9114#section-4.2.2) y [RFC 9204 — QPACK](https://www.rfc-editor.org/rfc/rfc9204) — la regla de los 32 bytes y la tabla dinámica
- [CVE-2025-64702](https://nvd.nist.gov/vuln/detail/CVE-2025-64702) (quic-go) · [CVE-2026-12523](https://nvd.nist.gov/vuln/detail/CVE-2026-12523) (quiche) · [CVE-2025-13945](https://nvd.nist.gov/vuln/detail/CVE-2025-13945) (Wireshark)
