---
tags:
  - Active-Directory
  - Pentesting/Explotacion
Descripción: "El fichero de configuración es donde se decide si Responder captura o deja relayear, a quién responde y si fuerza la caída de Kerberos a NTLM"
Fecha de actualización: 2026-12-26
Nota previa: "[[00 - Responder - envenenadores y servidores, dos mitades distintas]]"
Nota siguiente: "[[02 - Downgrades, WPAD y DHCP con Responder]]"
Area: "[[Responder.base|Responder]]"
---

<mark style="background: #ADCCFFA6;">Las decisiones que importan no están en la línea de comandos: están en `Responder.conf`</mark>. Es la diferencia entre una sesión que captura hashes que no vas a poder crackear y una que le entrega las víctimas a `ntlmrelayx`, y entre responder a toda la red o solo a lo que te interesa.

# Apagar servidores: el requisito del relay

En `[Responder Core]` cada servidor tiene su interruptor:

```text
MDNS = On
LLMNR = On
NBTNS = On
SMB = On
HTTP = On
HTTPS = On
LDAP = On
DNS = On
SQL = On
FTP = On
POP = On
SMTP = On
IMAP = On
DCERPC = On
WINRM = On
RDP = On
QUIC = On
SNMP = On
MQTT = On
MYSQL = On
Kerberos = On
DHCPv6 = Off
```

> [!danger]+ Para relayear: `SMB = Off` y `HTTP = Off`
> Es el fallo que rompe el ataque en silencio y el que más se repite. `ntlmrelayx` necesita escuchar en **445** y **80**; Responder, por defecto, ya los tiene ocupados. <mark style="background: #FF5582A6;">Si los dejas encendidos, Responder captura un hash que quizá no puedas crackear en lugar de dejar que `ntlmrelayx` lo retransmita, que no requiere crackear nada</mark>. Apagados, Responder queda como puro envenenador —lo único que `ntlmrelayx` no sabe hacer— y le pasa el tráfico.
>
> Las tres primeras claves (`MDNS`, `LLMNR`, `NBTNS`) son los envenenadores: esas **nunca** se apagan si quieres víctimas.

Nota sobre la documentación: el ejemplo del README muestra claves `DHCP` e `IMAPS` que **no existen** en el fichero real. El DHCP se controla por línea de comandos ([[02 - Downgrades, WPAD y DHCP con Responder]]) e IMAPS (993) arranca bajo la clave `IMAP`.

# Targeting: a quién respondes

Cinco claves convierten un envenenador indiscriminado en uno quirúrgico:

| Clave | Qué hace |
| --- | --- |
| `RespondTo` | Responde **solo** a estas IP de origen |
| `RespondToName` | Responde **solo** cuando se pregunta por estos nombres |
| `DontRespondTo` | Excluye estas IP |
| `DontRespondToName` | Excluye estos nombres |
| `DontRespondToTLD` | Excluye dominios de primer nivel enteros |

<mark style="background: #8000E1A6;">`RespondToName` es la respuesta directa a la detección por *honeypot query*</mark>: si solo respondes a `FILESRV01` —un nombre que viste pedirse de verdad durante la pasada en `-A`—, la sonda del defensor que pregunta por `asdkjhasd123` no recibe respuesta y no te encuentra. `DontRespondTo` sirve para lo contrario: excluir la IP de la estación del equipo azul o de un servidor crítico que no quieres tocar.

# Dos claves de higiene que casi nadie toca

```text
AutoIgnoreAfterSuccess = Off
CaptureMultipleCredentials = On
CaptureMultipleHashFromSameHost = On
```

<mark style="background: #FFB86CA6;">`AutoIgnoreAfterSuccess = On` deja de envenenar a un host en cuanto le has sacado una credencial</mark>. En un engagement sigiloso es casi obligatorio: seguir contestándole a la misma máquina durante horas no aporta nada nuevo y multiplica las autenticaciones anómalas hacia tu IP, que es precisamente lo que correla el SIEM. Lo mismo con `CaptureMultipleHashFromSameHost`: capturar el mismo hash veinte veces no mejora tu posición, solo tu ruido.

El `Challenge` también vive aquí: por defecto `Random`, y se fija a un valor conocido cuando el objetivo es crackear con una tabla precomputada ([[02 - Downgrades, WPAD y DHCP con Responder]]).

# `KerberosMode`: forzar la caída a NTLM

La sección `[Kerberos]` es la parte moderna de Responder y la que menos aparece en el material:

```text
KerberosMode = CAPTURE
```

- **`CAPTURE`** — recoge el material Kerberos que pase (`logs/Kerberos-AES-<IP>.txt`).
- **`FORCE_NTLM`** — según el propio comentario del fichero, «responds with `KDC_ERR_ETYPE_NOSUPP`», lo que hace que el cliente **caiga a NTLM**. El comentario lo resume así: «Good for: Relay attacks, faster cracking».

<mark style="background: #FF5582A6;">Eso es la respuesta a un dominio que ya no te da NetNTLM porque todo va por Kerberos</mark>: no es que el vector esté muerto, es que hay que provocar el *fallback*. Y encaja con la dirección en que se mueven los dominios en 2026 ([[04 - Kerberos por dentro]]): cuanto más AES-only está el entorno, más valor tiene esta clave.

> [!warning]+ Forzar el fallback es ruidoso por definición
> Un KDC falso respondiendo `KDC_ERR_ETYPE_NOSUPP` produce un patrón que no ocurre de forma natural, y una caída masiva de Kerberos a NTLM en un dominio que no usa NTLM es llamativa para cualquier NDR. Úsalo contra objetivos concretos con `RespondTo`, no a lo ancho.

# Documentar lo que has hecho

```text
SessionLog = Responder-Session.log
PoisonersLog = Poisoners-Session.log
AnalyzeLog = Analyzer-Session.log
```

El `PoisonersLog` registra a qué nombres respondiste y cuándo. Es lo que se adjunta cuando el cliente pregunta qué alcance real tuvo el ataque, y lo que te permite afirmar que **no** tocaste un sistema concreto ([[02 - Evidencias, capturas y redacción|custodia de evidencias]]).

> [!info]+ Fuentes
> Claves citadas del fichero [`Responder.conf`](https://github.com/lgandx/Responder/blob/master/Responder.conf) del repositorio `lgandx/Responder`, consultado el 2026-12-26; el comentario sobre `FORCE_NTLM` y `KDC_ERR_ETYPE_NOSUPP` es del propio fichero. La discrepancia entre las claves del README y las del fichero real está comprobada a esa fecha.
