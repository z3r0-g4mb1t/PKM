---
tags:
  - Bases-de-Datos
  - SQL
Descripción: "Oracle TNS de 0: el listener y su arquitectura, SID vs Service Name, multitenant CDB/PDB, cuentas de fábrica, la evolución del hash y TNS Poison"
Fecha de actualización: 2026-11-28
Nota previa:
Nota siguiente:
Area: "[[Bases de Datos.base|Bases de Datos]]"
---
---

<mark style="background: #ADCCFFA6;">`Oracle TNS` (*Transparent Network Substrate*) es el protocolo de comunicación entre las bases Oracle y sus clientes</mark>, parte de *Oracle Net Services*. Soporta cifrado, IPv6 y `SSL/TLS`, y es el estándar en entornos empresariales grandes (sanidad, finanzas, retail) — lo que lo hace un objetivo de alto valor en pentest interno.

# El listener: la puerta

- **`TCP 1521`** (también `1526`, `1522`) — el **TNS Listener**, un proceso que recibe las conexiones y las enruta a la instancia correcta.
- <mark style="background: #FFB8EBA6;">El cliente no conecta "a la base" sino **al listener**</mark>, indicándole a qué instancia quiere ir. El listener es, por tanto, el primer objetivo: si está mal configurado, se puede interrogar e incluso manipular.

# SID vs Service Name

Para conectar necesitas identificar la instancia, y hay dos formas de nombrarla:

- **`SID`** (*System Identifier*) — el nombre de una **instancia** concreta en el host.
- **`Service Name`** — un **alias lógico** que puede mapear a una o varias instancias (útil en clústeres RAC).

<mark style="background: #FF5582A6;">Sin un SID/Service Name válido no se inicia sesión</mark> — por eso el primer paso ofensivo es **adivinar el SID** (`odat sidguesser`).

# Multitenant: CDB y PDB (12c+)

Desde Oracle 12c existe la arquitectura **multitenant**, que conviene conocer para no perderse:

- **CDB** (*Container Database*) — el contenedor raíz.
- **PDB** (*Pluggable Database*) — bases "enchufables" dentro del CDB, cada una con sus esquemas. Una instalación moderna tiene un CDB con varias PDB; cada PDB es un objetivo con sus propias cuentas.

# Ficheros de configuración

- **`tnsnames.ora`** (cliente) — mapea alias a `host:puerto:SID`.
- **`listener.ora`** (servidor) — configura el listener: instancias, puertos y —crítico— si exige **contraseña de administración** del propio listener. Un listener sin contraseña de admin es manipulable en remoto.

# Cuentas por defecto

Oracle arrastra cuentas de fábrica famosas: `scott/tiger`, `system/manager`, `sys/change_on_install`, `dbsnmp/dbsnmp`, `outln/outln`. Que sigan activas es un clásico. El privilegio máximo es **`SYSDBA`** (administración total de la instancia).

# La evolución del hash (importa al crackear)

<mark style="background: #FFB86CA6;">Los hashes de Oracle han cambiado de algoritmo, y confundirlos hace fallar el crackeo</mark>:

- Hasta 10g/11g: hash **DES** case-insensitive en la columna `password` de `sys.user$`.
- **11g**: SHA-1 con salt en la columna **`spare4`** (`S:` prefijo) → `hashcat -m 112`.
- **12c+**: SHA-512 y PBKDF2 en `spare4` (`T:` prefijo).

> [!warning]+ `password` NULL no significa "sin hash"
> En 12c+ la columna `password` (DES) suele venir **NULL** porque ese algoritmo está retirado; el hash vivo está en **`spare4`**. No descartes una cuenta por tener `password` vacío.

# La debilidad del listener: TNS Poison

> [!info]+ CVE-2012-1675 (TNS Poison)
> Si el listener permite **registrar instancias en remoto** sin autenticar (config por defecto en versiones sin el parche), un atacante registra un servicio "fantasma" con el mismo nombre que uno legítimo y el listener empieza a **balancear conexiones hacia él** → MITM de sesiones Oracle. Es un fallo de diseño del registro dinámico del listener; la mitigación es `COST` (*Class of Secure Transport*) o el parche.

# Relevancia ofensiva

Un listener Oracle expuesto permite adivinar el SID, probar credenciales de fábrica, **extraer hashes** (`sys.user$`), **leer/escribir ficheros** (`UTL_FILE`) y **ejecutar comandos** (`DBMS_SCHEDULER`, `UTL_FILE`→webshell, Java) → RCE. La enumeración y explotación (con `odat`, `sqlplus`) se tratan en [[13 - Oracle TNS|Footprinting de Oracle TNS]].

> [!info]+ Fuentes
> - Documentación de *Oracle Net Services* y [CVE-2012-1675](https://nvd.nist.gov/vuln/detail/CVE-2012-1675) (TNS Poison, Joxean Koret).
