---
tags:
  - Active-Directory
  - Windows
  - Tipo/Introduccion
Descripción: "PowerView: el enumerador de AD en PowerShell — qué resuelve, por qué sigue siendo ubicuo pese a estar sin mantenimiento, y sus alternativas vivas en 2026"
Fecha de actualización: 2026-11-23
Nota previa: ""
Nota siguiente: "[[01 - PowerView - funciones de enumeración]]"
Area: "[[PowerView.base|PowerView]]"
---
---

<mark style="background: #ADCCFFA6;">`PowerView` es un *script* de PowerShell para enumerar y abusar de Active Directory</mark>: usuarios, grupos, ACLs, trusts, GPOs, sesiones y *shares*, todo traducido a consultas LDAP bajo el capó. Fue parte de `PowerSploit` y durante años el estándar de enumeración desde un host Windows ya comprometido. Sus funciones siguen siendo la referencia mental con la que todo el mundo describe la enumeración de AD.

# El matiz importante: está sin mantenimiento

<mark style="background: #FFB86CA6;">`PowerSploit` está **archivado** desde 2021</mark>, y el sucesor en C# (`SharpView`) tampoco se mantiene. Eso tiene dos consecuencias:

- **Firmas**: `PowerView.ps1` es de lo más señalizado por AMSI/EDR. Cargarlo tal cual salta. En Red Team se usa en memoria desde el C2 (`powerpick`/`powershell-import` con bypass de AMSI), nunca desde disco.
- No recibe funciones nuevas (p. ej. no modela las aristas de trust ni los ESC modernos).

# Qué usar hoy, según el contexto

PowerView no está "muerto" —sus consultas siguen siendo válidas— pero rara vez es la **única** opción:

| Necesidad | Alternativa viva |
| --- | --- |
| Mapear rutas a DA | <mark style="background: #FF5582A6;">BloodHound CE + SharpHound</mark> → [[BloodHound.base\|BloodHound]] |
| Enumerar desde Linux | `ldeep`, `NetExec`, `ldapsearch`, `bloodhound-python` |
| Enum nativa sin tool externa | módulo RSAT `ActiveDirectory` (`Get-ADUser`…), LDAP crudo → [[14 - Enumeración con herramientas integradas]] |
| Evadir el monitoreo LDAP | ADWS/`SOAPy` (habla por `9389`, no `389`) → [[17 - Detección y evasión de la enumeración LDAP]] |

<mark style="background: #8000E1A6;">La regla</mark>: para el **grafo** y las rutas de ataque, BloodHound; para una **consulta puntual** desde un Beacon en Windows, PowerView sigue siendo cómodo; para no dejar rastro LDAP, ADWS. El vault ya trata a `windapsearch`/PowerView como legado frente a estas en [[18 - Arsenal de enumeración LDAP]].

> [!info]+ Fuentes
> [PowerSploit/Recon (archivado)](https://github.com/PowerShellMafia/PowerSploit/tree/master/Recon), [HarmJ0y — PowerView cheat sheet](https://gist.github.com/HarmJ0y/184f9822b195c52dd50c379ed3117993). Funciones concretas en [[01 - PowerView - funciones de enumeración]].
