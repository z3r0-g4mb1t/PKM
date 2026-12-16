---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Herramientas
  - Tipo/Introduccion
Descripción: "Qué es nuclei por dentro: motor declarativo de plantillas YAML, once protocolos, matchers y extractores, y por qué no es un escáner de vulnerabilidades clásico"
Fecha de actualización: 2026-12-14
Nota previa:
Nota siguiente: "[[01 - Escribir plantillas de nuclei]]"
Area: "[[Nuclei.base|Nuclei]]"
---

<mark style="background: #ADCCFFA6;">[`nuclei`](https://github.com/projectdiscovery/nuclei) es un **motor de ejecución de plantillas declarativas**, no un escáner de vulnerabilidades</mark>. La distinción no es semántica: un escáner clásico ([[00 - Introducción a Nessus|Nessus]], OpenVAS) lleva la lógica de detección compilada dentro y tú eliges qué políticas aplicar; nuclei no sabe nada de vulnerabilidades — sabe enviar peticiones y comparar respuestas según un YAML que le das.

Consecuencia práctica: <mark style="background: #FFB86CA6;">la calidad de nuclei es la calidad de las plantillas que ejecuta</mark>. Con el repositorio público detecta lo que detecta todo el mundo; con plantillas propias detecta lo que nadie más está buscando, y eso es exactamente lo que diferencia una operación de bug bounty seria.

Versión actual: **v3.11.1**, escrito en Go, de ProjectDiscovery — la misma suite que [[00 - La suite ProjectDiscovery y el pipeline de recon|subfinder, httpx y naabu]].

# El modelo de ejecución

```mermaid
flowchart LR
    A["Objetivos<br/>-u / -l / stdin"] --> B["Motor<br/>concurrencia + rate limit"]
    C["Plantillas YAML<br/>-t / -tags / -severity"] --> B
    B --> D["Protocolo<br/>http · dns · ssl · network · code…"]
    D --> E["Operadores<br/>matchers + extractors"]
    E --> F["Salida<br/>jsonl · sarif · markdown · csv"]
```

Dos piezas que conviene separar mentalmente:

1. **El protocolo** define *qué se envía*. Hay once: `http`, `dns`, `network`, `file`, `ssl`, `websocket`, `whois`, `headless` (navegador real), `code` (ejecuta código local), `javascript` (scripts del runtime JS propio) y <mark style="background: #FF5582A6;">`llm`</mark> — este último, incorporación de 2026 para auditar endpoints de modelos de lenguaje.
2. **Los operadores** definen *qué cuenta como hallazgo*. Esa es la parte que de verdad hay que dominar.

# Matchers: qué se considera un acierto

Ocho tipos, declarados en `pkg/operators/matchers/matchers_types.go`:

| Tipo | Compara contra | Uso típico |
| - | - | - |
| `word` | Cadenas literales | Banners, mensajes de error, cabeceras |
| `regex` | Expresión regular | Versiones, patrones de token, formatos |
| `status` | Código HTTP | `200` en una ruta que debería ser `404` |
| `size` | Tamaño de la respuesta | Diferenciales booleanos |
| `binary` | Bytes en hexadecimal | Cabeceras de fichero, protocolos binarios |
| `dsl` | **Expresión del DSL de nuclei** | <mark style="background: #FFB8EBA6;">Lógica compuesta: comparar tiempos, longitudes, hashes, concatenar condiciones</mark> |
| `xpath` | Selector XPath sobre HTML/XML | Estructura del DOM |
| `llm` | Juicio de un modelo de lenguaje | Detección semántica donde el patrón no basta |

Los matchers se combinan con `matchers-condition: and|or`, y cada uno admite `negative: true` y `part` (qué parte de la respuesta se inspecciona: `body`, `header`, `all`, `interactsh_protocol`…).

<mark style="background: #8000E1A6;">El `dsl` es lo que eleva nuclei de "grep sobre respuestas" a motor de detección real</mark>: permite expresar `duration>=6`, `len(body)>1000 && status_code==200`, `contains(tolower(body), "sql syntax")` o comparar el hash de dos respuestas. Casi toda plantilla seria de inyección acaba usándolo.

# Extractores: qué dato se saca

Seis tipos (`pkg/operators/extractors/extractor_types.go`): `regex`, `kval` (clave-valor de cabeceras y cookies), `json`, `xpath`, `dsl` y `llm`.

Un extractor marcado `internal: true` no se imprime: su valor pasa a la petición siguiente de la misma plantilla. <mark style="background: #FFB86CA6;">Eso es lo que permite encadenar peticiones</mark> — sacar un token de la primera respuesta y usarlo en la segunda— y convierte una plantilla en un flujo de ataque de varios pasos, no en una sonda suelta.

# Selección de plantillas

```shell-session
$ nuclei -u https://target -tags sqli,injection -severity critical,high
$ nuclei -l hosts.txt -t http/technologies/ -c 50
$ nuclei -u https://target -itags dast -etags intrusive
$ nuclei -u https://target -tc 'contains(tags,"sqli") && severity=="critical"'
```

| Flag | Filtra por |
| - | - |
| `-t` / `-et` | Ruta o fichero de plantilla, incluir / excluir |
| `-tags` / `-itags` / `-etags` | Etiquetas (incluir, forzar inclusión, excluir) |
| `-severity` / `-es` | `info`, `low`, `medium`, `high`, `critical` |
| `-id` / `-eid` | Identificador exacto de plantilla |
| `-a` | Autor |
| `-tc` | <mark style="background: #ADCCFFA6;">Expresión DSL sobre los metadatos</mark> de la plantilla |
| `-as` | *Automatic scan*: selecciona plantillas según la tecnología detectada |
| `-nt` | Solo las plantillas nuevas desde la última actualización |

`-tc` es la que casi nadie usa y la que permite consultas precisas sobre el catálogo sin memorizar rutas.

> [!important]+
> **Las plantillas se actualizan solas y eso tiene dos caras.** nuclei descarga el repositorio `nuclei-templates` y lo mantiene al día. A favor: cobertura de CVEs recientes sin esfuerzo. En contra: <mark style="background: #FF5582A6;">los resultados de hoy no son reproducibles mañana</mark>, porque el catálogo cambió. En un assessment serio hay que **fijar la versión del catálogo** (anotar `nuclei -version`, que imprime también la versión de plantillas, o versionar un directorio propio con `-t`) o el informe no se puede reproducir.

# Firma de plantillas

nuclei verifica la firma digital de las plantillas e imprime una advertencia al ejecutar una sin firmar. `-dut` (`-disable-unsigned-templates`) las rechaza directamente.

> [!danger]+
> La razón es seria: el protocolo `code` **ejecuta comandos en tu máquina** y el protocolo `javascript` ejecuta scripts. <mark style="background: #FF5582A6;">Una plantilla de nuclei descargada de un gist aleatorio es código arbitrario que estás a punto de correr</mark>. Lee cualquier plantilla de terceros antes de usarla, exactamente igual que harías con un script, y trata la advertencia de "unsigned template" como lo que es: un aviso de ejecución de código no verificado.

# Qué es y qué no es nuclei

| Sí | No |
| - | - |
| Detección masiva reproducible sobre miles de hosts | Explotación (no vuelca bases de datos ni da shells) |
| Fingerprinting de tecnología y versión | Análisis lógico de la aplicación |
| Comprobación de una CVE concreta a escala | Sustituto del testing manual |
| **Plantillas propias para hallazgos propios** | Descubrir vulnerabilidades desconocidas |

<mark style="background: #8000E1A6;">En un flujo de SQLi, nuclei ocupa la fase de descubrimiento, no la de explotación</mark>: marca dónde mirar y después entra [[00 - Introducción a SQLMap|sqlmap]] o el trabajo manual. Usarlo al revés —esperar que nuclei confirme y explote una inyección— es malinterpretar la herramienta.

Siguiente: la anatomía de una plantilla y cómo escribir las propias ([[01 - Escribir plantillas de nuclei]]).

> [!info]+ Fuentes
> - Versión `v3.11.1` en `pkg/catalog/config/constants.go`; protocolos en `pkg/protocols/`; tipos de matcher y extractor en `pkg/operators/matchers/matchers_types.go` y `pkg/operators/extractors/extractor_types.go`; flags de selección en `cmd/nuclei/main.go`. Repositorio [projectdiscovery/nuclei](https://github.com/projectdiscovery/nuclei), consultado 2026-12-14.
