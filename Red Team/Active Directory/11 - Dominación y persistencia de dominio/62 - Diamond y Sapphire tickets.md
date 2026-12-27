---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Post-Explotacion
Descripción: "Forjado sigiloso: diamond modifica el PAC de un TGT legítimo y sapphire copia el PAC de un usuario privilegiado real vía S4U, evadiendo la heurística del golden"
Fecha de actualización: 2026-12-26
Nota previa: "[[61 - Silver ticket]]"
Nota siguiente: "[[63 - Persistencia de directorio]]"
Area: "[[AD Dominación de dominio.base|Dominación de dominio]]"
---

El golden ticket tiene un problema de OPSEC: se forja **de cero**, así que no hay un `AS-REQ` previo que lo justifique, y la heurística "un TGT en uso que el DC nunca emitió" lo caza. Los **diamond** y **sapphire** tickets nacen precisamente para cerrar ese hueco: parten de un TGT **legítimo** y solo manipulan su contenido. Mismo poder que el golden, mucho menos rastro.

# Diamond ticket — modificar un TGT real

<mark style="background: #ADCCFFA6;">Un diamond ticket pide un TGT **legítimo** (hay `AS-REQ`/`4768` normal en el DC) y luego lo descifra con la clave de `krbtgt`, le **modifica el PAC** (grupos, usuario) y lo vuelve a cifrar</mark>. Para el DC, hubo una emisión real; lo que cambió es a quién representa el ticket — y eso no se ve desde fuera. Necesitas, como el golden, la clave de `krbtgt`, más unas credenciales cualesquiera para pedir el TGT base:

```powershell
.\Rubeus.exe diamond /creduser:raj /credpassword:Pass123 /domain:inlanefreight.local /user:raj /ticketuser:Administrator /ticketuserid:500 /groups:512 /krbkey:<clave AES-256 de krbtgt> /ptt
```

<mark style="background: #FFB86CA6;">`/creduser` + `/credpassword` piden el TGT real; `/ticketuser` es a quién suplantas al reescribir el PAC</mark>. El resultado: un TGT de `Administrator` que, a ojos del DC, nació de una autenticación legítima de `raj`. Mata la detección "TGT sin AS-REQ" del golden.

# Sapphire ticket — copiar el PAC de un admin real

El sapphire lleva la idea al extremo. En vez de **inventar** el PAC (grupos, SIDs), <mark style="background: #FF5582A6;">**copia el PAC de un usuario privilegiado real**</mark> obtenido vía S4U2Self. El ticket resultante tiene un PAC que es, byte a byte, el de un `Domain Admin` legítimo — indistinguible incluso para un análisis del PAC que buscara campos "demasiado perfectos o imposibles". Es el estado del arte en forjado sigiloso. Impacket lo hace con `-request -impersonate`:

```shell-session
$ impacket-ticketer -request -impersonate Administrator \
    -domain inlanefreight.local -user raj -password Pass123 \
    -aesKey <clave AES-256 de krbtgt> -domain-sid S-1-5-21-... Administrator
$ export KRB5CCNAME=Administrator.ccache
```

- `-request` pide un TGT real (hay `AS-REQ`).
- `-impersonate Administrator` hace que el PAC se tome del `Administrator` **real** vía S4U, no de valores inventados.

# Por qué importan: la carrera rojo-azul

```mermaid
flowchart LR
    G[Golden] -->|evade "TGT sin AS-REQ"| D[Diamond]
    D -->|evade "PAC inconsistente"| S[Sapphire]
    S -->|PAC real, indistinguible| X[Estado del arte]
```

<mark style="background: #8000E1A6;">Cada técnica nace para evadir la detección de la anterior</mark>. El golden lo caza el "TGT sin AS-REQ"; el diamond lo resuelve (hay AS-REQ real) pero un PAC mal construido aún puede delatar; el sapphire copia un PAC real y cierra también ese flanco. Entender esta progresión es parte del temario CRTO —y la razón de que, teniendo la clave de krbtgt y buscando sigilo, **diamond/sapphire sea la opción por defecto hoy**, no golden.

> [!warning]+ Lo que sigue delatando
> Ni diamond ni sapphire son mágicos: el **encryption type** sigue contando (fórjalos en AES, no RC4), y el endurecimiento de la **validación del PAC** complica los PAC manipulados — y son **tres** oleadas distintas que conviene no confundir: `KB5008380` (PAC_REQUESTOR, enforcement oct-2022), `KB5020805` (*full PAC signature*, full enforcement 10-oct-2023) y `KB5037754` (Network Ticket Logon, 2024-2025) — el sapphire lo sortea copiando uno real, el diamond no del todo. Y obtener la clave de `krbtgt` (DCSync) ya generó su propia alerta. El análisis de qué caza a cada uno está en [[71 - Forjado de tickets y su detección]].
>
> Fuentes: [Rubeus — diamond](https://github.com/GhostPack/Rubeus), [impacket ticketer -request](https://github.com/fortra/impacket), [Semperis — diamond/sapphire](https://www.semperis.com/blog/golden-ticket-attack-vs-diamond-ticket-attack/). Base en [[04 - Kerberos por dentro]].
