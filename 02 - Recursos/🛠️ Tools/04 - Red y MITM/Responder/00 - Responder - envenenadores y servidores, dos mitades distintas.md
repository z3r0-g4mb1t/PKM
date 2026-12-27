---
tags:
  - Active-Directory
  - Pentesting/Explotacion
  - Tipo/Introduccion
Descripción: "Responder son dos herramientas en una —envenenador de resolución de nombres y granja de servidores falsos— y separarlas es lo que decide si capturas, relayeas o te delatas"
Fecha de actualización: 2026-12-26
Nota previa: ""
Nota siguiente: "[[01 - Responder.conf - servidores, targeting y modo Kerberos]]"
Area: "[[Responder.base|Responder]]"
---

<mark style="background: #ADCCFFA6;">Responder hace dos cosas que conviene no confundir: **envenena** la resolución de nombres de difusión, y **levanta servidores falsos** que recogen la autenticación de quien se traga el veneno</mark>. Casi todos los tropiezos con la herramienta —no captura nada, no se puede relayear, salta la detección el primer minuto— vienen de tratarla como una sola cosa.

```mermaid
flowchart LR
    V[Víctima] -->|¿quién es FILESRV01?| P[Envenenador<br/>LLMNR · NBT-NS · mDNS]
    P -->|soy yo| V
    V -->|autenticación| S[Servidores falsos<br/>SMB · HTTP · LDAP · MSSQL…]
    S --> H[NetNTLMv2 capturado]
```

La mitad envenenadora es la que no se puede sustituir; la mitad de servidores **sí** —y de hecho hay que apagarla para relayear ([[23 - NTLM Relay]])—. El mecanismo del ataque y cuándo tiene sentido están en [[21 - Envenenamiento LLMNR y NBT-NS]]; esta nota y las dos siguientes son la herramienta.

# Arrancar: el orden correcto

```shell-session
$ sudo responder -I ens224 -A          # 1. escuchar, sin responder
$ sudo responder -I ens224 -v          # 2. envenenar y capturar
```

- **`-I`, `--interface`** — «Network interface to use. Use 'ALL' for all interfaces».
- **`-A`, `--analyze`** — «Analyze mode. See requests without poisoning. (passive)».
- **`-v`, `--verbose`** — «Increase verbosity. (recommended)». Lo dice la propia ayuda: sin él te pierdes la mitad de lo que pasa.

<mark style="background: #FF5582A6;">`-A` no es una formalidad: es el único modo que no te delata</mark>. Responder, envenenando, contesta a **todo** nombre que se pregunte, incluidos los inexistentes — que es exactamente la *honeypot query* con la que se le detecta. Diez minutos en `-A` te dicen qué nombres se piden de verdad en ese segmento, y con eso puedes acotar a qué responder en vez de responder a todo ([[01 - Responder.conf - servidores, targeting y modo Kerberos]]).

# Qué recoge, y dónde lo deja

Lo capturado se guarda por protocolo y por IP de origen, más una base de datos SQLite:

```text
Responder.db
logs/SMB-NTLMv2-<IP>.txt
logs/HTTP-NTLMv2-<IP>.txt
logs/MSSQL-NTLMv2-<IP>.txt
logs/LDAP-Cleartext-<IP>.txt
logs/FTP-Cleartext-<IP>.txt
logs/SMTP-Cleartext-<IP>.txt
logs/Kerberos-AES-<IP>.txt
logs/RDP-NTLMv2-<IP>.txt
logs/WinRM-NTLMv2-<IP>.txt
```

Dos detalles que valen más de lo que parecen:

- <mark style="background: #FFB86CA6;">Los ficheros `-Cleartext-` existen porque varios protocolos no negocian NTLM</mark>: `LDAP`, `FTP` y `SMTP` pueden entregar la contraseña **en claro**. Si tienes esos ficheros, no hace falta crackear nada. Míralos antes que los `NTLMv2`.
- `Kerberos-AES-<IP>.txt` significa que capturaste material Kerberos, no NetNTLM — otro camino distinto ([[01 - Responder.conf - servidores, targeting y modo Kerberos]]).

Además el `Responder.conf` define tres bitácoras separadas —`SessionLog`, `PoisonersLog`, `AnalyzeLog`— que sirven para el report: la de envenenadores documenta exactamente a qué respondiste y cuándo, que es lo que te piden si el cliente pregunta por el impacto.

# Lo que no hace

- **No crackea.** Los `NetNTLMv2` van a Hashcat en modo `5600`.
- **No relayea.** Para eso es `ntlmrelayx`, y hay que **apagar** los servidores SMB y HTTP de Responder para que no le roben los puertos ([[01 - Responder.conf - servidores, targeting y modo Kerberos]]).
- **No es la única vía de conseguir que alguien se autentique.** Cuando el envenenamiento no da nada —porque LLMNR y NBT-NS están desactivados por GPO— la respuesta no es insistir: es **forzar** la autenticación de un objetivo concreto ([[22 - Coerción de autenticación]]).

> [!warning]+ En Windows, el equivalente es Inveigh
> `InveighZero` (C#) es la versión viva; la original en PowerShell está obsoleta. Misma lógica de dos mitades.

> [!info]+ Fuentes
> Opciones citadas del código de [`Responder.py`](https://github.com/lgandx/Responder/blob/master/Responder.py) y del [README](https://github.com/lgandx/Responder) del repositorio `lgandx/Responder`; rutas de log de la sección *Storage Locations* del README. Consultado el 2026-12-26. El README y la ayuda del código **no coinciden** en algunos textos: aquí se citan los del código, que es lo que ejecuta.
