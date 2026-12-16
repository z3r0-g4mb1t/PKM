---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Explotacion
  - Tipo/Deteccion
Descripción: "Operar con Kerberos sin delatarte: downgrade a RC4, roasting dirigido, FAST/armoring, encryption types y los eventos 4769/4768 que modela el defensor"
Fecha de actualización: 2026-12-10
Nota previa: "[[67 - Recon y enumeración sigilosa]]"
Nota siguiente: "[[69 - Forjado de tickets y su detección]]"
Area: "[[Evasión y OPSEC.base|Evasión y OPSEC]]"
---

Kerberos es el terreno donde más se juega la OPSEC en AD, porque casi todo pasa por el DC y queda en sus eventos `4768`/`4769`. La mecánica del protocolo está en [[03 - Kerberos por dentro]]; esta nota es cómo usarlo sin que cada acción sea una bandera roja. El hilo conductor es uno: <mark style="background: #ADCCFFA6;">el **tipo de cifrado** del ticket es tu mayor indicador, y casi siempre está en tu mano elegirlo</mark>.

# El downgrade a RC4: el error que más delata

Un ticket Kerberos va cifrado con la clave del principal, y esa clave puede ser el NT hash (cifrado **RC4**, tipo `0x17`) o una clave **AES** (`0x12` para AES-256). Históricamente los atacantes **forzaban RC4** porque se crackea mucho más rápido (Hashcat `13100` vs `19700`). El problema:

> [!warning]+ Pedir RC4 en un dominio AES es una alarma de alta fidelidad
> Los dominios modernos operan "AES-only" o casi: los tickets legítimos son AES. <mark style="background: #FF5582A6;">Una petición `4769` (TGS) con `Ticket Encryption Type 0x17` (RC4) en ese entorno es anómala por sí sola</mark>, y MDI y cualquier SIEM decente la marcan — es la firma clásica del Kerberoasting con downgrade. El atacante que fuerza RC4 para crackear más rápido está cambiando horas de GPU por una alerta garantizada. En 2026 ese trato casi nunca compensa.

La regla: **pide en el tipo de cifrado que el dominio usa por defecto**. Si es AES, roastea en AES (más lento de crackear, pero solo si la contraseña es débil — y si lo es, caerá igual) y no generes la anomalía. Herramientas como Rubeus lo contemplan: `/rc4opsec` pide RC4 **solo** a las cuentas que no soportan AES (donde RC4 no es anómalo), y `/aes` fuerza AES.

# Kerberoasting dirigido, no masivo

El Kerberoasting ([[26 - Kerberoasting]]) es barato de detectar si se hace mal: pedir TGS de **todas** las cuentas con SPN de golpe es una ráfaga de `4769` que ningún comportamiento legítimo produce.

- **Enumera primero por LDAP** (qué cuentas tienen SPN, con los filtros de [[13 - Filtros de alto valor para el atacante]]) y pide **solo** las que valen la pena (cuentas con privilegio, contraseñas probablemente viejas).
- **Reparte en el tiempo**: unas pocas peticiones espaciadas se pierden en el tráfico Kerberos normal; cincuenta en diez segundos no.
- **Evita las cuentas que huelen a honeytoken** (SPN jugoso, `lastLogon` nulo, contraseña antiquísima) — [[71 - Movimiento lateral, ejecución y deception]].

# AS-REP roasting y pre-autenticación

El AS-REP roasting ataca cuentas con la **pre-autenticación deshabilitada** ([[03 - Kerberos por dentro]]): pides un `AS-REP` y obtienes material cifrado con el hash de la cuenta para crackear offline, **sin credenciales**. OPSEC:

- Genera eventos `4768` (AS-REQ). Pedir AS-REP de muchas cuentas es, de nuevo, una ráfaga detectable; enumera por LDAP qué cuentas tienen `DONT_REQ_PREAUTH` y ve a por esas, no a por todas.
- El mismo cuidado con el encryption type aplica: el AS-REP roasteable también se pide y crackea, y pedirlo en RC4 cuando no toca es igual de anómalo.

# Overpass-the-hash: preferir la clave AES

*Overpass-the-hash* (pass-the-key) convierte un hash/clave robado en un TGT legítimo: en vez de reutilizar el NT hash por NTLM (PtH), pides un TGT y operas por Kerberos, que es lo normal en el dominio. <mark style="background: #8000E1A6;">Hacerlo con la **clave AES** (`/aes256`) en vez de con el NT hash (`/rc4`) produce un TGT AES indistinguible de uno legítimo</mark>; hacerlo con el NT hash genera un TGT RC4 anómalo (misma alarma que arriba). Si robaste solo el NT hash y el dominio es AES, esa es una razón para preferir robar/derivar la clave AES cuando puedas.

# FAST / Kerberos armoring: qué cambia (y qué no) para ti

El **FAST** (*Flexible Authentication Secure Tunneling*, RFC 6113), o *Kerberos armoring*, envuelve el intercambio AS en un túnel cifrado con la clave de la **cuenta de máquina** del cliente. Cada vez se ve más en dominios endurecidos (Tier 0, cuentas privilegiadas), y conviene saber qué te toca:

- **Lo que mata**: el esnifado y la manipulación del AS-REQ/AS-REP. En un dominio con FAST *exigido*, una petición AS **sin armar** —lo que mandan por defecto las herramientas de roasting— la **rechaza** el KDC, y eso en sí es un *tell*: tu tooling tiene que armar la petición (necesita un TGT de máquina como *armor ticket*). El `4768` lleva un indicador de armoring y aparece el `PA-ENCRYPTED-CHALLENGE` (tipo `138`) — telemetría nueva para el defensor.
- <mark style="background: #FF5582A6;">Lo que **no** cambia</mark>: el **Kerberoasting** sigue igual (el TGS va cifrado con la clave del servicio, no con el canal) y el **AS-REP roasting** de cuentas sin pre-auth también (no hay pre-auth que armar — esas cuentas ni usan el túnel). <mark style="background: #FFB86CA6;">FAST **no es** una defensa contra el roasting, por mucho que se venda así</mark>; la cura del roasting sigue siendo AES + contraseñas fuertes + quitar `DONT_REQ_PREAUTH`.
- **Estado**: desactivado por defecto, con cuatro niveles de soporte; solo el más alto (*Fail unarmored authentication requests*) lo exige. Operar dentro de un dominio con FAST exigido —y abusarlo— es lo que explora el PoC `BreakFAST`.

# El checklist de OPSEC Kerberos

Antes de cualquier operación Kerberos, las tres preguntas de [[66 - OPSEC en AD - el modelo de detección y el mindset]] se concretan así:

1. **¿Encryption type correcto?** AES si el dominio es AES. Nunca forzar RC4 "por costumbre".
2. **¿Dirigido, no masivo?** Enumera por LDAP y pide solo lo que vale; reparte en el tiempo.
3. **¿Desde quién?** Las peticiones Kerberos desde una cuenta que ya usa esos servicios son ruido; desde una cuenta que nunca los toca, señal.

El forjado de tickets (golden/silver/diamond) es el siguiente nivel y tiene su propia OPSEC —sobre todo el encryption type del ticket forjado y la heurística "TGT sin AS-REQ previo"—, en [[69 - Forjado de tickets y su detección]].

> [!info]+ Fuentes
> [Rubeus — kerberoast / opsec flags](https://github.com/GhostPack/Rubeus), eventos [`4769`](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/auditing/event-4769) y [`4768`](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/auditing/event-4768), [MDI — Kerberoasting / suspicious Kerberos](https://learn.microsoft.com/en-us/defender-for-identity/alerts-xdr). FAST/armoring: [RFC 6113](https://www.rfc-editor.org/info/rfc6113), análisis de enforcement de [cbev0x (2026)](https://cbev0x.github.io/personal/research/2026/07/29/Kerberos_FAST_Research_part_1.html) y PoC [BreakFAST](https://github.com/monsieurPale/BreakFAST). Mecánica en [[03 - Kerberos por dentro]].
