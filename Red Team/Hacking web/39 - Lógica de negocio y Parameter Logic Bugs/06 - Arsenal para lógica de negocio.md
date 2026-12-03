---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Logica-de-Negocio
  - Tipo/Arsenal
Descripción: "Las herramientas que asisten la caza de lógica: no la detectan (ningún escáner puede), pero aceleran el descubrimiento de parámetros, el barrido de valores y las carreras"
Fecha de actualización: 2026-12-03
Nota previa: "[[05 - Detección y metodología de la lógica de negocio]]"
Nota siguiente: ""
Area: "[[Lógica de negocio.base|Lógica de negocio]]"
---
---

Ninguna herramienta **encuentra** un logic bug — eso lo hace el cerebro con el método de [[05 - Detección y metodología de la lógica de negocio|la nota anterior]]. Lo que sí hacen las herramientas es **acelerar las tres tareas mecánicas**: descubrir parámetros ocultos sobre los que probar, barrer valores a gran escala, y ejecutar condiciones de carrera con fiabilidad. Este es el set que merece la pena en 2026.

# Núcleo: Burp Suite

- **Repeater** — el banco de trabajo del logic bug: editar y reenviar una petición cambiando un valor cada vez. Imprescindible para el tampering manual.
- **Repeater → "Send group in parallel"** — dispara un grupo de peticiones en modo [[04 - Abuso de límites, descuentos y concurrencia de negocio|single-packet]] (HTTP/2) de forma nativa desde 2023. Es la vía rápida para una race de canje/límite.
- **Intruder** — barrido de un parámetro contra la [[05 - Detección y metodología de la lógica de negocio|matriz de valores]] (signos, límites de tipo, listas de cupones). Útil para enumeración de IDs y para probar muchos valores numéricos de golpe.
- **Logger / HTTP history** — para **mapear el flujo**: la secuencia completa de peticiones de un checkout o un registro.

# Descubrimiento de parámetros ocultos

El tampering necesita saber **qué** campos existen aunque la interfaz no los muestre:

- **Param Miner** (extensión de Burp) — infiere parámetros, cabeceras y cookies no documentados por diferencias en la respuesta; indispensable para mass assignment y [[01 - Introducción a Web Cache Poisoning|cache]] unkeyed.
- **Arjun** (CLI) — descubrimiento de parámetros GET/POST/JSON por wordlist y análisis de respuesta; rápido para un primer barrido.
- **ffuf** — fuzzing del valor o del nombre de parámetro cuando ya intuyes el patrón.

# Control de acceso y lógica de autorización

- **Autorize** (Burp) — reenvía cada petición con la sesión de un usuario de menor privilegio y marca dónde **no** cambia la respuesta → IDOR / BFLA a escala. El mejor complemento para la parte de "identidad" de la matriz.
- **AuthMatrix** (Burp) — matriz formal de roles × endpoints para engagements con varios niveles de usuario.

# Condiciones de carrera

- **Turbo Intruder** (Burp) — motor de alto rendimiento con scripting en Python; `race()` y el patrón *gate* para disparar N peticiones a la vez. El script `race-single-packet-attack.py` de PortSwigger es la plantilla.
- El modo nativo de Repeater cubre el 90% de los casos sin scripting.

# Lo que NO sirve

<mark style="background: #FF5582A6;">Los escáneres automáticos (Burp Scanner, ZAP, Nessus, nuclei) **no** detectan lógica de negocio</mark> — no tienen el contexto del dominio. Un informe que dependa de ellos para esta clase es un informe que la deja pasar entera. Su valor aquí es nulo salvo para encontrar los *otros* bugs que luego encadenas.

> [!info]+ Fuentes
> - [PortSwigger — Turbo Intruder / Race condition single-packet](https://portswigger.net/research/smashing-the-state-machine)
> - [Param Miner (PortSwigger BApp)](https://github.com/PortSwigger/param-miner) · [Arjun](https://github.com/s0md3v/Arjun) · [Autorize](https://github.com/Quitten/Autorize)
