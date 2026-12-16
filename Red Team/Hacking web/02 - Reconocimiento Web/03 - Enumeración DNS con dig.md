---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Recon
Descripción: "Interrogar al DNS con dig: los flags que no son una consulta más (+trace, +nssearch, +dnssec) y qué aporta cada tipo de registro"
Fecha de actualización: 2026-12-15
Nota previa: "[[02 - DNS - fundamentos]]"
Nota siguiente: "[[04 - Transferencias de zona DNS]]"
Area: "[[Reconocimiento Web.base|Reconocimiento Web]]"
---
Con la teoría del [[02 - DNS - fundamentos|DNS]] clara, toca interrogarlo. La <mark style="background: #ADCCFFA6;">enumeración DNS consiste en consultar los servidores de nombres para extraer todos los registros publicados de un objetivo</mark>. <mark style="background: #FFB8EBA6;">Sigue siendo recon pasivo mientras preguntes a resolvers públicos</mark> y no a los servidores autoritativos del propio objetivo de forma agresiva.

# Herramientas de enumeración DNS

| **Herramienta** | **Características**                                             | **Uso típico**                                         |
| --------------- | --------------------------------------------------------------- | ------------------------------------------------------ |
| `dig`           | Consultas de cualquier tipo (A, MX, NS, TXT…), salida detallada | Consultas manuales, *zone transfers*, análisis a fondo |
| `nslookup`      | Más simple, sobre todo A/AAAA/MX                                | Comprobaciones rápidas de resolución                   |
| `host`          | Salida concisa                                                  | Chequeo rápido de A/AAAA/MX                            |
| `dnsenum`       | Enumeración automatizada, diccionario, *brute-force*, AXFR      | Descubrir subdominios eficientemente                   |
| `fierce`        | Recon con búsqueda recursiva y detección de *wildcard*          | Enumeración amigable de subdominios                    |
| `dnsrecon`      | Combina varias técnicas, varios formatos de salida              | Enumeración exhaustiva y exportable                    |
| `theHarvester`  | OSINT multi-fuente (incluye correos vía DNS)                    | Correos, empleados y datos asociados al dominio        |

# `dig`: el bisturí del DNS

`dig` (*Domain Information Groper*) es la utilidad de referencia: <mark style="background: #ADCCFFA6;">consulta cualquier tipo de registro contra cualquier servidor y devuelve una salida completa y personalizable</mark>.

| **Comando**                         | **Qué hace**                                            |
| ------------------------------- | --------------------------------------------------- |
| `dig domain.com`                | Consulta `A` por defecto                            |
| `dig domain.com MX`             | Servidores de correo                                |
| `dig domain.com NS`             | Servidores de nombres autoritativos                 |
| `dig domain.com TXT`            | Registros `TXT` (SPF, verificaciones…)              |
| `dig domain.com SOA`            | Registro `SOA` de la zona                           |
| `dig @1.1.1.1 domain.com`       | Consulta a un resolver concreto (`1.1.1.1`)         |
| `dig +trace domain.com`         | Muestra la ruta completa de resolución (delegación) |
| `dig -x 192.168.1.1`            | *Reverse lookup* (PTR): IP → nombre                 |
| `dig +short domain.com`         | Respuesta escueta (solo el dato)                    |
| `dig +noall +answer domain.com` | Solo la sección *answer*                            |
| `dig domain.com ANY`            | Todos los registros (a menudo ignorado, ver abajo)  |

# Anatomía de una respuesta

```shell-session
$ dig google.com

;; ->>HEADER<<- opcode: QUERY, status: NOERROR, id: 16449
;; flags: qr rd ad; QUERY: 1, ANSWER: 1, AUTHORITY: 0, ADDITIONAL: 0

;; QUESTION SECTION:
;google.com.                    IN      A

;; ANSWER SECTION:
google.com.             0       IN      A       142.251.47.142

;; Query time: 0 msec
;; SERVER: 172.23.176.1#53(172.23.176.1) (UDP)
```

Leer la salida sección por sección:

- **Header**: `status: NOERROR` indica <mark style="background: #ADCCFFA6;">consulta exitosa</mark>; `id` es el identificador. Los **flags** importan: `qr` (es una <mark style="background: #FFB8EBA6;">respuesta</mark>), `rd` (se pidió <mark style="background: #FFB8EBA6;">recursión</mark>), `ad` (el <mark style="background: #FFB86CA6;">resolver considera el dato auténtico</mark> — relacionado con `DNSSEC`). Los contadores dicen cuántas entradas hay en cada sección.
- **Question**: repite la <mark style="background: #FFB86CA6;">pregunta</mark> —"¿cuál es el `A` de `google.com`?"—.
- **Answer**: la <mark style="background: #FFB86CA6;">respuesta</mark>. El número antes de `IN A` es el `TTL` del registro —el <mark style="background: #FFB86CA6;">valor lo fija la zona</mark>; en una respuesta cacheada por un *resolver* <mark style="background: #FFB8EBA6;">representa los segundos que le quedan</mark>—. Aquí sale `0` porque responde un *resolver* local con el registro casi expirado; en una consulta normal verás el `TTL` publicado (p. ej. `300`).
- **Footer**: tiempo de consulta, `SERVER` que respondió (con puerto `53` y protocolo `UDP`) y tamaño del mensaje.

Para *scripting* y pipelines, `+short` <mark style="background: #FFB8EBA6;">devuelve solo el valor</mark> —ideal para encadenar con otras herramientas—:

```bash
$ dig +short hackthebox.com

104.18.20.126
104.18.21.126
```

# Los flags que de verdad cambian el trabajo

Tres opciones hacen cosas que no son "consultar un registro", y la documentación de BIND las define con precisión:

| Flag | Qué dice el manual de BIND 9 | Para qué sirve en recon |
| - | - | - |
| `+trace` | *"toggles tracing of the delegation path from the root name servers for the name being looked up"* | <mark style="background: #ADCCFFA6;">Hace consultas **iterativas** desde la raíz y sigue las delegaciones</mark>, así que muestra la cadena completa de NS y salta la caché del resolutor. Es como se detecta una delegación rota o un NS olvidado |
| `+nssearch` | *"dig attempts to find the authoritative name servers for the zone containing the name being looked up, and display the SOA record that each name server has for the zone"* | <mark style="background: #FFB86CA6;">Pregunta el SOA a **cada** autoritativo y los compara</mark>. Si uno devuelve un `serial` distinto, hay un secundario desincronizado — y un desincronizado suele ser el que todavía permite `AXFR` |
| `+dnssec` | *"requests that DNSSEC records be sent by setting the DNSSEC OK (DO) bit in the OPT record"* | Trae `RRSIG`, `NSEC`/`NSEC3` y `DNSKEY`. Los `NSEC` son el material de [[04 - Transferencias de zona DNS\|zone walking]] |

<mark style="background: #FF5582A6;">`+nssearch` es el flag infravalorado del recon DNS</mark>: en treinta segundos te dice cuál de los servidores de nombres está peor mantenido, que es exactamente donde hay que probar la transferencia de zona.

```shell-session
$ dig +nssearch inlanefreight.com
SOA ns1.inlanefreight.com. admin.inlanefreight.com. 2026121501 7200 3600 1209600 300 \
    from server 203.0.113.11 in 24 ms.
SOA ns2.inlanefreight.com. admin.inlanefreight.com. 2026091802 7200 3600 1209600 300 \
    from server 203.0.113.12 in 31 ms.
#  ← los serials no coinciden: ns2 lleva meses sin recibir la zona
```

`+short` y `+noall +answer` son los dos modos de salida que hay que tener en los dedos. El manual define `+all`/`+noall` como *"sets or clears all display flags"*, así que `+noall +answer` es "apaga todo y enciende solo la respuesta" — el formato que da nombre, tipo, TTL y valor, y nada más.

# Tipos de registro, con su número

Los números importan cuando lees capturas de tráfico o cuando una herramienta los reporta en crudo. Verificados contra el registro de IANA:

| Tipo | Nº | Qué aporta al recon |
| - | :-: | - |
| `A` / `AAAA` | 1 / 28 | La IP. El objetivo final de casi todo |
| `NS` | 2 | Los autoritativos: a quién preguntar y contra quién probar `AXFR` |
| `CNAME` | 5 | <mark style="background: #FFB86CA6;">Apunta a infraestructura de terceros → candidato a *subdomain takeover*</mark> |
| `SOA` | 6 | `serial` (sincronización) y el correo del administrador |
| `MX` | 15 | Proveedor de correo: Google, Microsoft, Proofpoint… |
| `TXT` | 16 | SPF, DKIM, DMARC y **verificaciones de servicios SaaS**: cada `-site-verification` delata un proveedor |
| `SRV` | 33 | Servicios internos: `_ldap._tcp`, `_sip._tcp`, `_kerberos._tcp` |
| `CAA` | 257 | Qué CA puede emitir: acota la búsqueda en [[07 - Certificate Transparency logs\|CT]] |
| `NSEC` / `NSEC3` | 47 / 50 | Material de *zone walking* |
| `SVCB` / `HTTPS` | 64 / 65 | Parámetros de conexión; el `HTTPS` puede revelar ALPN e **IPv4/IPv6 hints** distintas del `A` |
| `AXFR` / `IXFR` | 252 / 251 | Pseudo-tipos de transferencia de zona |

<mark style="background: #FFB8EBA6;">El `TXT` es el registro más rentable y el que menos se mira</mark>: el SPF enumera por `include:` toda la infraestructura de correo de terceros, y las líneas de verificación (`google-site-verification`, `atlassian-domain-verification`, `MS=`…) son un inventario gratis de qué SaaS usa la organización.

> [!warning]+ Precisión: el tipo 255 no se llama "ANY"
> En el registro de IANA el tipo 255 está dado de alta como **`*`**, con el significado *"A request for some or all records the server has available"*. "ANY" es el nombre que le pone `dig`, no el nombre registrado. Da igual para el día a día, e importa si lees la especificación.
>
> Y en todo caso la consulta está prácticamente muerta: por la **RFC 8482**, la mayoría de servidores la ignoran o devuelven una respuesta mínima para evitar abuso y amplificación.

> [!warning]+ Autorización y rate limiting
> Algunos autoritativos detectan y bloquean ráfagas de consultas, y una enumeración extensa contra los NS del objetivo deja de ser pasiva. <mark style="background: #FF5582A6;">Confirma autorización y alcance antes de barrer</mark>, y para volumen usa resolutores públicos en lugar de los del objetivo.

> [!info]+ Alternativas modernas a `dig`
> En recon automatizado actual conviene conocer relevos más rápidos y *script-friendly*:
> - `dnsx` (ProjectDiscovery): resolución masiva de listas de subdominios, filtrado por tipo de registro y detección de *wildcards* — la pieza estándar tras un `subfinder` (ver [[06 - Fuerza bruta de subdominios]]).
> - `doggo` y `dog`: clones modernos de `dig` con salida en color y `JSON` nativo.
> - `q` (de natesales): cliente DNS que soporta `DoH`/`DoT`/`DoQ` y salida `JSON`.
> Para `dig` clásico, `dig +dnssec` añade la validación `DNSSEC` a la consulta.

Una consulta puntual revela registros sueltos. El premio gordo es obtener la **zona completa** de una sola petición: cuando un servidor está mal configurado, una transferencia de zona vuelca todos sus registros. Eso es [[04 - Transferencias de zona DNS]].
