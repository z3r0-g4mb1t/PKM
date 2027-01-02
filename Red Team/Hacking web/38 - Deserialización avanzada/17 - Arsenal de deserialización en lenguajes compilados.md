---
tags:
  - Web/Red-Team
  - Deserializacion
  - Tipo/Arsenal
Descripción: "El set específico de Java y .NET: generadores de cadenas, decompiladores, recuperación de machineKey y servidores JNDI maliciosos, con su estado de mantenimiento en 2026"
Fecha de actualización: 2026-12-03
Nota previa: "[[16 - Detección y evasión en deserialización de lenguajes compilados]]"
Nota siguiente: "[[18 - Playbook de deserialización avanzada]]"
Area: "[[Deserialización avanzada.base|Deserialización avanzada]]"
---

El catálogo general de deserialización (PHP, Python, Java, .NET y detección en Burp) ya vive en [[14 - Arsenal de herramientas de deserialización|el arsenal de `36`]]. Esta nota no lo repite: añade lo **específico de lenguajes compilados** que el flujo Java/.NET necesita y que en el otro arsenal solo se nombra — decompiladores, recuperación de claves y servidores maliciosos.

# Generar cadenas

| Herramienta | Lenguaje | Estado 2026 |
| --- | --- | --- |
| **`ysoserial`** (frohoff) | Java | Vivo pero casi congelado; **compilar desde `master`** o usar forks (`su18`) para cadenas nuevas |
| **`ysoserial.net`** (pwntester) | .NET | `master` activo; última release **v1.36 (2023)** → **compilar desde `master`** |
| **`marshalsec`** (mbechler) | Java (JNDI/JSON/YAML) | Levanta servidores **LDAP/RMI** maliciosos; imprescindible para JNDI (ver [[05 - JNDI injection y la familia Log4Shell]]) |

# Enumerar y detectar

| Herramienta | Función | Estado |
| --- | --- | --- |
| **GadgetProbe** (BishopFox) | Enumerar el `classpath` Java por DNS | Abandonada (2021), aún útil |
| **Java-Deserialization-Scanner** (federicodotta) | Detección + ysoserial embebido en Burp | **Vivo**, la opción integrada |
| **GadgetInspector** | Descubrimiento estático de cadenas en un `classpath` | Stale, útil para cadenas a medida |
| **Freddy** (Burp BApp) | Detección pasiva Java **y** .NET | Congelada (2020-21), funciona |

# Decompilar (el whitebox-de-binario)

| Herramienta | Objetivo |
| --- | --- |
| **dnSpyEx** | .NET: decompila **y depura** ensamblados (fork vivo de dnSpy) |
| **ILSpy** / **dotPeek** | .NET: decompiladores alternativos |
| **CFR** / **Vineflower** / **jadx** | Java: decompilar `.class`/`.jar` a código legible |
| **`procyon`**, **`javap -c`** | Java: desensamblado de bytecode cuando el decompilador falla |

<mark style="background: #ADCCFFA6;">En .NET la decompilación da código casi fuente; en Java es más irregular pero igual de necesaria para leer el `classpath` y confirmar versiones de librería</mark> (de qué depende que una cadena funcione, ver [[03 - Commons-Collections paso a paso]]).

# .NET: recuperar la clave

| Herramienta | Función |
| --- | --- |
| **Blacklist3r** (NotSoSecure) | Prueba `machineKey` conocidas/por defecto contra un `__VIEWSTATE` capturado |
| **`viewgen`** | Genera/inspecciona ViewState dado el `machineKey` (alternativa ligera al plugin de ysoserial.net) |

# Resumen operativo

- **Java** → `ysoserial` (`URLDNS` primero) desde `master`, `marshalsec` para JNDI, `Java-Deserialization-Scanner` en Burp, un decompilador (CFR/jadx) para ver el `classpath`.
- **.NET** → `ysoserial.net` desde `master`, `dnSpyEx` para decompilar y depurar, `Blacklist3r`/`viewgen` para el ViewState.
- **Transversal** → Freddy en Burp (detección pasiva), Collaborator/`interactsh` para el canal OOB ciego.

> [!warning]+ Verificar mantenimiento antes del engagement
> La mitad de este arsenal está congelado o abandonado. Antes de depender de una herramienta, comprobar su último commit/release contra la API de GitHub y tener el plan B (compilar desde `master`, o construir la cadena a mano). El estado concreto se reconfirma cada sesión porque cambia.

> [!info]+ Fuentes
> Repos: [ysoserial](https://github.com/frohoff/ysoserial), [ysoserial.net](https://github.com/pwntester/ysoserial.net), [marshalsec](https://github.com/mbechler/marshalsec), [Java-Deserialization-Scanner](https://github.com/federicodotta/Java-Deserialization-Scanner), [GadgetProbe](https://github.com/BishopFox/GadgetProbe), [dnSpyEx](https://github.com/dnSpyEx/dnSpy), [Blacklist3r](https://github.com/NotSoSecure/Blacklist3r). Catálogo completo (incl. PHP/Python): [[14 - Arsenal de herramientas de deserialización|arsenal de `36`]].
