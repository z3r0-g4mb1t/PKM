---
tags:
  - Active-Directory
  - Windows
  - Tipo/Introduccion
Descripción: "Mimikatz: qué es, sus módulos, los privilegios que exige cada uno, y por qué hoy casi nunca se corre tal cual (Credential Guard, PPL, EDR) sino troceado"
Fecha de actualización: 2026-11-23
Nota previa: ""
Nota siguiente: "[[01 - Módulos clave de Mimikatz]]"
Area: "[[Mimikatz.base|Mimikatz]]"
---
---

<mark style="background: #ADCCFFA6;">`Mimikatz` (Benjamin Delpy, `gentilkiwi`) es la herramienta canónica de robo y abuso de credenciales en Windows</mark>: extrae secretos de la memoria de `LSASS`, hace DCSync, forja tickets, descifra DPAPI y manipula tokens. Lleva más de una década definiendo la ofensiva de credenciales en AD — tanto que media telemetría defensiva existe para cazarlo.

# Los módulos, de un vistazo

Mimikatz se organiza en módulos `módulo::comando`:

| Módulo | Qué hace | Privilegio |
| --- | --- | --- |
| `sekurlsa` | lee secretos de la memoria de LSASS (hashes, claves AES, tickets, plaintext) | **SYSTEM / debug** |
| `lsadump` | DCSync, SAM, LSA secrets, backup key de DPAPI, claves de trust | admin local **o** derechos de replicación |
| `kerberos` | forjar (`golden`/`silver`) e inyectar (`ptt`) tickets | según el comando |
| `dpapi` | descifrar masterkeys, credenciales, cookies, vaults | el del material a descifrar |
| `crypto` / `vault` / `token` / `privilege` | certificados, Credential Vault, robo de token, habilitar `SeDebug` | varios |

# Por qué hoy casi nunca se corre "tal cual"

<mark style="background: #FF5582A6;">`mimikatz.exe` en disco es detección instantánea</mark>: es de los binarios más firmados del mundo. Y el objetivo que más se ataca —la memoria de LSASS— está protegido en el Windows moderno:

- **Credential Guard** (por defecto en Win11 Enterprise 22H2+) aísla los secretos en VSM → `sekurlsa::logonpasswords` ya **no** da contraseñas en claro (pero sí claves AES/NTLM de sesiones no protegidas).
- **LSA Protection (PPL)** impide abrir `lsass` aunque seas SYSTEM, salvo que lo desactives con un driver.
- El **EDR** engancha `OpenProcess`/`MiniDumpWriteDump` contra `lsass` y alerta.

<mark style="background: #FFB86CA6;">La práctica moderna es trocear el trabajo</mark>: volcar LSASS de forma sigilosa (`nanodump`, un BOF que evita la API ruidosa) y **parsear el minidump offline** con `pypykatz` en tu máquina; o usar reimplementaciones en C#/BOF (`SharpKatz`, `sharpsecdump`) desde el C2. `Invoke-Mimikatz` (PowerShell) está muerto por firmas. Qué comando hace qué sigue siendo esta nota; *cómo* ejecutarlo sin arder es [[70 - OPSEC de credential access]] y [[05 - Operar AD desde un C2]].

> [!warning]+ Dónde encaja en el vault
> DCSync → [[31 - DCSync]]; robo de credenciales de LSASS y PtH → [[01 - Dónde viven las credenciales en Windows]]; golden ticket → [[58 - Golden ticket]]; backup key de DPAPI de dominio → [[45 - LAPS y DPAPI de dominio]].
>
> Fuentes: [gentilkiwi/mimikatz](https://github.com/gentilkiwi/mimikatz), [adsecurity.org — Unofficial Mimikatz Guide](https://adsecurity.org/?page_id=1821). Comandos en [[01 - Módulos clave de Mimikatz]].
