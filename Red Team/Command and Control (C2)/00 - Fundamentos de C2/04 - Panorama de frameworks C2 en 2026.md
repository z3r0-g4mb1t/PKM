---
tags:
  - C2
  - Red-Team
  - Tipo/Arsenal
Descripción: "El mapa de frameworks C2 en 2026 — comerciales y open source, qué los distingue y por qué Sliver es la apuesta para dominar un C2 libre"
Fecha de actualización: 2026-11-23
Nota previa: "[[03 - Staging - stagers, stageless y las etapas]]"
Nota siguiente: "[[05 - Diseño de infraestructura por capas]]"
Area: "[[Fundamentos de C2.base|Fundamentos de C2]]"
---
---

No hay un "mejor" C2: hay el que encaja con el presupuesto, la madurez del equipo y lo que el defensor de enfrente sabe cazar. Este es el mapa en 2026 para situar a [[00 - Qué es Sliver y por qué|Sliver]] entre sus alternativas.

# Los comerciales

- <mark style="background: #ADCCFFA6;">**Cobalt Strike** (Fortra) es el estándar de facto del red teaming</mark>. Va por la **4.13**, que suma un *Beacon Interpreter* para ejecutar scripts en C, soporte **BOF-PE**, un *LLVM Beacon* y un *Payload Store*; la 4.12 subió el mínimo a Java 17 y añadió bypasses de UAC para Win10–Win11 24H2. Su gran baza es el **C2 maleable** (perfiles que moldean el tráfico al milímetro), los **BOF** y un ecosistema enorme. Licencia cara (~miles de USD/usuario/año) y, por su ubicuidad, <mark style="background: #FFB86CA6;">el framework más firmado del planeta</mark>. Es el que enseña **CRTO**.
- **Brute Ratel C4** (Dark Vortex, Chetan Nayak): comercial, nacido con foco en **evasión de EDR**. Ganó notoriedad cuando una versión se filtró en 2022 y acabó en manos de actores reales.
- **Nighthawk** (MDSec): comercial, gama alta, acceso muy restringido; el C2 "de élite" para operaciones donde el sigilo lo es todo.

# Los open source

- <mark style="background: #ADCCFFA6;">**Sliver** (Bishop Fox): Go, multiplataforma, GPLv3</mark>. mTLS/WireGuard/HTTP(S)/DNS, *armory* con BOFs y ensamblados .NET, scriptable por gRPC, multiplayer. En **v1.7.9** (oct-2026) y en desarrollo activo. Es el objetivo de este vault por su equilibrio entre capacidades, portabilidad y cero coste.
- **Mythic** (Cody Thomas): arquitectura **basada en Docker** con una UI web y, sobre todo, **multi-agente** — eliges el agente según el objetivo (`Apollo` para Windows/.NET, `Poseidon` para Go multiplataforma, etc.). Muy modular y extensible; la curva de montaje es mayor.
- **Havoc** (C5pider): framework moderno en C/ASM con el agente **`Demon`** y técnicas de *sleep obfuscation* (Ekko) de serie. Interfaz pulida; su ritmo de desarrollo ha sido irregular, pero sigue siendo una referencia de diseño.
- **Metasploit / Meterpreter** (Rapid7): el veterano. No es un C2 de red team moderno en sentido estricto, pero Meterpreter sigue vivo, es interoperable (Sliver genera stagers compatibles) y es insustituible para explotación. Cubierto en [[00 - Introducción a Metasploit|Metasploit]].
- **Empire / Starkiller** (BC-Security): C2 de PowerShell y C#, con UI (Starkiller). Útil en entornos Windows legacy; muy señalizado.
- Otros vigentes: **PoshC2**, **Merlin** (Go, HTTP/2 y HTTP/3), **Covenant** (.NET, mantenimiento escaso), **Villain**.

# Comparativa

| Framework | Licencia | Lenguaje / agente | Rasgo distintivo |
| - | - | - | - |
| Cobalt Strike | Comercial | Java / `Beacon` | C2 maleable, BOF, ecosistema |
| Brute Ratel | Comercial | C / Badger | Evasión de EDR de serie |
| Nighthawk | Comercial | — | Sigilo de gama alta |
| **Sliver** | **GPLv3** | **Go / session-beacon** | **4 transportes, armory, gRPC** |
| Mythic | BSD | Docker / multi-agente | Modularidad, UI web |
| Havoc | GPLv3 | C-ASM / `Demon` | Sleep obfuscation moderna |
| Meterpreter | BSD | C-Ruby | Explotación, interoperable |

# Por qué Sliver para dominar un C2 libre

<mark style="background: #8000E1A6;">Si vas a dominar un C2 open source, Sliver es la mejor relación capacidad/esfuerzo</mark>: corre un solo binario (sin el montaje Docker de Mythic), es multiplataforma de verdad (Go cruza a Windows/Linux/macOS), trae los cuatro transportes que cubren cualquier egress, y su armory te da BOFs y .NET sin construir nada. Cubre el 80 % de lo que harías con Cobalt Strike, gratis.

> [!warning]+ La contrapartida que define tu OPSEC
> Precisamente **porque es gratis y bueno, lo usan ransomware y APTs** — y por eso los EDR/NDR lo cazan de serie: los binarios de Go son grandes y tienen artefactos reconocibles, los certificados y el JARM por defecto de sus listeners están fichados. <mark style="background: #FF5582A6;">Dominar Sliver no es ejecutarlo por defecto, es personalizarlo</mark>: perfiles HTTP propios, encoders de tráfico, ofuscación, redirectores y, a menudo, loaders externos. Ese es el hilo de [[22 - Detección y evasión de Sliver]] y de todo el sub-tema [[Infraestructura de C2.base|Infraestructura de C2]].

> [!info]+ Fuentes
> [Cobalt Strike — release notes](https://www.cobaltstrike.com/release-page); [Bishop Fox — Sliver](https://bishopfox.com/tools/sliver); [Mythic](https://github.com/its-a-feature/Mythic); [Havoc](https://github.com/HavocFramework/Havoc); comparativa de [RedTeamGuide — C2 frameworks 2026](https://redteamguide.com/tools/c2-frameworks-comparison-2026/). Consultadas 2026-11-23.
