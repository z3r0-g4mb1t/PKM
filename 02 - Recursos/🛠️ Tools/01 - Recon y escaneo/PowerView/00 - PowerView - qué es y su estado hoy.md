---
tags:
  - Active-Directory
  - Windows
  - Tipo/Introduccion
Descripción: "PowerView: el enumerador de AD en PowerShell — qué resuelve, por qué sigue siendo ubicuo pese a estar sin mantenimiento, y sus alternativas vivas en 2026"
Fecha de actualización: 2026-12-26
Nota previa: ""
Nota siguiente: "[[01 - PowerView - funciones de enumeración]]"
Area: "[[PowerView.base|PowerView]]"
---

<mark style="background: #ADCCFFA6;">`PowerView` es un *script* de PowerShell para enumerar y abusar de Active Directory</mark>: usuarios, grupos, ACLs, trusts, GPOs, sesiones y *shares*, todo traducido a consultas LDAP bajo el capó. Fue parte de `PowerSploit` y durante años el estándar de enumeración desde un host Windows ya comprometido. Sus funciones siguen siendo la referencia mental con la que todo el mundo describe la enumeración de AD.

# El matiz importante: está sin mantenimiento

<mark style="background: #FFB86CA6;">`PowerSploit` fue **archivado el 21 de enero de 2021**</mark> — el banner del repositorio dice «this repository was archived by the owner on Jan 21, 2021. It is now read-only», y el propio README encabeza con «**this project is no longer supported**». El sucesor en C# (`SharpView`) tampoco se mantiene, y <mark style="background: #FFB8EBA6;">PowerSploit **no nombra ningún sucesor**</mark>: lo que hay son reimplementaciones de terceros, no un relevo oficial. Eso tiene dos consecuencias:

- **Firmas**: `PowerView.ps1` es de lo más señalizado por AMSI/EDR. Cargarlo tal cual salta. En Red Team se usa en memoria desde el C2 (`powerpick`/`powershell-import` con bypass de AMSI), nunca desde disco.
- No recibe funciones nuevas (p. ej. no modela las aristas de trust ni los ESC modernos).

# Qué usar hoy, según el contexto

PowerView no está "muerto" —sus consultas siguen siendo válidas— pero rara vez es la **única** opción:

| Necesidad | Alternativa viva |
| --- | --- |
| Mapear rutas a DA | <mark style="background: #FF5582A6;">BloodHound CE + SharpHound</mark> → [[BloodHound.base\|BloodHound]] |
| Enumerar desde Linux | `ldeep`, `NetExec`, `ldapsearch`, `bloodhound-python` |
| Las **mismas funciones** desde Linux | <mark style="background: #FF5582A6;">`powerview.py`</mark> — abajo el detalle |
| Enum nativa sin tool externa | módulo RSAT `ActiveDirectory` (`Get-ADUser`…), LDAP crudo → [[16 - Enumeración con herramientas integradas]] |
| Evadir el monitoreo LDAP | ADWS/`SOAPy` (habla por `9389`, no `389`) → [[19 - Detección y evasión de la enumeración LDAP]] |

<mark style="background: #8000E1A6;">La regla</mark>: para el **grafo** y las rutas de ataque, BloodHound; para una **consulta puntual** desde un Beacon en Windows, PowerView sigue siendo cómodo; para no dejar rastro LDAP, ADWS. El vault ya trata a `windapsearch`/PowerView como legado frente a estas en [[20 - Arsenal de enumeración LDAP]].


> [!important]+ `powerview.py`: lo más parecido a un relevo, con sus matices
> Si te sabes los nombres de las funciones de PowerView, esta es la vía con menos fricción desde Linux. Su README se describe como «an alternative for the awesome original PowerView.ps1 script» y, sobre el alcance, dice: «most of the modules used in PowerView are available here (**some of the flags are changed**)».
>
> Lleva los nombres que ya conoces —`Get-DomainUser`, `Get-DomainObjectAcl` (alias `Get-ObjectAcl`), `Find-InterestingDomainAcl` (alias `Invoke-ACLScanner`), `Get-DomainTrustMapping`, `Get-DomainRBCD`, `Get-NetSession`, `Find-LocalAdminAccess`— y añade cosas que el original nunca tuvo: `Invoke-Kerberoast`, `Invoke-ASREPRoast`, `Invoke-PrinterBug`, `Invoke-DFSCoerce`, `Set-ShadowCredential`, salida en `-Json`/`-TableView`, logging a una carpeta `.powerview` y una sección de detección de vulnerabilidades con IDs propios. El badge de versión marca `2026.2.2` — <mark style="background: #8000E1A6;">es decir, está vivo</mark>, al contrario que todo lo demás de esta familia.
>
> Dos salvedades honestas. La primera, del propio README: «some of the kerberos functions are **still not functioning well** just yet». La segunda es de método: la paridad con `PowerView.ps1` **no está verificada** —el README no la reclama y nadie la ha comprobado función por función—, así que si dependes de una consulta concreta, confírmala en el entorno antes de darla por equivalente.

> [!info]+ Fuentes
> [PowerSploit/Recon (archivado)](https://github.com/PowerShellMafia/PowerSploit/tree/master/Recon), [HarmJ0y — PowerView cheat sheet](https://gist.github.com/HarmJ0y/184f9822b195c52dd50c379ed3117993), [aniqfakhrul/powerview.py](https://github.com/aniqfakhrul/powerview.py). Fecha de archivado, el aviso «no longer supported» y la ausencia de sucesor oficial, comprobados en el repositorio de PowerSploit el 2026-12-26. Funciones concretas en [[01 - PowerView - funciones de enumeración]].
