---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - TLS
  - Tipo/Deteccion
Descripción: "Esta es la nota operativa del módulo: en un pentest real casi nunca explotas los ataques anteriores; auditas la configuración y reportas lo que la habilita"
Fecha de actualización: 2026-12-18
Nota previa: "[[10 - Downgrade Attacks]]"
Nota siguiente: "[[12 - Encrypted ClientHello (ECH)]]"
Area: "[[HTTPs-TLS.base|HTTPs/TLS]]"
---

Esta es la nota operativa del módulo: <mark style="background: #ADCCFFA6;">en un pentest real casi nunca explotas los ataques anteriores; **auditas la configuración** y reportas lo que la habilita</mark>. Una config TLS mala no solo arriesga al servidor, sino a **todos** los clientes que se conectan a él. El objetivo es un veredicto rápido, reproducible y con severidad justificada.

# Arsenal de herramientas

HTB solo enseña `testssl.sh`. Este es el conjunto que se usa de verdad, según el escenario:

| Herramienta | Tipo | Cuándo usarla |
| - | - | - |
| **testssl.sh** | Bash, exhaustiva | Auditoría profunda de **un** host: protocolos, ciphers, cert, vulns con nombre y grado SSL Labs |
| **sslscan** | C, rápida | Enumeración veloz de protocolos/ciphers en consola |
| **sslyze** | Python, scriptable | Automatización/CI, salida **JSON**, escanear **muchos** hosts en paralelo |
| **nmap** `ssl-*` | NSE | Dentro de un escaneo general (`ssl-enum-ciphers`, `ssl-cert`, `ssl-heartbleed`, `ssl-dh-params`) |
| **tlsx** (ProjectDiscovery) | Go, masiva | **Recon a escala** en bug bounty: SAN, versiones, JARM; encadena con `subfinder`/`httpx` |
| **Qualys SSL Labs** | Web | Grado autoritativo A+…F (solo objetivos **públicos**) |

```shell-session
# testssl.sh — auditoría completa con salida para el informe
$ testssl.sh --jsonfile out.json https://target.htb

# sslscan — vistazo rápido de protocolos y ciphers
$ sslscan target.htb

# nmap — dentro del escaneo de red
$ nmap -p443 --script ssl-enum-ciphers,ssl-cert target.htb

# tlsx — recon masivo: saca SAN de miles de hosts (subdominios ocultos)
$ subfinder -d target.com -silent | tlsx -san -resp-only -silent
```

## `testssl.sh`: los flags que importan

Lanzarlo sin argumentos tarda muchísimo y produce una pared de texto. Lo útil es dirigirlo.

```shell-session
# TODAS las vulnerabilidades con nombre, de una pasada
$ testssl.sh -U --jsonfile out.json https://target.htb

# Solo las que te interesan (nótese: una letra por ataque)
$ testssl.sh -H -O -W -A -L -C -B --BB https://target.htb

# Sin disparar lo que un IDS marca, y con User-Agent de Firefox
$ testssl.sh --ids-friendly --sneaky https://target.htb

# STARTTLS sobre un servicio que no es HTTPS
$ testssl.sh -t smtp smtp.target.htb:25

# Muchos hosts, en paralelo, filtrando por severidad para el informe
# OJO al orden: --file (como <URI>) va SIEMPRE el último parámetro
$ testssl.sh --parallel --severity HIGH -oA informe --file hosts.txt
```

| Ataque de este módulo | Flag |
| - | - |
| [[07 - Heartbleed\|Heartbleed]] | `-H, --heartbleed` |
| [[04 - POODLE y BEAST\|POODLE]] / BEAST | `-O, --poodle` / `-A, --beast` |
| [[05 - Bleichenbacher y DROWN\|DROWN]] / ROBOT | `-D, --drown` / <mark style="background: #FF5582A6;">`--BB, --robot`</mark> |
| [[06 - Ataques de compresión (CRIME y BREACH)\|CRIME]] / BREACH | `-C, --compression, --crime` / `-B, --breach` |
| [[09 - Primitivas criptográficas inseguras\|SWEET32]] / LUCKY13 / RC4 | `-W, --sweet32` / `-L, --lucky13` / `-4, --rc4` |
| [[10 - Downgrade Attacks\|TLS_FALLBACK_SCSV]] | `-Z, --tls-fallback` |
| FREAK / LOGJAM | `-F, --freak` / `-J, --logjam` |
| CCS injection / Ticketbleed / Winshock | `-I, --ccs` / `-T, --ticketbleed` / `-WS, --winshock` |
| **Todas a la vez** | <mark style="background: #ADCCFFA6;">`-U, --vulnerable`</mark> |

> [!warning]+ Tres flags de `testssl.sh` que circulan y son falsos
> Verificado contra su manpage, varias guías propagan errores que te harán perder tiempo:
> - <mark style="background: #FF5582A6;">**ROBOT no es `-R`**</mark>. `-R` es `--renegotiation`. ROBOT es `--BB` (dos bes) o `--robot`.
> - **`-T` no es TLS fallback**, es **Ticketbleed**. El fallback es `-Z`.
> - **`--fast` y `--tls13` no existen**. TLS 1.3 se cubre con `-p, --protocols`; para ir rápido, usa comprobaciones puntuales en vez de `-U`.
>
> Y un tercero que cuesta media hora de depuración la primera vez: <mark style="background: #FF5582A6;">*"`<URI>` or `--file <FILE>` always needs to be the last parameter."*</mark> Si pones el objetivo en medio, testssl lo interpreta como argumento de la opción anterior y falla de forma poco clara. Nota también que `--parallel` no tiene entrada propia en la manpage: es el atajo de `--mode parallel`, y `--serial` (el valor por defecto) es su opuesto.
>
> Dos matices más: la manpage está fechada en **diciembre de 2021**, así que contrasta con `testssl.sh --help` de tu versión; y `--ids-friendly` <mark style="background: #FFB8EBA6;">**omite** Heartbleed, CCS, Ticketbleed y ROBOT</mark> — si lo usas, esas cuatro quedan sin probar y hay que decirlo en el informe.
>
> Salida para el informe: `--jsonfile` (`-oj`), `--jsonfile-pretty` (`-oJ`), `--csvfile` (`-oC`), `--htmlfile` (`-oH`), o `-oA <nombre>` para todos los formatos a la vez. `--severity <LOW|MEDIUM|HIGH|CRITICAL>` recorta el ruido. Los **códigos de salida** son explotables en CI: `0` éxito, `1` error, `50-200` puntuación de vulnerabilidad, `242-255` errores concretos.

> [!danger]+ `sslyze`: el flag que casi todas las guías dan por bueno
> La invocación `sslyze --json_out out.json target:443` aparece en innumerables guías —y estaba en la versión anterior de esta nota—, pero <mark style="background: #FF5582A6;">`--json_out` **no está documentado** en el README de sslyze</mark>, igual que `--regular`, `--certinfo`, `--heartbleed`, `--robot` y `--targets_in`. No he podido verificar ninguno contra fuente primaria: su README no publica bloque de ayuda y su documentación oficial redirige a otro dominio.
>
> Lo que **sí** está documentado (versión **6.1.0**):
> ```shell-session
> $ pip install --upgrade sslyze
> $ python -m sslyze www.target.htb "[2607:f8b0:400a:807::2004]:443"
> $ docker run --rm -it nablac0d3/sslyze:6.1.0 www.target.htb
> ```
> Y su **modo CI/CD**, que es la razón de usarlo hoy en vez de testssl: <mark style="background: #ADCCFFA6;">sin opciones, compara contra la configuración *intermediate* de TLSRef y **devuelve código no-cero** si el servidor no cumple</mark>.
> ```shell-session
> $ python -m sslyze --tls_config=modern target.htb
> $ python -m sslyze --custom_tls_config mi_politica.json target.htb
> ```
> <mark style="background: #FFB8EBA6;">Antes de escribir cualquier flag de sslyze en un script, compruébalo con `python -m sslyze --help`</mark>. Licencia AGPL-3.0, y ojo con eso si lo integras en herramienta propia.

> [!info] tlsx y JARM para recon ofensivo
> `tlsx` no es solo para auditar: extraer los `subjectAltName` de todo un rango revela <mark style="background: #FFB86CA6;">subdominios y hostnames internos</mark> que no salen por fuerza bruta de DNS (complementa los [[01 - Infraestructura de Clave Pública (PKI)|CT logs]]). El fingerprint **JARM** identifica el stack TLS del servidor (útil para agrupar infraestructura o detectar C2). Es de las técnicas de recon más rentables en bug bounty.

# Interpretar la salida de testssl.sh

La herramienta agrupa exactamente los ataques de este módulo. Lo que buscas:

```text
SSLv2 / SSLv3         not offered (OK)          ← si "offered" → DROWN / POODLE
TLS 1 / TLS 1.1       offered (deprecated)      ← hallazgo: versiones muertas
NULL / EXPORT / LOW   not offered (OK)          ← si offered → FREAK, cifradores rotos
Triple DES            offered                   ← SWEET32
Forward Secrecy (AEAD) offered (OK)             ← bien: ECDHE + GCM

Heartbleed / ROBOT / CRIME / POODLE   not vulnerable (OK)

Overall Grade  B
Grade cap reasons: TLS 1.1 offered · TLS 1.0 offered · HSTS not offered
```

<mark style="background: #FF5582A6;">El **grado** y sus "cap reasons" son oro para el informe</mark>: traducen la config a severidad. Un grado B por soportar TLS 1.0/1.1 y no tener [[08 - SSL Stripping|HSTS]] son típicamente hallazgos *low*; un grado F (SSLv3, RC4, cert inválido) escala la severidad. La sección de certificado te da `CN`/`SAN`, algoritmo de firma, tamaño de clave y validez — todo lo que revisas en [[01 - Infraestructura de Clave Pública (PKI)|PKI]].

# Gestión de claves (base de todo)

Antes de la config TLS, los principios NIST de manejo de claves que también se auditan:

- <mark style="background: #ADCCFFA6;">Una clave, **un solo propósito**</mark> (cifrado, firma o autenticación) — limita el impacto de un compromiso.
- **Cryptoperiods**: las claves expiran y se rotan; una clave comprometida se reemplaza de inmediato.
- Generación **fuerte**, nunca almacenada en claro, **separada** del dato que protege, **sin** claves hardcodeadas, y **sin** cripto casera (solo algoritmos estándar).

# Hardening: la configuración correcta

**Versiones** — solo TLS 1.2 y 1.3; SSL 2.0/3.0 jamás:

```text
# Apache (ssl.conf)
SSLProtocol -all +TLSv1.2 +TLSv1.3
# Nginx
ssl_protocols TLSv1.2 TLSv1.3;
```

**Cipher suites** — ni `NULL` ni `EXPORT`; preferir PFS (`ECDHE`/`DHE`, todos los de 1.3) y `GCM` sobre `CBC`:

```text
# Nginx — baseline moderno con forward secrecy y AEAD
ssl_ciphers ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384:ECDHE-ECDSA-CHACHA20-POLY1305;
ssl_prefer_server_ciphers on;
add_header Strict-Transport-Security "max-age=31536000; includeSubDomains" always;
```

> [!success] No inventes la config: genérala
> La referencia de la industria es el <mark style="background: #FF5582A6;">**Mozilla SSL Configuration Generator**</mark>: produce configs listas para Apache/Nginx/HAProxy en tres perfiles (**Modern** = solo TLS 1.3; **Intermediate** = 1.2+1.3, el recomendado general; **Old** = compatibilidad con clientes antiguos). En el informe, recomienda el perfil *Intermediate* de Mozilla y añade [[08 - SSL Stripping|HSTS]]. Para el veredicto, apóyate en **Qualys SSL Labs** y en NIST SP 800-52r2.
>
> <mark style="background: #FF5582A6;">**No** añadas "activar OCSP stapling"</mark>, que es lo que repiten casi todas las plantillas: Let's Encrypt apagó sus responders OCSP el **6 de agosto de 2025** y dejó de incluir URLs de OCSP en los certificados en mayo de ese año. El modelo de revocación actual son las CRL agregadas del lado del navegador — fechas exactas y motivos en [[01 - Infraestructura de Clave Pública (PKI)]]. Lo que sí tiene sentido recomendar es **automatizar la renovación con ACME**, ahora que la vida máxima del certificado baja a 100 días en 2027 y a 47 en 2029.

> [!warning] Automatización y bug bounty
> Para muchos objetivos, integra `sslyze --json` o `testssl.sh --jsonfile` en el pipeline, o usa plantillas `nuclei` de la categoría `ssl` (`tls-version`, `weak-cipher-suites`, `expired-ssl`, `deprecated-tls`) para triage masivo antes de la revisión manual:
> ```shell-session
> $ nuclei -tags ssl,tls -u https://target.htb
> ```

Con esto cierra el material original de HTB: has visto los ataques ([[03 - Padding Oracle Attacks|padding oracle]], [[06 - Ataques de compresión (CRIME y BREACH)|compresión]], [[07 - Heartbleed|Heartbleed]], [[10 - Downgrade Attacks|downgrade]]) y ahora sabes **detectarlos, puntuarlos y corregirlos** con herramientas actuales.

> [!important]+ El punto ciego de todo este arsenal: QUIC
> Todas las herramientas de la tabla hablan **TLS sobre TCP**. <mark style="background: #FF5582A6;">Ninguna audita TLS cuando viaja dentro de QUIC</mark>, y ahí TLS 1.3 no es una capa sobre el transporte sino parte de él: el handshake va en frames `CRYPTO` de QUIC, cifra los propios paquetes y expone superficie nueva ([[04 - 0-RTT, replay y migración de conexión|0-RTT y replay]]).
>
> Qué significa en la práctica: un objetivo puede salir **A+** en testssl.sh y SSL Labs, y tener un `UDP 443` sirviendo HTTP/3 que nadie ha mirado. `nmap` **no tiene ni un script NSE de QUIC**, y Qualys solo evalúa TCP. <mark style="background: #FFB86CA6;">Un veredicto "la configuración TLS es correcta" basado solo en estas herramientas es incompleto si el objetivo anuncia `Alt-Svc: h3`</mark>.
>
> El flujo que sí cubre esa parte está en [[07 - Detección, herramientas y hardening de HTTP-3]], y los fundamentos de cómo TLS 1.3 se integra en QUIC, en [[HTTP3 (QUIC)]].

> [!important]+ Dos temas que HTB no podía cubrir
> El material de HTB es anterior a los dos cambios estructurales que TLS ha vivido en 2026, y ambos tienen nota propia:
>
> - [[12 - Encrypted ClientHello (ECH)]] — el SNI deja de ir en claro (RFC 9849, marzo de 2026). Rompe el recon por SNI y, del lado defensivo, cualquier control que filtre por nombre de servidor.
> - [[13 - TLS post-cuántico]] — `X25519MLKEM768` ya es el intercambio de claves de la mayoría del tráfico de navegador, mientras la autenticación sigue siendo clásica. Esa asimetría es lo que hay que saber reportar.

## Referencias

- [testssl.sh](https://testssl.sh/) · [sslyze](https://github.com/nabla-c0d3/sslyze) · [sslscan](https://github.com/rbsec/sslscan) · [tlsx](https://github.com/projectdiscovery/tlsx)
- [Mozilla SSL Config Generator](https://ssl-config.mozilla.org/) · [Qualys SSL Labs](https://www.ssllabs.com/ssltest/)
- [NIST SP 800-52r2 — Guidelines for TLS](https://csrc.nist.gov/pubs/sp/800/52/r2/final)
