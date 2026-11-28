---
tags:
  - C2/Sliver
  - Red-Team
  - Tipo/Introduccion
Descripción: "Qué es Sliver, el C2 open source de Bishop Fox en Go, su estado real en 2026 (v1.7.9) y por qué merece la pena dominarlo pese a estar muy firmado"
Fecha de actualización: 2026-11-23
Nota previa: ""
Nota siguiente: "[[01 - Instalación y arquitectura]]"
Area: "[[Sliver.base|Sliver]]"
---
---

<mark style="background: #ADCCFFA6;">**Sliver** es un framework de *command and control* y emulación de adversario, open source (GPLv3), escrito en Go y mantenido por **Bishop Fox**</mark>. Sus implantes compilan a binarios nativos y estáticos para Windows, Linux y macOS (en realidad cualquier combinación `GOOS/GOARCH` válida de Go), y hablan con el servidor por cuatro transportes: **mTLS, WireGuard, HTTP(S) y DNS**. Es la herramienta sobre la que este vault profundiza para dominar un C2 libre; el porqué de esa elección frente a Mythic, Havoc o Cobalt Strike está en [[04 - Panorama de frameworks C2 en 2026]].

# El estado real en 2026

Aquí está el primer punto de rigor, porque **casi todo el material público está desfasado**. Sliver vivió años en la línea **v1.5.x** como versión estable, y una enorme cantidad de tutoriales, writeups y hasta el módulo de HTB Academy se escribieron sobre ella. La realidad hoy:

- <mark style="background: #FF5582A6;">La versión actual es la **v1.7.9** (octubre de 2026)</mark>. La línea v1.6 ya había cambiado cosas de fondo; la v1.7 más.
- **v1.6** trajo un **nuevo sistema de CLI**, la función de *memory files* (`memfiles`), exportación de perfiles C2, *serversign*, aliases de comandos y soporte experimental de MCP.
- **v1.7** añadió **C2/mux** (multiplexado de C2), gestión de **múltiples shells** simultáneas, *spoofing* de metadatos PE, y pasó el **WireGuard de multiplayer a opt-in** (1.7.6). Desde la 1.7.6, **Reflektor es el loader por defecto para BOFs**. La 1.7.9 se centró en **reducir el tamaño del implante** y añadir búsqueda en la documentación integrada.

> [!warning]+ No copies comandos de tutoriales viejos sin verificar
> Entre la v1.5 y la v1.7 cambiaron nombres de comandos, flags y comportamientos por defecto (el loader de BOFs, la CLI, el multiplayer WireGuard). <mark style="background: #FFB8EBA6;">Un comando copiado de un blog de 2023 puede no existir o comportarse distinto</mark>. La fuente de verdad es `<comando> --help` en tu versión y los docs oficiales. Este vault documenta la v1.7.x y señala los deltas cuando importan.

# Qué te da

- **Cuatro transportes C2** que cubren cualquier egress, con *fallback* configurable (ver [[02 - Canales y protocolos de C2]]).
- **Dos modos de implante**: beacon asíncrono y sesión interactiva ([[01 - Beacon vs sesión interactiva]]).
- **Multiplayer**: varios operadores sobre un servidor, autenticados por mTLS.
- **Armory**: un gestor de extensiones que trae **BOFs** y **ensamblados .NET** (Rubeus, SharpHound, situational awareness…) para cargar en memoria.
- **Scriptable** por una API gRPC y `sliver-script` (TypeScript), para automatizar operaciones.
- **Cero licencia**: hace el ~80 % de lo que harías con Cobalt Strike, gratis.

# La contrapartida honesta

<mark style="background: #FFB86CA6;">Sliver, por defecto, es ruidoso</mark>. Hay que asumirlo antes de usarlo en real:

- Los binarios de Go son **grandes** (es un stage 2 — usa stagers o loaders, ver [[03 - Staging - stagers, stageless y las etapas]]) y tienen artefactos de Go reconocibles por análisis estático.
- Es **muy abusado en el mundo real** (ransomware, APTs), así que <mark style="background: #8000E1A6;">los EDR y NDR lo cazan de serie</mark>: los certificados y el JARM por defecto de sus listeners están fichados, y hay reglas YARA públicas para sus implantes.
- Microsoft, Cybereason y otros publicaron guías de *hunting* específicas de Sliver.

La conclusión no es "no lo uses", es **"no lo uses por defecto"**. Dominar Sliver es personalizar el perfil HTTP, activar *traffic encoders*, ofuscar el binario, ponerle redirectores delante y, a menudo, envolver el implante en un loader propio. Ese es el trabajo de [[22 - Detección y evasión de Sliver]].

> [!info]+ Fuentes
> [Bishop Fox — Sliver](https://bishopfox.com/tools/sliver); [repositorio y releases en GitHub](https://github.com/BishopFox/sliver/releases) (v1.7.9, oct-2026); [documentación oficial](https://sliver.sh/docs). Consultadas 2026-11-23.
