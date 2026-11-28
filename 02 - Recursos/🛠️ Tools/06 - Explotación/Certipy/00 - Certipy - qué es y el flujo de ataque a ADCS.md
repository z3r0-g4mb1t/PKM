---
tags:
  - Active-Directory
  - Linux
  - Tipo/Introduccion
Descripción: "Certipy: la navaja de AD CS (ly4k) — qué es, el flujo enumerar→pedir→abusar→autenticar, y cómo v5 cubre ESC1-ESC16"
Fecha de actualización: 2026-11-23
Nota previa: ""
Nota siguiente: "[[01 - Certipy - find y explotación de los ESC]]"
Area: "[[Certipy.base|Certipy]]"
---
---

<mark style="background: #ADCCFFA6;">`Certipy` (Oliver Lyak, `ly4k/Certipy`) es la herramienta de referencia para atacar AD CS desde Linux</mark>: enumera las configuraciones vulnerables, pide certificados, los abusa y los convierte en TGT y NT hash — todo el ciclo de los `ESC` en un solo binario. Es a ADCS lo que impacket es a SMB/Kerberos. Se instala con `pip install certipy-ad` y su equivalente Windows en C# es `Certify`/`Certify 2.0` (GhostPack).

# El flujo, siempre el mismo

Casi todos los ESC siguen el mismo recorrido de cuatro pasos, y Certipy tiene un subcomando para cada uno:

```mermaid
flowchart LR
    F["find<br/>¿qué es vulnerable?"] --> R["req<br/>pide el certificado"]
    R --> A["auth<br/>cert → TGT + NT hash"]
    A --> U["usa el TGT/hash<br/>DCSync, PtH, PtT"]
```

<mark style="background: #FFB86CA6;">La clave de por qué esto escala a Domain Admin</mark>: si en `req` puedes influir en **a nombre de quién** sale el certificado (un SAN/UPN de `administrator`), `auth` te da un TGT de `administrator` vía `PKINIT`, y de ahí su NT hash (truco *UnPAC-the-hash*) — sin conocer ninguna contraseña. El fundamento está en [[37 - Primer de ADCS]] y el canje del cert en [[15 - Pass the Certificate]].

# Qué cubre la v5

<mark style="background: #8000E1A6;">Certipy v5 (2025) cubre `ESC1`-`ESC16`</mark>, incluidos los modernos que nacen para esquivar el *strong certificate mapping* de 2025: `ESC9` (sin extensión de seguridad), `ESC13` (grupos vía OID de política de emisión), `ESC15` (EKU arbitrario en v1) y `ESC16` (la CA excluye el SID de **todos** los certificados). Eso lo mantiene vigente contra el endurecimiento de `KB5014754`, que mató el mapeo débil por defecto pero no el abuso de plantillas/CA.

> [!warning]+ Certipy es ruidoso por diseño
> `find` hace una enumeración LDAP amplia del contenedor de PKI; `req`/`auth` dejan eventos de emisión (`4886`/`4887`) y un logon `PKINIT`. En Red Team se dirige a la plantilla ya identificada, no se barre. La detección completa está en [[42 - Persistencia por ADCS y detección]].
>
> Fuentes: [ly4k/Certipy](https://github.com/ly4k/Certipy) y su [wiki](https://github.com/ly4k/Certipy/wiki); anuncio de v5/ESC16 en [la discusión #270](https://github.com/ly4k/Certipy/discussions/270). Comandos en [[01 - Certipy - find y explotación de los ESC]].
