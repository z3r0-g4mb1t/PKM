---
tags:
  - Active-Directory
  - Windows
  - Tipo/Introduccion
Descripción: "Rubeus: la navaja de Kerberos en Windows (GhostPack) — qué hace, con qué contexto de identidad opera y cómo se lanza desde un C2 sin tocar disco"
Fecha de actualización: 2026-11-23
Nota previa: ""
Nota siguiente: "[[01 - Referencia de comandos de Rubeus]]"
Area: "[[Rubeus.base|Rubeus]]"
---
---

<mark style="background: #ADCCFFA6;">`Rubeus` es el conjunto de herramientas en C# de GhostPack para interactuar con Kerberos a bajo nivel desde Windows</mark>: pedir y manipular tickets, roasting, delegación, forjado y cosecha. Es el equivalente Windows de lo que `impacket` hace desde Linux, y la herramienta de referencia cuando ya tienes ejecución dentro del dominio — el caso de CRTO, donde corre **desde el Beacon**.

# Con qué identidad opera

La clave para no frustrarse con Rubeus: casi todo lo que hace depende del **contexto de autenticación del proceso en que corre**.

- <mark style="background: #FFB8EBA6;">Sin credenciales, usa la sesión de logon actual</mark>: `kerberoast`, `asreproast` y `asktgs` funcionan con el TGT que ya tienes en memoria, sin privilegios especiales.
- Con `/user` + `/rc4|/aes256`, actúa **como otra cuenta** cuyo hash/clave tengas (típico tras un volcado o un spray).
- <mark style="background: #FFB86CA6;">Operaciones que tocan la memoria LSA de otras sesiones</mark> —`dump`, `monitor`, `tgtdeleg`, inyectar un ticket en **otro** logon con `/luid`— exigen **elevación** (admin local / `SeTcbPrivilege`). `ptt` en tu propia sesión, no.

# Cómo se lanza (y por qué importa para OPSEC)

En un pentest clásico corre en disco (`.\Rubeus.exe`). En Red Team <mark style="background: #FF5582A6;">se ejecuta **en memoria** vía `execute-assembly` del C2</mark>, sin que el binario toque el disco:

```text
beacon> execute-assembly C:\tools\Rubeus.exe kerberoast /nowrap
```

Rubeus es un binario de GhostPack muy firmado por AV/EDR: su nombre, sus *strings* y el patrón de `execute-assembly` (un `.NET` cargado en un proceso que no debería tenerlo) son señales conocidas. En real se usa ofuscado/recompilado y en un proceso de sacrificio. El modelo de operación desde C2 está en [[05 - Operar AD desde un C2]]; la OPSEC de Kerberos (etypes, ráfagas, `4769`) en [[68 - OPSEC de Kerberos]].

# Qué cubre, y dónde se explota cada cosa

| Familia | Para qué | Técnica del vault |
| --- | --- | --- |
| `kerberoast` / `asreproast` | sacar material crackeable offline | [[26 - Kerberoasting]] · [[27 - AS-REP Roasting]] |
| `asktgt` / `asktgs` / `ptt` | PtH→TGT, pedir tickets, inyectarlos | [[46 - El problema Double Hop de Kerberos]] |
| `s4u` | delegación constrained y RBCD | [[34 - Delegación restringida (constrained)]] · [[35 - Delegación basada en recursos (RBCD)]] |
| `tgtdeleg` | extraer un TGT usable sin elevación | [[33 - Delegación sin restricciones (unconstrained)]] |
| `golden` / `diamond` | forjar tickets | [[58 - Golden ticket]] · [[69 - Forjado de tickets y su detección]] |
| `monitor` / `dump` / `harvest` | cosechar tickets de la memoria | [[33 - Delegación sin restricciones (unconstrained)]] |

> [!info]+ Fuentes
> [GhostPack/Rubeus](https://github.com/GhostPack/Rubeus), [docs de comandos (SpecterOps)](https://docs.specterops.io/ghostpack-docs/Rubeus-mdx). El uso concreto de cada familia, en [[01 - Referencia de comandos de Rubeus]]. Base de Kerberos en [[03 - Kerberos por dentro]].
