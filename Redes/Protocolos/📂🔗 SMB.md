---
tags:
  - Redes
  - Protocolos
  - Windows
Descripción: "SMB de 0: protocolo cliente-servidor de ficheros/IPC, dialectos SMB1/2/3, NetBIOS vs TCP directo, IPC$ y named pipes, firma y cifrado — el sustrato de toda red Windows"
Fecha de actualización: 2026-11-28
Area: "[[Protocolos de red.base|Protocolos de red]]"
---
<mark style="background: #ADCCFFA6;">`SMB` (Server Message Block) es un protocolo cliente-servidor de capa de aplicación que regula el acceso a recursos compartidos de red</mark>: ficheros, directorios, impresoras, y —lo que más nos interesa al atacar— **comunicación entre procesos** (*IPC*, *Inter-Process Communication*). Es el pilar sobre el que Windows comparte ficheros y sobre el que Active Directory ejecuta buena parte de su administración remota. Entenderlo bien no es opcional: <mark style="background: #FFB86CA6;">la mitad de un pentest de red interna transcurre hablando SMB</mark>.

Funciona con un modelo **petición-respuesta**: el cliente abre una conexión TCP, manda una petición SMB (abre un fichero, lista un directorio, llama a una función remota) y el servidor responde. Sobre esa mecánica simple se construye todo lo demás.

# Historia y dialectos — por qué la versión lo es todo

SMB nació a mediados de los 80 (IBM/Microsoft, sobre LAN Manager y OS/2) y Microsoft lo ha mantenido **retrocompatible** durante cuarenta años: un equipo nuevo sabe hablar con uno viejo negociando el **dialecto** común más alto. Esa retrocompatibilidad es precisamente la fuente de los problemas de seguridad.

| **Dialecto**              | **Aparece en**               | **Nota de seguridad**                                                                                                                                                             |
| ------------------------- | ---------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| *SMB 1.0 / CIFS*          | Windows hasta 7/2008, legacy | <mark style="background: #FF5582A6;">Obsoleto y peligroso</mark>. Vector de `EternalBlue`/WannaCry (MS17-010). **Debe estar desactivado** (lo está por defecto desde Win10 1709). |
| *SMB 2.0 / 2.1*           | Vista/2008, 7/2008 R2        | Rediseño: de ~100 comandos a 19, *compounding* de peticiones, mejor rendimiento.                                                                                                  |
| *SMB 3.0 / 3.0.2 / 3.1.1* | Win8/2012 → Win11/2025       | Cifrado extremo a extremo (AES), *pre-authentication integrity* (3.1.1), firma más robusta.                                                                                       |

> [!important]+ CIFS no es "otra cosa", es SMB1
> Verás "CIFS" (*Common Internet File System*) usado como sinónimo de SMB. <mark style="background: #ADCCFFA6;">CIFS es en realidad el dialecto concreto de SMB1 que Microsoft publicó en los 90</mark>. Cuando un sistema o un montaje Linux (`mount -t cifs`) habla "CIFS" normalmente negocia igualmente un dialecto SMB2/3 moderno — el nombre quedó por inercia. No te confunda: <mark style="background: #FF5582A6;">SMB1 = CIFS = legacy a desactivar</mark>.

# Puertos: NetBIOS vs SMB directo

Distinguir `139` de `445` es lo primero al enumerar, porque indica la antigüedad del *stack*:

- **`UDP 137`** — *NetBIOS Name Service* (NBNS): resolución de nombres estilo "DNS de los 90" en la LAN.
- **`UDP 138`** — *NetBIOS Datagram Service*.
- **`TCP 139`** — SMB **encapsulado sobre NetBIOS over TCP/IP** (NBT). El camino antiguo.
- **`TCP 445`** — SMB **directo sobre TCP/IP**, sin la capa NetBIOS. El moderno, el que verás casi siempre.

<mark style="background: #FFB8EBA6;">NetBIOS es una API de los 80, no un protocolo de red en sí</mark>: daba a los equipos nombres de 16 caracteres y los resolvía por *broadcast*. Su servicio de nombres (NBNS), junto con **LLMNR** y **mDNS**, es la base del envenenamiento de resolución con `Responder` — un host que pregunta "¿quién es `\\FILESRV01`?" por *broadcast* acepta la primera respuesta, y el atacante responde "yo" (ver el ataque en [[05 - Ataque a SMB (RCE y movimiento lateral)]]).

# La sesión SMB paso a paso

Entender la secuencia explica dónde se ataca cada fase:

1. **Negotiate** — cliente y servidor acuerdan el dialecto más alto común. Aquí se decide si habrá firma y cifrado.
2. **Session Setup** — **autenticación**. Es el punto crítico: se usa **NTLM** o **Kerberos** (ver [[02 - NTLM por dentro]] y [[03 - Kerberos por dentro]]). Una *null session* es un Session Setup con usuario y contraseña vacíos.
3. **Tree Connect** — el cliente se conecta a un **recurso compartido** concreto (`\\host\share`). "Tree" = el árbol de ese share.
4. **Operaciones** — abrir/leer/escribir ficheros, listar directorios, o —vía `IPC$`— **llamar a funciones remotas** (MS-RPC).

# Recursos compartidos (*shares*)

Un *share* es una carpeta (o recurso) que el servidor expone por SMB. Los hay normales y **administrativos** (terminados en `$`, ocultos del *browsing*):

- **`C$`, `ADMIN$`** — la raíz del disco y `C:\Windows`, accesibles **sólo a administradores**. Son la base de la ejecución remota (`psexec` sube su binario a `ADMIN$`).
- **`IPC$`** — el share especial que no contiene ficheros: es el **transporte de los *named pipes***.
- Shares de usuario — `Finanzas`, `Perfiles`, `SYSVOL`/`NETLOGON` en un DC… donde vive el botín.

## IPC$ y named pipes: la puerta de la enumeración

Esto es lo que un junior no entiende y marca la diferencia. Un **named pipe** (*tubería con nombre*) es un canal de IPC con un nombre tipo fichero (`\pipe\samr`, `\pipe\lsarpc`). <mark style="background: #ADCCFFA6;">El share `IPC$` expone esos pipes por red, y sobre ellos viaja **MS-RPC**</mark> (*Microsoft Remote Procedure Call*): llamadas a funciones que se ejecutan en el servidor. Las interfaces RPC más jugosas:

| Pipe / Interfaz | Qué permite |
| - | - |
| `samr` (SAM Remote) | Enumerar usuarios, grupos y la política de contraseñas del dominio/host. |
| `lsarpc` (LSA) | Traducir SIDs ↔ nombres (base del *RID cycling*), políticas de seguridad. |
| `srvsvc` | Listar shares y sesiones. |
| `winreg` | Registro remoto. |
| `svcctl` (Service Control) | Crear/arrancar servicios → la base de `psexec`. |

<mark style="background: #FFB86CA6;">Una *null session* contra `IPC$` abre estos pipes sin credenciales</mark> y permite reconstruir el dominio entero. Por eso Windows moderno restringe el acceso anónimo a `IPC$`. La explotación está en [[05 - SMB|Footprinting de SMB]].

# Seguridad: firma y cifrado

Dos mecanismos que decidirán si ciertos ataques funcionan:

- **SMB Signing** — cada mensaje lleva una firma HMAC derivada de la sesión. <mark style="background: #8000E1A6;">Si la firma es **obligatoria**, un atacante no puede retransmitir (*relay*) ni manipular los mensajes en vuelo</mark>, porque no puede firmarlos sin la clave de sesión. Si **no** es obligatoria, el **NTLM relay** sobre SMB es viable. Comprobarlo (`smb2-security-mode` / `nxc smb <ip>` → `signing:True/False`) es rutina.
- **SMB Encryption** (3.x) — cifra el contenido extremo a extremo con AES-CCM/GCM. Opcional, se activa por share o servidor.

> [!warning]+ El gran cambio de 2024: firma por defecto
> Desde **Windows 11 24H2 y Server 2025**, la **firma SMB es obligatoria por defecto** para todas las conexiones salientes y entrantes (antes sólo contra DCs vía `SYSVOL`/`NETLOGON`). Esto **cierra el NTLM relay sobre SMB** en parques actualizados y recentra el *relay* hacia LDAP, HTTP (ADCS/ESC8) y otros protocolos. En redes heredadas —la mayoría— sigue abierto. Compruébalo siempre, no lo asumas.

# Samba: SMB en Linux/Unix

**Samba** es la reimplementación libre de SMB para sistemas Unix. Su configuración vive en `/etc/samba/smb.conf`, y sus malas opciones son *findings* clásicos: `guest ok = yes` (acceso invitado), `browseable = yes`, `writable = yes`, `read only = no`. También implementa un controlador de dominio compatible. Muchos NAS y *appliances* corren Samba, a veces versiones viejas con CVEs propios.

# Relevancia ofensiva

<mark style="background: #ADCCFFA6;">SMB es de los servicios más rentables de una red interna</mark>: un share mal configurado da ficheros, `IPC$` enumera el dominio sin credenciales, la firma ausente abre el *relay*, y SMB1 sin parchear da RCE preauth (EternalBlue). La enumeración vive en [[05 - SMB|Footprinting de SMB]]; la explotación en [[04 - Ataque a SMB (enumeración y acceso)]] y [[05 - Ataque a SMB (RCE y movimiento lateral)]]. Nota: **Azure Files habla SMB**, así que esto aplica también a recursos cloud ([[02 - Recursos cloud]]).

> [!info]+ Fuentes
> - Especificación oficial **[MS-SMB2]** de Microsoft (dialecto y mensajes) y **[MS-RPCE]** (RPC sobre SMB).
> - [RFC 1001/1002](https://datatracker.ietf.org/doc/html/rfc1001) — NetBIOS over TCP/IP.
> - Guía de Microsoft sobre [firma SMB requerida por defecto (24H2)](https://techcommunity.microsoft.com/t5/storage-at-microsoft/smb-signing-required-by-default-in-windows-insider/ba-p/4082194).
