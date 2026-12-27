---
tags:
  - Active-Directory
  - Pentesting/Enumeracion
  - Tipo/Introduccion
Descripción: "Qué es NetExec, por qué sustituyó a CrackMapExec y la gramática protocolo → objetivo → credencial → acción que explica todas sus invocaciones"
Fecha de actualización: 2026-12-26
Nota previa: ""
Nota siguiente: "[[01 - Enumeración con NetExec]]"
Area: "[[NetExec.base|NetExec]]"
---

<mark style="background: #ADCCFFA6;">NetExec (`nxc`) es una navaja multiprotocolo para hablar con hosts Windows en masa</mark>: autentica, enumera, vuelca credenciales y ejecuta comandos sobre SMB, LDAP, WinRM, MSSQL, RDP, SSH, FTP, NFS y VNC, contra un host o contra un `/16`. Es la primera herramienta que se lanza tras conseguir cualquier credencial de dominio y, en la práctica, la que más veces responde la pregunta «¿y ahora qué?».

Es el **fork mantenido de `CrackMapExec`**, abandonado en 2023. Misma sintaxis, más protocolos y los bugs corregidos. Cualquier material que diga `crackmapexec` o `cme` está desactualizado: el binario es `nxc`.

# La gramática

Todas sus invocaciones son la misma frase con cuatro partes. Entenderla es entender la herramienta entera:

```shell-session
$ nxc <protocolo> <objetivo> <credencial> <acción>
```

| Parte | Qué es | Ejemplos |
| --- | --- | --- |
| **protocolo** | Qué puerto/servicio se habla | `smb` `ldap` `winrm` `mssql` `rdp` `ssh` |
| **objetivo** | IP, rango CIDR, hostname o fichero | `10.0.0.5` `10.0.0.0/24` `hosts.txt` |
| **credencial** | Con qué te autenticas | `-u user -p pass` · `-u user -H hash` · `-u '' -p ''` |
| **acción** | Qué pides | `--users` `--shares` `-x whoami` `--sam` `-M <módulo>` |

<mark style="background: #FFB8EBA6;">Sin acción, `nxc` solo autentica y reporta</mark> — y eso ya es la acción más útil que tiene, porque te dice contra qué hosts valen esas credenciales.

# Cómo se lee la salida

```text
SMB  172.16.5.5   445  DC01  [*] Windows Server 2022 Build 20348 x64 (name:DC01) (domain:inlanefreight.local) (signing:True) (SMBv1:False)
SMB  172.16.5.5   445  DC01  [+] inlanefreight.local\forend:Klmcargo2
SMB  172.16.5.25  445  MS01  [+] inlanefreight.local\forend:Klmcargo2 (Pwn3d!)
```

Tres marcas que significan cosas distintas:

- `[*]` — información del host, **sin** autenticar. De aquí salen `signing:` y `SMBv1:`, que deciden los objetivos de [[23 - NTLM Relay|relay]].
- `[+]` — la credencial **es válida** en ese host.
- `[-]` — rechazada. Mira el motivo: `STATUS_LOGON_FAILURE` es contraseña mala; `STATUS_ACCOUNT_LOCKED_OUT` significa que ya has hecho daño.

> [!important]+ `(Pwn3d!)` no significa lo mismo en cada protocolo
> La documentación lo deja claro y casi todo el material lo simplifica mal: `(Pwn3d!)` marca que la credencial **consigue ejecución de código** en ese servicio, y eso se traduce distinto según el protocolo. Para **SMB**, «your compromised users are most likely in the (local) administrators group». Para **LDAP**, la propia tabla de NetExec lo describe como *path to domain admin*: <mark style="background: #FF5582A6;">un `(Pwn3d!)` sobre LDAP **no** es admin local, es que tienes una vía hacia DA</mark>. Para **WinRM** es ejecución de código, y para **SSH**, `root`. Leer un `(Pwn3d!)` de LDAP como «soy admin de ese host» es un error de interpretación que cuesta tiempo.

# Formas de autenticarse

```shell-session
$ nxc smb 172.16.5.0/23 -u forend -p 'Klmcargo2'              # contraseña
$ nxc smb 172.16.5.0/23 -u forend -H 'NTHASH'                 # Pass-the-Hash
$ nxc smb 172.16.5.0/23 -u forend -H 'LM:NT'                  # el par completo
$ nxc smb 172.16.5.5 -u '' -p '' --local-auth                 # sesión nula
$ export KRB5CCNAME=/tmp/forend.ccache
$ nxc ldap dc01.inlanefreight.local -u forend -k --use-kcache # ticket Kerberos
$ nxc ldap poudlard.wizard -k --kdcHost dc01.poudlard.wizard  # KDC explícito
```

<mark style="background: #FFB86CA6;">`-H` es Pass-the-Hash de primera clase</mark>: nunca necesitas la contraseña si tienes el hash NT. Y `--local-auth` cambia el ámbito del login de "dominio" a "cuenta local de esa máquina" — imprescindible cuando usas credenciales sacadas de la SAM de un host para probarlas contra sus vecinos.

> [!warning]+ `--local-auth` contra un rango es un barrido de reutilización
> Es su uso más potente y el más ruidoso: `nxc smb 172.16.5.0/23 -u administrator -H <hash> --local-auth` responde en una línea si la contraseña del administrador local está reutilizada en todo el parque. Si LAPS está desplegado, la respuesta será `[-]` en todas menos una ([[10 - Enumeración de controles de seguridad]]).

# Dónde guarda las cosas

NetExec escribe sus credenciales y hosts en una base de datos por *workspace*, en `~/.nxc/workspaces`, consultable con el comando `nxcdb` ([[04 - Módulos y la base de datos de NetExec]]). Es la diferencia entre tener notas sueltas y tener un inventario consultable del engagement.

> [!info]+ Fuentes
> Gramática, formas de autenticación y semántica de `(Pwn3d!)` citadas de la [wiki oficial de NetExec](https://www.netexec.wiki/) (páginas *Using Credentials*, *Execute Remote Command*, *Database General Usage*), consultada el 2026-12-26. Repositorio: [Pennyw0rth/NetExec](https://github.com/Pennyw0rth/NetExec).
