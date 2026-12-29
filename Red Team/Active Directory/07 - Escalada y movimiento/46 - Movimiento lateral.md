---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Post-Explotacion
Descripción: "Ejecutar en remoto con admin local sobre un host: PsExec/WMI/SMBexec/DCOM/tareas, sus logon types y huella, y el equivalente impacket ↔ Beacon"
Fecha de actualización: 2026-12-29
Nota previa: "[[45 - Acceso privilegiado]]"
Nota siguiente: "[[47 - LAPS y DPAPI de dominio]]"
Area: "[[AD Escalada y movimiento.base|Escalada y movimiento]]"
---

<mark style="background: #ADCCFFA6;">Cuando tienes **admin local** sobre un host, el movimiento lateral es ejecutar código en él como ese admin desde otro sitio</mark>. El material con el que te mueves —contraseña, hash NT ([[15 - Pass the Hash (PtH)]]) o ticket ([[16 - Pass the Ticket (PtT)]])— es lo de menos; lo que decide el resultado es **qué método de ejecución eliges**, porque cada uno deja una huella distinta y un `logon type` distinto. Elegir bien es la diferencia entre pasar inadvertido y encender el SOC.

# El toolbox de impacket (desde Linux / por SOCKS de un Beacon)

Los cinco `*exec` de impacket cubren casi todo. Todos aceptan `-hashes LM:NT` (PtH) o `-k -no-pass` (PtT/Kerberos):

| Herramienta | Mecanismo | Corre como | Huella | Disco |
| --- | --- | --- | --- | --- |
| `psexec.py` | sube binario a `ADMIN$` + crea servicio | `SYSTEM` | <mark style="background: #FF5582A6;">altísima</mark> (`7045`, fichero) | sí |
| `smbexec.py` | servicio que lanza cada comando vía `cmd` | `SYSTEM` | alta (`7045`) | no |
| `wmiexec.py` | `Win32_Process.Create` (WMI) | el **usuario** | media (`4688` `wmiprvse`) | no* |
| `atexec.py` | tarea programada (`TSCH`) | `SYSTEM` | media (`4698`) | no* |
| `dcomexec.py` | objeto DCOM (MMC20, ShellWindows…) | el usuario | baja-media | no* |

\* *salida escrita a un share temporal y leída de vuelta.* <mark style="background: #FFB86CA6;">`wmiexec` y `dcomexec` son los sigilosos: sin servicio, sin binario en disco</mark>; `psexec` es el más fiable pero el más ruidoso.

```shell-session
$ wmiexec.py -hashes :<NThash> inlanefreight.local/administrator@172.16.5.25
$ psexec.py inlanefreight.local/administrator@172.16.5.25 -k -no-pass
$ atexec.py inlanefreight.local/user:pass@172.16.5.25 'whoami'
```

> [!tip]+ `NetExec` como navaja de barrido
> `nxc smb <rango> -u admin -H <hash> --local-auth -x whoami` ejecuta sobre **toda una subred** de una vez y marca con `Pwn3d!` dónde eres admin local — ideal para localizar reutilización de credenciales antes de elegir host (ver [[27 - Password Spraying interno]]).

# Desde Windows y desde un Beacon

Nativo de Windows (living off the land): `sc.exe \\host create`, `schtasks /create /s host`, `winrs -r:host cmd`, `Invoke-Command -ComputerName host`, o `PsExec.exe` de Sysinternals. (`wmic /node:host process call create` aparece en todos los recopilatorios, pero WMIC está **eliminado** desde Windows 11 24H2 — ver [[18 - CVEs de Windows recientes]].) El mismo mecanismo de tareas programadas usado en local para escalar, con los permisos que lo hacen posible, en [[14 - Tareas programadas, autoruns y COM hijacking]].

Desde un **Beacon** de C2 el movimiento es de primera clase y en memoria (detalle del modelo en [[07 - Operar AD desde un C2]]):

```text
jump psexec64  HOST  listener      # crea servicio que arranca un Beacon nuevo (SYSTEM)
jump winrm64   HOST  listener      # vía WinRM
remote-exec wmi   HOST  comando    # ejecuta sin traer Beacon
remote-exec winrm HOST  comando
```

<mark style="background: #8000E1A6;">Los *SMB Beacons* son clave para el lateral sigiloso</mark>: el Beacon nuevo no abre salida a internet, se enlaza al padre por un **named pipe** (`link HOST`) sobre `445` — tráfico que se funde con SMB legítimo y atraviesa segmentos sin C2 directo.

## DCOM lateral

Cuando SMB está vigilado, los objetos DCOM dan ejecución por `135`+puertos dinámicos: `MMC20.Application` (`Document.ActiveView.ExecuteShellCommand`), `ShellWindows`, `ShellBrowserWindow`, `Excel.Application`. Es la vía de `dcomexec.py` y de varios *aggressor scripts*.

# Logon types: dónde quedan tus credenciales

Entender el `logon type` no es trivia — decide **si tus credenciales quedan cacheadas en LSASS del objetivo** (riesgo para ti, o botín si es la sesión de otro):

| Método | Logon type | ¿Cachea credencial en el host? |
| --- | --- | --- |
| PsExec/WMI/WinRM/`net use` | `3` (network) | **No** — por eso son seguros para ti |
| RDP | `10` (RemoteInteractive) | <mark style="background: #FF5582A6;">Sí</mark> — tu credencial queda volcable en ese host |
| Tarea programada | `4` (batch) | Sí (la de la tarea) |
| Servicio | `5` (service) | Sí (la del servicio) |

<mark style="background: #FFB86CA6;">La consecuencia doble</mark>: nunca hagas RDP con una cuenta valiosa (DA) a un host que no controlas —la dejas en su LSASS—; y a la inversa, si un admin ha hecho RDP a una máquina donde eres `SYSTEM`, su credencial está ahí para que la robes ([[09 - Ataque a LSASS]]).

## Restricted Admin: Pass-the-Hash sobre RDP

La excepción a la fila de RDP de arriba es **Restricted Admin mode**: el servidor autentica **sin que le delegues la credencial** (no queda material reutilizable en su LSASS) y, como no pide contraseña en claro, <mark style="background: #FF5582A6;">habilita Pass-the-Hash **sobre RDP**</mark> — normalmente imposible, porque RDP exige contraseña:

```shell-session
$ xfreerdp /v:172.16.5.25 /u:administrator /pth:<NThash> /restricted-admin
```
```powershell
mstsc.exe /restrictedadmin
```

Es un arma de doble filo, y por eso las fuentes se contradicen (unas dicen que "previene" PtH, otras que lo "habilita"): **son dos ángulos distintos**. Para el **defensor** evita el robo de credenciales (la sesión del admin no deja nada volcable en el destino — ese es el "previene PtH" de la tabla de Microsoft). Para el **atacante** es lo contrario a nivel de *acceso*: <mark style="background: #8000E1A6;">un hash NT robado se convierte en login RDP sin crackear nada</mark>, y de paso esquiva el MFA montado sobre el logon interactivo.

Requisitos: ser **admin local** en el destino (no basta `Remote Desktop Users`) y que el host tenga `DisableRestrictedAdmin=0` en `HKLM\SYSTEM\CurrentControlSet\Control\Lsa`. <mark style="background: #FFB86CA6;">Que esa clave aparezca o se ponga a `0` es un IoC</mark>: actores reales la habilitan ellos mismos durante la intrusión para poder PtH-ear por RDP. El `4624` tipo 10 del destino incluye el campo `Restricted Admin Mode`. La defensa que da RDP sin exposición **sin** abrir PtH es **Remote Credential Guard** (solo Kerberos, SSO del usuario local, sin PtH posible) → [[64 - Hardening de Active Directory]].

# Detección y OPSEC

> [!warning]+ Cada método tiene su alarma
> `psexec` dispara `7045` (servicio instalado) — la firma más vigilada del lateral; `smbexec` igual. `wmiexec` deja a `wmiprvse.exe` engendrando `cmd`/`powershell` (`4688`), patrón que cazan EDR y reglas Sigma. Las tareas programadas, `4698`. Prefiere **WinRM o WMI** sobre PsExec, reutiliza *named pipes* con nombres creíbles, y mueve sobre hosts donde ya hay actividad legítima. El perfil de ruido completo y los *honeytokens* están en [[73 - Movimiento lateral, ejecución y deception]]; cuando el salto cruza redes, entra el pivoting (`07 - Pivoting y túneles`), y el gotcha de credenciales que no viajan, en [[48 - El problema Double Hop de Kerberos]].

> [!info]+ Fuentes
> [Impacket examples](https://github.com/fortra/impacket/tree/master/examples), [MITRE ATT&CK — Remote Services (T1021)](https://attack.mitre.org/techniques/T1021/), [Microsoft — Logon types (eventos 4624)](https://learn.microsoft.com/en-us/windows-server/identity/securing-privileged-access/reference-tools-logon-types). El material con el que te mueves se obtiene en [[15 - Pass the Hash (PtH)]] / [[16 - Pass the Ticket (PtT)]].

> [!info]+ El procedimiento completo
> El criterio de elección entre estas herramientas, y qué logon type deja tu credencial volcable, está en [[50b - Playbook de escalada y movimiento lateral]].
