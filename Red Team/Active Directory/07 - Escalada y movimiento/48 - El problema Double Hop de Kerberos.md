---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Post-Explotacion
Descripción: "Por qué tus credenciales no llegan al segundo salto, cómo diagnosticarlo con klist en diez segundos y las cuatro salidas, ordenadas por coste de OPSEC"
Fecha de actualización: 2026-12-26
Nota previa: "[[47 - LAPS y DPAPI de dominio]]"
Nota siguiente: "[[49 - Vulnerabilidades bleeding-edge]]"
Area: "[[AD Escalada y movimiento.base|Escalada y movimiento]]"
---

<mark style="background: #ADCCFFA6;">El *double hop* es que tus credenciales no viajan al segundo salto</mark>. Entras por WinRM a `HOST-A` con usuario y contraseña; desde ahí intentas alcanzar `HOST-B` —un *share*, otro WinRM, el DC— y recibes *Access Denied* aunque las credenciales sean perfectamente válidas. <mark style="background: #FFB86CA6;">No es un problema de permisos, y perder media hora revisando ACLs es el error clásico</mark>.

# Por qué pasa, con precisión

WinRM autentica mediante un **network logon** (tipo `3`). La propiedad que define ese tipo de inicio de sesión es que <mark style="background: #FFB8EBA6;">el host de destino comprueba tu identidad pero no recibe material de credencial reutilizable</mark>: ni contraseña en claro, ni un TGT. Recibe la prueba de que eres quien dices, y nada con lo que volver a presentarse ante un tercero.

La formulación precisa importa porque explica cuál es la solución: **el problema no es que falte tu contraseña, es que falta un TGT en la sesión**. Un TGT es la credencial reutilizable de Kerberos —es lo que se canjea por tickets de servicio hacia cualquier recurso ([[04 - Kerberos por dentro]])—, y el network logon no deja ninguno. Por eso el primer salto funciona y el segundo no tiene nada que ofrecer.

<mark style="background: #8000E1A6;">Y por eso tampoco es un problema exclusivo de WinRM</mark>: aparece con cualquier cosa que produzca un network logon. `psexec`, una tarea programada que corre bajo tu contexto, un servicio, o un `Invoke-Command` anidado. Si la autenticación fue de red, el salto siguiente se queda en seco.

# Diagnosticarlo en diez segundos

Esta es la comprobación que casi ningún material enseña y la que te ahorra la media hora:

```powershell
PS C:\> klist
```

<mark style="background: #FF5582A6;">Si en la sesión remota ves un ticket de servicio para el host actual pero **ningún TGT** (`krbtgt/DOMINIO`), es double hop confirmado</mark>, no un problema de permisos. Con un TGT presente y aun así *Access Denied*, entonces sí: mira los permisos, porque la credencial está y la están rechazando.

```powershell
PS C:\> whoami /groups
```

El segundo diagnóstico, complementario: en un network logon tu token puede carecer de grupos que sí tienes —caso típico de un token filtrado por UAC remoto— y eso se parece mucho al double hop sin serlo.

# Las cuatro salidas, por coste de OPSEC

| Salida | Cómo | Coste |
| --- | --- | --- |
| **Inyectar un TGT** | `Rubeus asktgt` + `ptt`, o pass-the-ticket | <mark style="background: #8000E1A6;">El más limpio</mark> |
| **Credenciales explícitas** | `-Credential $cred` en cada comando | Bajo, pero tedioso |
| **Registrar un `PSSessionConfiguration`** | `-RunAsCredential` en el endpoint | Medio: modifica el host |
| **CredSSP** | `-Authentication CredSSP` | <mark style="background: #FF5582A6;">Alto. Casi nunca</mark> |

**Inyectar un TGT** es la vía correcta y la razón es exactamente la del apartado anterior: pones en la sesión la credencial reutilizable que faltaba. Con la contraseña o el hash pides un TGT y lo cargas en memoria ([[16 - Pass the Ticket (PtT)]]); a partir de ahí Kerberos resuelve el segundo salto solo, sin cachear nada en disco ni tocar la configuración del host.

```powershell
PS C:\> .\Rubeus.exe asktgt /user:forend /rc4:<hash> /domain:inlanefreight.local /ptt
PS C:\> klist          # ahora sí hay TGT
PS C:\> ls \\HOST-B\C$ # y ahora sí funciona
```

**Credenciales explícitas** funcionan porque `-Credential` crea una sesión de inicio nueva con el material dentro, así que el salto tiene algo que presentar. El problema no es técnico sino de ergonomía: hay que pasarlo a *cada* comando, y en cuanto encadenas herramientas que no aceptan `-Credential` te quedas igual.

> [!danger]+ CredSSP: la solución que te cuesta la operación
> `CredSSP` resuelve el double hop **delegando tu contraseña en claro a HOST-A**. Eso es exactamente lo que suena: <mark style="background: #FF5582A6;">tu credencial queda recuperable en LSASS de un host que no controlas</mark>, extraíble con `sekurlsa::logonpasswords` por cualquiera que ya esté ahí — incluido el equipo azul, que tendrá tu contraseña de pentest en claro, y cualquier otro atacante.
>
> Está desactivado por defecto por este motivo, y habilitarlo requiere tocar el host (una modificación que queda registrada y que tendrías que revertir). En un engagement con componente de evasión, no. Si lo usas por necesidad, dilo en el informe y asume que esa credencial está quemada.

> [!important]+ El atajo que a veces lo evita del todo
> Si autenticas el primer salto **ya con Kerberos y un ticket tuyo** en lugar de con usuario y contraseña, el double hop puede no llegar a aparecer: desde Linux, `evil-winrm` con un `ccache` (`KRB5CCNAME=... evil-winrm -r DOMINIO.LOCAL`) o `impacket` con `-k`. <mark style="background: #FFB8EBA6;">No es magia, es el mismo principio</mark>: entras con un TGT, y ese TGT está donde hace falta desde el primer momento. Si vas a tener que saltar dos veces, plantear el acceso así desde el principio ahorra el problema entero.

# Desde un C2

Desde un **Beacon** el double hop es idéntico y se resuelve igual, pero en memoria: inyectas un TGT en la sesión (`Rubeus ptt` por `execute-assembly`, o la primitiva nativa del C2) o usas `make_token`/`pth` con el material de la cuenta ([[07 - Operar AD desde un C2]]). El network logon de un Beacon tiene exactamente el mismo límite que el de WinRM — lo que cambia es que ahí no tienes una consola interactiva donde teclear `-Credential` cómodamente, así que la vía del TGT deja de ser la elegante y pasa a ser la única práctica.

> [!info]+ Te lo vas a encontrar constantemente
> En cuanto uses `evil-winrm` o `Enter-PSSession` y trates de ir más allá del host de entrada. La regla operativa: **si un comando "debería funcionar" y da *Access Denied* desde una sesión remota, lanza `klist` antes de tocar nada más**. Cuando el salto es además entre segmentos distintos, se suma el pivoting (`Pentesting/07 - Pivoting y túneles`) — son problemas independientes y conviene no confundirlos: el double hop es de credenciales, el pivoting de rutas.
