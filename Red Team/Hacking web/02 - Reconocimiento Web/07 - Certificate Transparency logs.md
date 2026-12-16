---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Recon
Descripción: "Los CT logs dan la lista real de nombres para los que el objetivo pidió certificado, incluidos los que aún no resuelven"
Fecha de actualización: 2026-12-15
Nota previa: "[[06 - Fuerza bruta de subdominios]]"
Nota siguiente: "[[08 - Virtual Hosts]]"
Area: "[[Reconocimiento Web.base|Reconocimiento Web]]"
---
Cada vez que un sitio sirve [[HTTPS]], presenta un certificado SSL/TLS que verifica su identidad. <mark style="background: #ADCCFFA6;">Para evitar que una CA (Certificate Authority) emita certificados fraudulentos sin que nadie se entere, existe Certificate Transparency</mark>: los `CT logs` son registros públicos, *append-only*, que <mark style="background: #FFB8EBA6;">anotan la emisión de cada certificado</mark> `SSL/TLS`. Cuando una CA emite un certificado, debe enviarlo a varios CT logs independientes, abiertos a inspección por cualquiera.

> [!info]+ Cómo se garantiza el *append-only*
> Cada `CT log` es un **árbol de Merkle** cuyas hojas se hashean con prefijo `0x00` y los nodos internos con prefijo `0x01` (separación de dominio, para que no se pueda hacer pasar un nodo por una hoja). El árbol *"may thus not be balanced; however, its shape is uniquely determined by the number of leaves"*: añadir un certificado produce una prueba que no permite borrar ni alterar entradas anteriores sin romper el hash raíz. Al emitir, la CA recibe un `SCT` (*Signed Certificate Timestamp*) que prueba la inclusión, y la especificación es tajante: *"TLS clients MUST reject certificates that do not have a valid SCT for the end-entity certificate"*.

> [!warning]+ La RFC que casi todo el mundo cita está obsoleta
> Las guías citan la **RFC 6962** para CT. Esa RFC lleva el aviso *"This RFC is now obsolete, see RFC 9162"*. <mark style="background: #FF5582A6;">La vigente es la [RFC 9162 — *Certificate Transparency Version 2.0*](https://www.rfc-editor.org/rfc/rfc9162) (diciembre de 2021)</mark>, que declara explícitamente *"This document obsoletes RFC 6962"*.
>
> Y un matiz que conviene tener claro antes de escribirlo en un informe: **ninguna de las dos es Standards Track**. La 9162 dice de sí misma *"This document is not an Internet Standards Track specification; it is published for examination, experimental implementation, and evaluation"*. CT se sostiene en la práctica por las políticas de los navegadores y del CA/Browser Forum, no por un estándar de IETF — lo que explica que su cobertura dependa de qué raíces confía cada navegador.
>
> Cambios de la 2.0 que afectan a quien parsea logs: identificadores de log como **OID** en vez de hash de clave pública, una estructura única `TransItem` que sustituye a `MerkleTreeLeaf`, agilidad de algoritmos de hash y firma vía registros IANA, la API `submit-entry` en lugar de `add-chain`/`add-pre-chain`, y la extensión TLS `transparency_info` en sustitución de `signed_certificate_timestamp`.

# Para qué existen

El propósito de diseño es defensivo, pero entenderlo explica por qué son una mina para el recon:

- **Detección temprana de certificados *rogue***: monitorizando los logs, un equipo de seguridad detecta certificados sospechosos o mal emitidos para su dominio y los revoca antes de que se usen para suplantación o `MITM`.
- **Responsabilidad de las CA**: si una CA emite un certificado que viola las normas, queda públicamente visible en los logs.
- **Refuerzo del Web PKI**: añaden supervisión pública al sistema de confianza que sostiene la comunicación segura.

# Por qué son oro para el recon

A diferencia de la fuerza bruta o las `wordlists`, que **adivinan**, <mark style="background: #FFB86CA6;">los CT logs son un registro definitivo de los certificados emitidos para un dominio y sus subdominios</mark>. No dependes de tu diccionario ni de tu algoritmo: obtienes la lista real de nombres para los que el objetivo pidió certificado.

Dos ventajas adicionales:

- **Visión histórica**: aparecen subdominios de certificados antiguos o caducados. <mark style="background: #FF5582A6;">Esos hosts suelen alojar software o configuraciones desactualizadas — candidatos perfectos a explotación</mark>.
- **Fugas previas al despliegue**: muchas organizaciones emiten el certificado de `staging.` o `internal-app.` **antes** de exponer el servicio. El nombre aparece en CT aunque el host aún no sea público — un soplo de infraestructura futura.

Los subdominios viven en el campo `SAN` (`Subject Alternative Name`) del certificado, que lista todos los nombres que ampara. Un único certificado puede declarar decenas de subdominios de golpe.

# Dónde buscar

| **Herramienta**                         | **Características**                                                                                       | **Pros**                            | **Contras**                           |
| ----------------------------------- | ----------------------------------------------------------------------------------------------------- | ------------------------------- | --------------------------------- |
| [crt.sh](https://crt.sh/)           | Interfaz web sencilla, búsqueda por dominio, muestra detalles y `SAN`                                 | Gratis, sin registro, API JSON  | Filtrado y análisis limitados     |
| [Censys](https://search.censys.io/) | Motor de búsqueda de dispositivos e infra, filtrado avanzado por dominio/IP/atributos del certificado | Datos extensos, API, *pivoting* | Requiere registro (capa gratuita) |

# `crt.sh` desde la terminal

`crt.sh` expone los resultados en JSON con dos parámetros: `q` (la consulta) y `output=json`. <mark style="background: #FF5582A6;">La forma de consulta que importa no es el dominio a secas, sino el comodín</mark>:

```shell-session
# q=%25.example.com  →  %25 es el '%' codificado: comodín SQL para "cualquier subdominio"
$ curl -s "https://crt.sh/?q=%25.inlanefreight.com&output=json" \
  | jq -r '.[].name_value' | tr '\n' '\n' | sed 's/^\*\.//' | sort -u
```

La diferencia entre `q=inlanefreight.com` y `q=%25.inlanefreight.com` no es cosmética: el primero busca el nombre exacto y el segundo todos los nombres que terminan en ese sufijo. <mark style="background: #FFB8EBA6;">Si solo has usado la primera forma, llevas tiempo perdiendo subdominios</mark>.

Cada objeto del array trae estos campos, y hay dos que casi nadie aprovecha:

| Campo | Para qué sirve en recon |
| - | - |
| `name_value` | Los nombres del certificado, **separados por saltos de línea** dentro del mismo campo (de ahí el `tr`/`jq -r`) |
| `common_name` | El CN, útil cuando el SAN es un comodín |
| `issuer_name` | Qué CA lo emitió: un cambio de CA suele marcar un cambio de infraestructura |
| `not_before` / `not_after` | <mark style="background: #FFB86CA6;">La ventana temporal: un `not_before` reciente para un host que aún no resuelve es infraestructura **por desplegar**</mark> |
| `id` | Identificador en crt.sh, para traerte el certificado completo |
| `serial_number` | Pivotar por número de serie |
| `issuer_ca_id` | Filtrar por CA concreta |

```shell-session
# Lo que de verdad se busca: certificados emitidos en los últimos 30 días
$ curl -s "https://crt.sh/?q=%25.inlanefreight.com&output=json" \
  | jq -r --arg d "$(date -u -d '30 days ago' +%Y-%m-%d)" \
      '.[] | select(.not_before > $d) | "\(.not_before)  \(.name_value)"' | sort -u
```

Ese filtro por `not_before` es el que convierte CT de "lista de nombres" en **alerta de despliegue**: un certificado emitido esta semana para un nombre que todavía no responde es un servicio que está a punto de salir, normalmente sin endurecer.

> [!warning]+ Wildcards y nombres muertos
> Verás muchas entradas *wildcard* (`*.dev.facebook.com`): el certificado ampara cualquier host bajo ese sufijo, pero **no** te dice qué hosts existen realmente. Además, parte de los nombres de CT corresponden a certificados viejos cuyos hosts ya no resuelven. <mark style="background: #FF5582A6;">CT te da candidatos, no hosts vivos</mark>: <mark style="background: #ADCCFFA6;">pasa siempre la lista por un resolvedor</mark> (`dnsx`, `puredns`) <mark style="background: #ADCCFFA6;">y un sondeo HTTP</mark> (`httpx`) para quedarte con lo que responde.

> [!info]+ Herramientas que consumen CT
> No necesitas parsear `crt.sh` a mano: `subfinder` y `amass` ya integran los CT logs entre sus fuentes pasivas. `certspotter` monitoriza emisiones nuevas en tiempo real (útil para recon continuo), y `cero` extrae los `SAN` directamente del handshake TLS de hosts vivos. En `Censys` o `Shodan` puedes **pivotar por certificado**: <mark style="background: #ADCCFFA6;">dado el hash o el `SAN` de un certificado, encuentras todos los hosts que lo presentan</mark> — una <mark style="background: #FFB8EBA6;">vía para correlacionar infraestructura aparentemente inconexa</mark>.

CT y DNS cubren los hosts que el objetivo publica. Pero algunos servidores esconden sitios que solo responden a la cabecera `Host` correcta y nunca aparecen en ningún registro: los [[08 - Virtual Hosts]].
