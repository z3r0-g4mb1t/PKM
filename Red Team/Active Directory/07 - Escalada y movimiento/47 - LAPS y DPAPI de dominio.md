---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Post-Explotacion
Descripción: "Leer contraseñas de admin local en AD (LAPS v1/v2) y recuperar la clave de respaldo DPAPI del dominio para descifrar los secretos de cualquier usuario"
Fecha de actualización: 2026-11-23
Nota previa: "[[46 - Movimiento lateral]]"
Nota siguiente: "[[48 - El problema Double Hop de Kerberos]]"
Area: "[[AD Escalada y movimiento.base|Escalada y movimiento]]"
---

Dos técnicas de *credential access* que viven **dentro de AD** y alimentan el movimiento lateral: leer la contraseña de admin local que LAPS guarda en el directorio, y recuperar la clave con la que el dominio puede descifrar los secretos DPAPI de cualquier usuario. Las dos convierten un privilegio de lectura o de Domain Admin en un botín de credenciales enorme.

> [!tip]+ El mapa de almacenes
> El directorio como almacén de credenciales, junto a gMSA y al historial de contraseñas: [[Dónde viven las credenciales - el mapa.excalidraw|ver el lienzo]].

# LAPS — la contraseña de admin local está en AD

<mark style="background: #ADCCFFA6;">`LAPS` aleatoriza la contraseña del administrador local de cada máquina y la guarda en el objeto `computer` del DC</mark>, rotándola periódicamente. Resuelve la reutilización de contraseñas locales (el clásico *pass-the-hash* del admin local clonado), pero <mark style="background: #FFB86CA6;">traslada el problema a quién puede **leer** ese atributo</mark> — y ese ACL suele estar mal puesto.

Hay dos generaciones, y confundirlas te hace perder el tiro:

| | Legacy LAPS | Windows LAPS (2023+) |
| --- | --- | --- |
| Atributo | `ms-Mcs-AdmPwd` (texto claro, confidencial) | `msLAPS-Password` / `msLAPS-EncryptedPassword` |
| Cifrado | ninguno | `MS-GKDI` (DPAPI-NG) hacia un principal autorizado |
| Caducidad | `ms-Mcs-AdmPwdExpirationTime` | en el JSON descifrado |
| Extra | — | `msLAPS-EncryptedDSRMPassword` (gestiona el DSRM → [[63 - Persistencia de directorio]]) |

**Encontrar quién puede leerlo** es el paso real: en BloodHound es la arista `ReadLAPSPassword`; en crudo, el ACL de lectura sobre el atributo en el objeto equipo. Si controlas un principal con ese derecho:

```shell-session
$ nxc ldap 172.16.5.5 -u user -p pass -M laps              # legacy y v2
$ nxc smb 172.16.5.5 -u user -p pass --laps                # usa LAPS para autenticarse
$ python3 pyLAPS.py --action get -d inlanefreight.local -u user -p pass
```

```powershell
Get-LAPSADPassword -Identity SRV01 -AsPlainText     # RSAT (Windows LAPS)
Get-DomainObject SRV01 -Properties ms-Mcs-AdmPwd     # PowerView (legacy)
```

> [!important]+ El cifrado de Windows LAPS v2 usa la misma raíz que gMSA
> `msLAPS-EncryptedPassword` se descifra con la clave de grupo `MS-GKDI` — la **misma KDS root key** que protege las gMSA. Por defecto el descifrador autorizado es *Domain Admins*. <mark style="background: #8000E1A6;">Con la KDS root key (que un DA puede derivar) se descifra LAPS v2 **offline y para siempre**</mark>, igual que el golden gMSA — ambos en [[63 - Persistencia de directorio]]. El contenido descifrado es un JSON `{n: cuenta, t: timestamp, p: contraseña}`.

Una sola contraseña LAPS legible = admin local en ese host = [[46 - Movimiento lateral|movimiento lateral]] inmediato.

# DPAPI — y la clave de respaldo del dominio

`DPAPI` (Data Protection API) es lo que Windows usa para cifrar secretos de usuario: credenciales guardadas del navegador, RDP, Wi-Fi, *vaults*, contraseñas de tareas programadas. Cada secreto se cifra con una **masterkey** derivada de la contraseña del usuario. Localmente la descifras si tienes su contraseña/hash o eres `SYSTEM` en su equipo ([[10 - Ataque a Credential Manager y DPAPI]]).

El ángulo de dominio es lo potente. <mark style="background: #ADCCFFA6;">Microsoft diseñó DPAPI para que el dominio **siempre** pueda recuperar las masterkeys: existe una clave de respaldo (DPAPI *domain backup key*) guardada en los DCs</mark>. Con Domain Admin la extraes **una sola vez**:

```shell-session
# Mimikatz (en el DC o con DA)
lsadump::backupkeys /system:dc01.inlanefreight.local /export

# Impacket / SharpDPAPI
$ dpapi.py backupkeys -t inlanefreight.local/dadmin:pass@dc01 --export
```

<mark style="background: #FFB86CA6;">Con esa clave descifras las masterkeys —y por tanto los secretos DPAPI— de **cualquier usuario del dominio, offline y sin su contraseña**</mark>. Sobrevive a cambios de contraseña (la backup key casi nunca rota), así que es a la vez cosecha masiva de credenciales y persistencia silenciosa:

```shell-session
$ dpapi.py masterkey -file <masterkey> -pvk key.pvk
$ SharpDPAPI.exe credentials /pvk:key.pvk    # descifra todas las credenciales guardadas
```


> [!info]+ La misma clave, vista desde el host
> La mecánica de DPAPI por dentro —la cadena secreto → *masterkey* → hash del usuario, y por qué la clave de respaldo del dominio la rompe de forma permanente e irreversible— está en [[21 - Robo de credenciales avanzado]], junto con lo que cambió en los navegadores con *App-Bound Encryption*. Y el modelo de tokens, SID e integridad del que todo esto depende, en [[01 - El modelo de seguridad de Windows - SID, tokens e integridad]].

# Detección y OPSEC

> [!warning]+ Qué deja cada técnica
> La **lectura de LAPS** es un acceso LDAP al atributo confidencial; si el DC audita el objeto (SACL sobre `ms-Mcs-AdmPwd`/`msLAPS-*`) genera `4662`, y MDI tiene detección específica de lectura masiva de LAPS. La **extracción de la backup key** toca el DC por `LSARPC`/`DRSUAPI` con privilegio alto — ruidosa, hazla una vez y trabaja offline. No barras todos los equipos pidiendo LAPS: lee solo el del host que vas a tomar. Telemetría en [[66 - Detección y evasión en AD]].

> [!info]+ Fuentes
> [xpnsec — Windows LAPS v2 internals](https://blog.xpnsec.com/LAPSv2-Internals/), [Microsoft — Windows LAPS technical reference](https://learn.microsoft.com/en-us/windows-server/identity/laps/laps-technical-reference), [harmj0y — SharpDPAPI](https://github.com/GhostPack/SharpDPAPI), [harmj0y — Operational guidance for offensive DPAPI](https://posts.specterops.io/operational-guidance-for-offensive-user-dpapi-abuse-1fb7fac8b107). El DPAPI local, en [[10 - Ataque a Credential Manager y DPAPI]]; la persistencia por KDS root key, en [[63 - Persistencia de directorio]].
