---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Post-Explotacion
Descripción: "Persistencia que no son tickets: AdminSDHolder, DSRM, custom SSP, Skeleton Key, DCShadow, golden gMSA y el BadSuccessor de dMSA (2025)"
Fecha de actualización: 2026-11-22
Nota previa: "[[60 - Diamond y Sapphire tickets]]"
Nota siguiente: "[[62 - Hardening de Active Directory]]"
Area: "[[AD Dominación de dominio.base|Dominación de dominio]]"
---
---

Más allá de los tickets, hay un catálogo de técnicas para **persistir en el directorio** tras dominar el dominio — algunas que sobreviven a la rotación de contraseñas, otras que se reinstalan solas. Son el repertorio de persistencia de un Red Team maduro y de CRTO. Cada una deja rastro específico: la detección consolidada está en [[69 - Forjado de tickets y su detección]] y [[64 - Detección y evasión en AD]].

# AdminSDHolder — persistencia que se reaplica sola

<mark style="background: #ADCCFFA6;">`AdminSDHolder` es un objeto cuya ACL se **estampa cada 60 minutos** sobre todos los grupos y cuentas protegidos</mark> (Domain Admins, Enterprise Admins, etc.) mediante el proceso `SDProp`. Si te añades un ACE de `GenericAll` sobre `AdminSDHolder`, ese permiso **se propaga automáticamente** a todas las cuentas protegidas — y si el defensor lo quita de una cuenta, SDProp te lo vuelve a poner en la siguiente pasada:

```powershell
Add-DomainObjectAcl -TargetIdentity 'CN=AdminSDHolder,CN=System,DC=inlanefreight,DC=local' -PrincipalIdentity raj -Rights All
```

<mark style="background: #FF5582A6;">Es persistencia autorreparable</mark>: mientras no limpien el propio AdminSDHolder, recuperas el control de los admins cada hora.

# DSRM — el admin local olvidado del DC

Cada DC tiene una cuenta de administrador de **Directory Services Restore Mode** (DSRM), separada del dominio. Su hash se vuelca del `SAM` local del DC, y con un cambio de registro (`DsrmAdminLogonBehavior = 2`) <mark style="background: #FFB86CA6;">esa cuenta puede usarse para logon de red contra el DC</mark> — un admin del DC que sobrevive a casi cualquier limpieza del dominio:

```powershell
# En el DC: habilitar el logon DSRM por red, luego PtH con el hash DSRM
reg add "HKLM\System\CurrentControlSet\Control\Lsa" /v DsrmAdminLogonBehavior /t REG_DWORD /d 2
```

# Custom SSP y Skeleton Key — parchear LSASS del DC

- **Custom SSP**: registrar un *Security Support Provider* malicioso (`mimikatz misc::memssp`) hace que LSASS <mark style="background: #8000E1A6;">registre en claro las credenciales de cada logon</mark> en el DC. Persistencia de captura de credenciales.
- **Skeleton Key** (`mimikatz misc::skeleton`): parchea LSASS del DC en memoria para que acepte una **contraseña maestra** para cualquier cuenta, manteniendo las contraseñas reales. Es volátil (muere al reiniciar el DC) pero potente mientras dura.

# DCShadow — modificar el directorio sin logs normales

`DCShadow` (`mimikatz lsadump::dcshadow`) **registra un DC falso** y empuja cambios vía replicación legítima (`DRSUAPI`), de modo que modificaciones como añadir `SID history` o un `primaryGroupID` privilegiado <mark style="background: #FFB8EBA6;">no generan los eventos de modificación de objeto habituales</mark> — llegan "como replicación". Persistencia sigilosa para plantar puertas traseras en el directorio.

# Golden gMSA — derivar la contraseña de una gMSA

Las `gMSA` (Group Managed Service Accounts) derivan su contraseña de la **KDS root key** del dominio. Si extraes esa clave (siendo DA), puedes **calcular offline** la contraseña de cualquier gMSA, presente o futura, con `GoldenGMSA`:

```shell-session
$ GoldenGMSA.exe compute --sid <SID de la gMSA>
```

<mark style="background: #FF5582A6;">Sobrevive a la rotación</mark>: aunque la gMSA rote su contraseña (cada 30 días), tú la recalculas desde la root key sin volver a tocar el dominio.

# BadSuccessor — abuso de dMSA (Server 2025)

La novedad de 2025 (Akamai, mayo). En bosques con un DC **Windows Server 2025** y una KDS root key generada, las `dMSA` (Delegated Managed Service Accounts) soportan "migración" desde una cuenta anterior. <mark style="background: #8000E1A6;">Escribiendo el DN de una cuenta privilegiada en `msDS-ManagedAccountPrecededByLink` de una dMSA que controlas, el KDC construye el PAC de la dMSA con los SIDs de la cuenta enlazada</mark> — heredas sus permisos. El requisito es poder **crear una dMSA en una OU** (`CreateChild` sobre una OU), un permiso a veces delegado a cuentas no-DA.

> [!warning]+ Estado del parche de BadSuccessor
> Microsoft **abordó el camino original**: un KDC parcheado valida ambos lados de la migración, así que el enlace unidireccional forjado falla. Pero **los permisos de OU que lo habilitaban siguen siendo un riesgo** y hay que auditarlos (quién puede crear dMSAs). Verifica el nivel de parche y, sobre todo, revisa `CreateChild` en las OUs — el hallazgo de permisos sobrevive al parche. Detección: `5137` (creación de dMSA), cambios en el atributo de enlace, evento `2946`.

> [!warning]+ Todo esto es de altísima detección y hay que revertirlo
> AdminSDHolder, DSRM, SSP, Skeleton Key y DCShadow son firmas conocidas que MDI y un buen SOC cazan; úsalas sabiendo el ruido que hacen y **retíralas al cerrar el engagement** (quita el ACE de AdminSDHolder, revierte el registro DSRM, etc.). La telemetría de cada una está en [[64 - Detección y evasión en AD]].
>
> Fuentes: [ADSecurity — AdminSDHolder/DSRM/DCShadow](https://adsecurity.org/?p=1906), [GoldenGMSA (Semperis)](https://github.com/Semperis/GoldenGMSA), [Akamai — BadSuccessor](https://www.akamai.com/blog/security-research/abusing-dmsa-for-privilege-escalation-in-active-directory), [mimikatz](https://github.com/gentilkiwi/mimikatz). Detección en [[69 - Forjado de tickets y su detección]].
