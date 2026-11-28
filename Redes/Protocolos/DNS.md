---
tags:
  - Redes
  - Protocolos
Descripción: "DNS de 0: la base de datos jerárquica y distribuida que resuelve nombres, el flujo recursivo/iterativo, tipos de registro, zonas y AXFR, DNSSEC y el DNS cifrado (DoH/DoT)"
Fecha de actualización: 2026-11-28
Area: "[[Protocolos de red.base|Protocolos de red]]"
---
---

<mark style="background: #ADCCFFA6;">`DNS` (*Domain Name System*) es la base de datos **jerárquica y distribuida** que traduce nombres de dominio a direcciones IP</mark> —y a bastante más: servidores de correo (`MX`), servicios (`SRV`), texto (`TXT`)—. No existe una base central: la información está repartida entre millones de servidores que se delegan autoridad unos a otros. Es la guía telefónica de Internet, y para un atacante, un mapa de la infraestructura del objetivo.

# La jerarquía del espacio de nombres

Un nombre se lee de derecha a izquierda, de lo más general a lo más específico:

```text
www.tienda.inlanefreight.com.
│    │      │             │  └─ raíz (punto implícito)
│    │      │             └──── TLD (.com)
│    │      └────────────────── dominio de 2º nivel
│    └───────────────────────── subdominio
└────────────────────────────── host
```

Cada nivel **delega** autoridad en el siguiente: los *root servers* saben quién gestiona `.com`, los de `.com` saben quién gestiona `inlanefreight.com`, y el servidor **autoritativo** de ese dominio tiene la verdad de sus registros.

# El flujo de resolución (recursivo vs iterativo)

Esto hay que entenderlo de 0, porque de ahí salen la mayoría de ataques:

1. Tu equipo (el *stub resolver*) pregunta a su **resolver recursivo** configurado (el del ISP, `8.8.8.8`, o el DNS interno de la empresa): "¿IP de `www.inlanefreight.com`?".
2. El resolver, si no lo tiene en caché, hace consultas **iterativas**: pregunta a un *root server* (→ te deriva a `.com`), al servidor de `.com` (→ te deriva al autoritativo del dominio), y al autoritativo (→ responde la IP).
3. El resolver **cachea** la respuesta durante el `TTL` (*Time To Live*) del registro y se la da a tu equipo.

<mark style="background: #FFB8EBA6;">La distinción clave: el **cliente** pide resolución *recursiva* (resuélvelo tú entero), y el **resolver** usa consultas *iterativas* para lograrlo</mark>. Un servidor autoritativo normalmente **no** debería hacer recursión para desconocidos (si la hace, es *open resolver* — abusable para amplificación DDoS y *cache snooping*).

| Rol del servidor | Función |
| - | - |
| `Root` | Cúspide; deriva a los TLD. |
| `Authoritative` | Posee la **verdad** de una zona. |
| `Recursive resolver` | Resuelve por el cliente, consultando la jerarquía. |
| `Caching` | Guarda respuestas durante el `TTL`. |
| `Forwarder` | Reenvía a otro resolver. |

# Tipos de registro

| Registro | Contenido | Interés ofensivo |
| - | - | - |
| `A` / `AAAA` | Nombre → IPv4 / IPv6 | Hosts vivos |
| `MX` | Servidor de correo | Superficie de correo, anti-spoofing |
| `NS` | Nameservers autoritativos | Objetivos de AXFR |
| `CNAME` | Alias de un nombre a otro | *Subdomain takeover* si queda colgante |
| `TXT` | Texto: `SPF`, `DMARC`, `DKIM`, verificaciones | *Spoofability* del correo, fugas |
| `SOA` | *Start of Authority*: primario, contacto, serial | Serial de zona (IXFR) |
| `PTR` | IP → nombre (inversa) | Mapeo de rangos |
| `SRV` | Servicio + puerto | <mark style="background: #FFB86CA6;">`_ldap._tcp.dc._msdcs` revela DCs de AD</mark> |

# Puertos, zonas y transferencias

- **`UDP 53`** — consultas normales. Históricamente la respuesta se limitaba a 512 bytes; **EDNS0** ([RFC 6891](https://datatracker.ietf.org/doc/html/rfc6891)) permite respuestas UDP mayores.
- **`TCP 53`** — <mark style="background: #FFB8EBA6;">transferencias de zona (`AXFR`), respuestas grandes y DNSSEC</mark>. Que el `TCP/53` esté abierto suele delatar un autoritativo.

Una **zona** es la porción del espacio de nombres que administra un servidor (su fichero, en BIND, se declara en `named.conf`). Los servidores primario y secundario se sincronizan por **transferencia de zona**: `AXFR` (completa) o `IXFR` (incremental, por serial del `SOA`). Es una operación que **debe restringirse a los secundarios autorizados** (`allow-transfer`), porque vuelca la zona entera a quien la pida.

# DNSSEC: integridad, y un efecto colateral

DNSSEC firma criptográficamente los registros para que el resolver verifique que no han sido manipulados (contra el *cache poisoning*). Piezas: `DNSKEY` (clave de la zona), `RRSIG` (firma de cada *recordset*), `DS` (ancla en la zona padre). Para poder "probar" que un nombre **no** existe de forma firmada, añade registros `NSEC`/`NSEC3`:

- **`NSEC`** encadena los nombres existentes en orden alfabético ("entre `a.dominio` y `c.dominio` no hay nada"). <mark style="background: #FF5582A6;">Ese encadenamiento permite **caminar la zona** (`zone walking`) y enumerar todos los nombres</mark> aunque la AXFR esté cerrada.
- **`NSEC3`** usa hashes para dificultarlo, pero siguen siendo crackeables offline.

# DNS cifrado: DoH y DoT

Relevante en 2026 por los puntos ciegos que crea:

- **DoT** (*DNS over TLS*, `TCP/853`) y **DoH** (*DNS over HTTPS*, `TCP/443`) cifran la consulta cliente↔resolver. <mark style="background: #8000E1A6;">El tráfico DNS deja de ser inspeccionable por la red</mark> — bueno para la privacidad, un problema para el defensor (DoH sobre 443 se mezcla con el tráfico web) y una vía de **C2/exfiltración** sigilosa para el atacante.

# Relevancia ofensiva

DNS filtra información a raudales mal configurado: una `AXFR` abierta entrega subdominios e IPs internas de golpe, los `SRV`/`TXT` revelan la infraestructura (incluidos los DCs de AD), y los `CNAME` colgantes habilitan *takeover*. El recon pasivo de dominio está en [[01 - Reconocimiento de dominio]]; el ataque directo a un servidor DNS en [[07 - DNS|Footprinting de DNS]] y [[08 - Ataque a DNS]].

> [!info]+ Fuentes
> - [RFC 1034](https://datatracker.ietf.org/doc/html/rfc1034)/[1035](https://datatracker.ietf.org/doc/html/rfc1035) (DNS), [RFC 4033-4035](https://datatracker.ietf.org/doc/html/rfc4033) (DNSSEC), [RFC 7858](https://datatracker.ietf.org/doc/html/rfc7858) (DoT), [RFC 8484](https://datatracker.ietf.org/doc/html/rfc8484) (DoH).
