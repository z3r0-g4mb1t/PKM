---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - TLS
Descripción: "ECH cifra el SNI y mata el recon basado en nombre de servidor; es RFC 9849 desde marzo de 2026 y cambia cómo se enumera y cómo se filtra"
Fecha de actualización: 2026-12-18
Nota previa: "[[11 - Detección, testeo y hardening de TLS]]"
Nota siguiente: "[[13 - TLS post-cuántico]]"
Area: "[[HTTPs-TLS.base|HTTPs/TLS]]"
---

Durante veinte años, TLS tuvo un agujero de privacidad que nadie consideraba un bug: <mark style="background: #ADCCFFA6;">el `ClientHello` viaja **en claro**, y dentro va el `server_name` (SNI) con el dominio exacto al que te conectas</mark>. Todo el cifrado posterior es irrelevante para quien solo quiere saber **a qué sitio** entras: con leer el primer paquete basta. Eso es lo que cierra **Encrypted ClientHello**, y conviene entenderlo porque rompe simultáneamente una técnica defensiva (filtrado por SNI) y una ofensiva (recon por SNI).

> [!info]+ Ya no es un borrador: es RFC
> El material que circula —incluido el de HTB— habla de `draft-ietf-tls-esni` o directamente de **ESNI**, su predecesor. Desde **marzo de 2026** es el <mark style="background: #FF5582A6;">**RFC 9849**, *TLS Encrypted Client Hello*</mark>, *Standards Track* (Rescorla, Oku de Fastly, Sullivan, y Wood de Apple), publicado a partir de la revisión 25 del draft. Su mecanismo de arranque por DNS es un RFC aparte: el **RFC 9848**, *Bootstrapping TLS Encrypted ClientHello with DNS Service Bindings* (Schwartz de Meta, Bishop y Nygren de Akamai), misma fecha.
>
> Si una herramienta o una nota habla de **ESNI**, está desfasada: ESNI cifraba solo el SNI y se abandonó precisamente porque dejaba el resto del `ClientHello` expuesto.

# Cómo funciona: dos ClientHello, uno dentro de otro

El truco es que el cliente manda **dos** `ClientHello` en el mismo mensaje:

| Parte | Qué lleva | Quién lo ve |
| - | - | - |
| **`ClientHelloOuter`** | Según el RFC 9849 §3.2, *"contains innocuous values for sensitive extensions"* y una extensión `encrypted_client_hello` que transporta el interior cifrado. Su SNI es el **`public_name`** | Cualquiera en la red |
| **`ClientHelloInner`** | El `ClientHello` real: el SNI verdadero y —esto es lo que ESNI no hacía— <mark style="background: #FFB8EBA6;">*"other potentially sensitive fields, such as the Application-Layer Protocol Negotiation (ALPN) list"*</mark> | Solo el *client-facing server* |

El cifrado es **HPKE**, con la clave pública del servidor frontal. El `public_name` del `ECHConfig` se define como *"The DNS name of the client-facing server, i.e., the entity trusted to update the ECH configuration"*. En la práctica eso significa que <mark style="background: #FFB86CA6;">todos los clientes de un mismo CDN comparten el mismo SNI visible</mark>: Cloudflare eligió `cloudflare-ech.com` para todos sus clientes.

El efecto es un **anonymity set**. Un observador ve "alguien se conecta a Cloudflare", no "alguien se conecta a `activista.example`". Es, funcionalmente, lo que el *domain fronting* conseguía de forma abusiva —y que los CDN cerraron en 2018— pero ahora como característica diseñada y con el consentimiento del proveedor.

## El arranque: dónde está la clave pública

Aquí está el detalle que importa para el recon. La clave no viaja en el handshake (sería el huevo y la gallina): se publica en **DNS**, en el registro `HTTPS`/`SVCB` del RFC 9460. El RFC 9848 registra el parámetro:

```text
; SvcParamKey  nº 5,  nombre "ech",  valor = ECHConfigList en Base64 (RFC 4648 §4)
example.com.  HTTPS  1 . alpn="h3,h2" ech="AEj+DQBEAQAgACAdd+s...AAA="
```

Tres cosas verificables contra el RFC y que cambian el comportamiento del cliente:

- El valor es el **`ECHConfigList` en Base64**, con su prefijo de longitud redundante incluido, y *"MUST NOT contain escape sequences"*.
- **§5.3**: *"clients that support ECH MUST NOT issue any TLS ClientHello until after SVCB resolution has completed."* <mark style="background: #8000E1A6;">ECH introduce una dependencia dura de DNS antes de cualquier handshake</mark>.
- **§5.1**: un cliente *SVCB-optional* capaz de ECH *"MUST switch to SVCB-reliant connection establishment"* si la resolución SVCB funcionó y **todos** los endpoints traen `ech`. Motivo explícito del RFC: el fallback *"would negate the privacy benefits of ECH"*.

# Qué significa esto para un pentest

## Lo que pierdes

El SNI era una de las fuentes de recon más baratas que existen. <mark style="background: #FF5582A6;">Con ECH desplegado, estas técnicas dejan de funcionar</mark>:

| Técnica | Por qué muere |
| - | - |
| Barrer un rango de IPs leyendo el SNI del tráfico | Todo el tráfico muestra el mismo `public_name` |
| Correlacionar IP ↔ dominio por el `ClientHello` | El `ClientHelloOuter` no distingue clientes del mismo CDN |
| `tlsx`/JARM agrupando infraestructura por nombre | El fingerprint sigue siendo útil, el **nombre** no |
| Filtrado o bloqueo por SNI en el borde (lado defensivo) | No hay SNI que leer; solo cabe bloquear la IP o el `public_name` entero |

Lo que **sí** sigue funcionando, y por eso ECH no es una capa de invisibilidad: el **certificado** del servidor va cifrado en TLS 1.3, pero los **CT logs** siguen publicando cada certificado emitido, el DNS sigue siendo observable (salvo con DoH/DoT), y <mark style="background: #FFB8EBA6;">el propio registro `HTTPS` que publica el `ECHConfig` es público</mark>. Para enumerar, el pivote pasa de "escuchar el handshake" a "consultar DNS y CT".

## Lo que ganas: dos señales nuevas

**La presencia de `ech` en el registro HTTPS es información.** Un dominio que lo publica te dice que está detrás de un proveedor que lo soporta, y el `public_name` te dice **cuál**:

```shell-session
$ dig +short HTTPS target.htb
1 . alpn="h3,h2" ipv4hint=... ech=AEj+DQBE...

# Decodificar el ECHConfigList para leer el public_name
$ dig +short HTTPS target.htb | grep -oE 'ech="[^"]+"' | cut -d'"' -f2 | base64 -d | strings
cloudflare-ech.com
```

**La incoherencia entre el registro y el servidor real es un hallazgo.** El RFC 9848 §4 obliga al publicador a garantizar que **todas** las IPs del `TargetName` corresponden a servidores que tienen la clave privada o son autoritativos para el `public_name`; si no, las conexiones *"will fail entirely"*. Un despliegue parcial —algunas IPs con ECH y otras no— produce fallos intermitentes que el equipo suele atribuir a la red. Y el §8 marca como **NOT RECOMMENDED** un RRset mixto, recomendando que los registros con `ech` lleven menor `SvcPriority`: <mark style="background: #FF5582A6;">un RRset mixto es, literalmente, un downgrade de privacidad explotable</mark>.

> [!warning]+ GREASE ECH: por qué no puedes concluir nada de que "hay ECH"
> El RFC 9849 §6 obliga a los clientes que **no** usan ECH a mandar igualmente *"a dummy ECH extension that is ignored by the server"* —GREASE, [RFC 8701]— para que el tráfico con ECH real y sin él sea indistinguible.
>
> Consecuencia operativa: <mark style="background: #FFB86CA6;">ver la extensión `encrypted_client_hello` en un `ClientHello` **no** significa que ese cliente esté cifrando nada</mark>. Si estás analizando tráfico (blue team, o validando una captura propia), no puedes distinguir GREASE de ECH real sin la clave privada. Es exactamente el objetivo del diseño, y rompe cualquier regla de detección que se base en "marca el tráfico con ECH".

## El mecanismo de rechazo, y el fallo que provoca

Si el servidor no soporta ECH o no puede descifrar la extensión, §3.2: *"it completes the handshake with ClientHelloOuter. This is referred to as rejecting ECH."* Y entonces viene la parte que rompe cosas: *"When ECH is rejected, the resulting connection is not usable by the client for application data."*

El cliente no se queda tirado: el servidor le devuelve `retry_configs` en `ECHEncryptedExtensions` —un `ECHConfigList` nuevo, en orden de preferencia— para que reintente con la configuración al día. El RFC advierte que *"The response is valid only when the server used the ClientHelloOuter"*, y que el cliente *"SHOULD place the value of `ECHConfig.contents.public_name` in the `server_name` extension"*, porque quien no lo haga *"risk breaking the retry mechanism."*

<mark style="background: #8000E1A6;">Traducido a síntoma de pentest</mark>: un servicio que falla solo para clientes modernos, con errores de TLS que no se reproducen con `curl` antiguo, es un candidato a **rotación de clave ECH mal propagada**. La comprobación es directa: compara el `ECHConfig` que publica el DNS con el que devuelve el servidor en `retry_configs`. Si no coinciden, la clave está desincronizada.

# Hardening

- **Publica `ech` en el registro HTTPS, no en otro sitio.** El RFC 9848 §1 lo describe como *"the primary bootstrap mechanism for ECH"*; cualquier otro canal es no estándar.
- **Nunca dejes un RRset mixto** (§8). O todos los endpoints llevan `ech`, o ninguno.
- **Rota la clave con los `retry_configs` ya servidos**, no al revés: primero el servidor acepta la clave nueva, después se publica en DNS.
- **No construyas controles de seguridad sobre el SNI.** Un filtro de salida basado en SNI, un WAF que enruta por SNI o una regla de DLP que lee nombres de dominio del handshake <mark style="background: #FF5582A6;">dejan de funcionar cuando el cliente activa ECH</mark>, y lo hacen en silencio. Es el mismo error de categoría que confiar en el [[06 - Introducción a los Host Header Attacks|`Host`]]: una decisión de seguridad apoyada en un campo que el cliente controla o puede ocultar.
- **DNS cifrado o nada**: ECH sin DoH/DoT es teatro — el observador que ya no ve el SNI sigue viendo la consulta DNS.

La otra transformación profunda de TLS en marcha, y que no tiene nada que ver con privacidad sino con el futuro del propio cifrado, es la migración post-cuántica: [[13 - TLS post-cuántico]].

## Fuentes

- [RFC 9849 — TLS Encrypted Client Hello](https://www.rfc-editor.org/rfc/rfc9849) (Proposed Standard, marzo 2026) — formato del `ECHConfig`, inner/outer, GREASE, rechazo y `retry_configs`.
- [RFC 9848 — Bootstrapping TLS Encrypted ClientHello with DNS Service Bindings](https://www.rfc-editor.org/rfc/rfc9848) (Proposed Standard, marzo 2026) — el SvcParamKey `ech` (nº 5), su formato Base64 y los requisitos de publicación.
- [RFC 9460 — Service Binding and Parameter Specification via the DNS (SVCB/HTTPS RRs)](https://www.rfc-editor.org/rfc/rfc9460) — el marco de registros HTTPS/SVCB.
- [Cloudflare — Encrypted Client Hello: the last puzzle piece to privacy](https://blog.cloudflare.com/announcing-encrypted-client-hello/) (2023-09-29, revisado 2026-07-15) — el SNI exterior compartido `cloudflare-ech.com`.
