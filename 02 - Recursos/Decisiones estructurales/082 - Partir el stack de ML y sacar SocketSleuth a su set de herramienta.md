---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-29
Estado: Aceptada
---

## Contexto

Al integrar la investigación de Snyk Labs, dos notas quedaron fuera de sitio por motivos distintos:

- **`AI Hacking/11 - Aplicación y sistema/07 - Vulnerabilidades en el stack de ML`** creció de 823 a **1.757 palabras** al absorber cuatro casos nuevos (Cortex.cpp, ComfyUI, DJL y el malware de PyPI). El `CLAUDE.md` es explícito en que el máximo de la densidad orientativa importa más que el mínimo: si se dispara, dividir.
- **SocketSleuth** recibió ~900 palabras de tratamiento dentro de `Hacking web/42 - WebSockets/07 - Herramientas, detección y prevención`, cuando la regla del vault manda las herramientas a `02 - Recursos/🛠️ Tools/<NN - función>/<Herramienta>/` con su `.base` Level 2 propio.

## Decisión

**1 · Partir `11/07`.** Se extraen las secciones de Cortex.cpp y ComfyUI a una nota hermana nueva, `09 - Tooling local de IA sin autenticación`, cuyo eje es el que ambas comparten: servicios que escuchan en `localhost` sin autenticar porque «son locales», alcanzables desde el navegador de la víctima. `11/07` conserva ollama, DJL y el registro de paquetes, y baja a 1.344 palabras.

La nota entra en la posición **09**, después de `08 - MLflow` (que es el otro caso de servidor concreto), lo que obliga a renumerar `09`→`10`, `10`→`11`, `11`→`12` y `12`→`13`.

**2 · Sacar SocketSleuth.** Se crea `02 - Recursos/🛠️ Tools/03 - Web/SocketSleuth/` con su `SocketSleuth.base` Level 2 y una nota única. En la nota de WebSockets queda un puntero que mantiene el porqué de la herramienta (Intruder no apunta a mensajes de WebSocket) y remite al set para instalación, pestañas y flujos.

## Alternativas descartadas

- **Añadir la nota nueva como `13`, sin renumerar.** Habría evitado tocar 18 enlaces entrantes, pero rompe el patrón de cierre que siguen todas las carpetas del vault: detección y evasión, arsenal y, cuando existe, playbook van siempre al final. Una nota de contenido detrás del arsenal desordena la lectura de la carpeta entera.
- **Dejar `11/07` larga.** Defendible por coherencia temática —los cuatro casos son «stack de ML»—, pero 1.757 palabras es un 17 % por encima del máximo y la nota ya mezclaba dos modelos de amenaza distintos: servicios expuestos por decisión del operador frente a servicios locales por diseño.
- **Dejar SocketSleuth en la nota de arsenal del tema.** Era el criterio original, por analogía con `websocat`, `STEWS`, `wsrepl` y `ws-harness`, que viven ahí igual. Se descarta porque esas se mencionan de pasada con su comando, mientras que SocketSleuth tenía instalación por compilación, tabla de pestañas y dos flujos de trabajo: volumen de set, no de mención.
- **Partir SocketSleuth en dos notas**, al estilo de `SAML Raider` (introducción + flujo de ataque). Con 476 palabras de prosa no lo justifica, y existe precedente de set de una sola nota (`ZAP`).
- **Mover también `websocat`, `STEWS` y compañía a `Tools/`.** Queda fuera del alcance de esta decisión: son menciones con comando, y moverlas exigiría crear cuatro sets más, uno de ellos (`STEWS`) para una herramienta con bitrot documentado.

## Consecuencias

- **Cuatro notas renumeradas** en `AI Hacking/11 - Aplicación y sistema`, con 18 enlaces entrantes. Se hizo con `app.fileManager.renameFile` vía `obsidian eval`, que actualizó los wikilinks **y** el frontmatter `Nota previa`/`Nota siguiente` solo. Verificado: cero referencias a los nombres viejos.
- **Mapa explícito nombre→nombre** en el script, con prefijo numérico más una subcadena del título sin acentos, para que la doble ejecución de `obsidian eval` (ADR 064) sea un no-op en la segunda pasada en lugar de desplazar de más. La llamada no devolvió salida; se validó contra el disco, como manda la receta.
- **Cadena Zettelkasten recosida**: `08 → 09(nueva) → 10`, verificada en los dos sentidos de 07 a 13.
- **Sin tocar Level 0 ni Level 1.** `Tools.base` recoge el `.base` nuevo solo, por su filtro de profundidad sobre `02 - Recursos/🛠️ Tools`; y `Aplicación y sistema.base` filtra por `Area`, así que la nota nueva aparece sin modificar nada.
- **Sin impacto en `CLAUDE.md`**: ninguna regla cambia, ambas decisiones las aplican.
- El tema de WebSockets pierde el detalle operativo de SocketSleuth de su nota de arsenal, que es el coste asumido: para usar la herramienta hay que saltar al set. El puntero conserva el criterio de cuándo instalarla, que es lo que se consulta durante un engagement.
