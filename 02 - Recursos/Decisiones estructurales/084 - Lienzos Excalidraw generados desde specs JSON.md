---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-31
Estado: Aceptada
---

## Contexto

El vault tenía un solo diagrama de proceso grande: `Mapa de decisión del recon web`, un `.canvas` nativo que vive junto a sus notas en `Hacking web/02 - Reconocimiento Web/`. Funciona, y la petición era replicarlo para Active Directory y Windows: lienzos para **revisar una metodología de un vistazo durante un engagement**, sin leer veinte notas.

Dos problemas prácticos aparecieron enseguida. El primero: un lienzo útil de AD tiene 120-260 elementos, y colocarlos a mano —con rutas de flecha que no crucen cajas— no es viable ni repetible. El segundo: el formato `.canvas` no admite marcos, estilos ni etiquetas de flecha, que es justo lo que hace legible un árbol de decisión con zonas y ramas.

## Decisión

**Los lienzos de proceso se escriben como `.excalidraw.md` y se generan desde una *spec* JSON**, no a mano.

- Los generadores viven en `.claude/scripts/excalidraw/` (`New-Excalidraw.ps1` genera, `Build-Diagram.ps1` orquesta y verifica, `Zoom-Shot.ps1` captura para revisión). Las specs, en `specs/`.
- El lienzo **vive junto a sus notas**, no en `03 - Archivos/`, siguiendo el precedente del `.canvas` del recon web.
- Se integra con un callout `> [!tip]+` y **enlaces entrantes desde al menos tres notas** del sub-tema, igual que cualquier nota nueva.
- `valida-mapa.sh` los **excluye de los diez conteos de nota** y los cuenta aparte: son dibujos, no apuntes, y contarlos hundía la cobertura de `Descripción` y falseaba el recuento de notas largas.

El generador verifica cada publicación y se niega a dar el lienzo por bueno si una flecha cruza una caja o si una etiqueta pisa una.

## Alternativas descartadas

- **Seguir con `.canvas` nativo.** Es lo que ya había y la recomendación inicial. Descartado por petición explícita, y con razón: sin marcos ni estilos, un árbol de 9 zonas es ilegible.
- **Dibujar el Excalidraw a mano en la app.** Inviable a esta escala, y sobre todo **no repetible**: cada corrección de contenido obligaría a recolocar cajas. Con spec, se edita una línea de JSON y se regenera.
- **Mermaid dentro de la nota.** Ya se usa y se sigue usando para flujos pequeños. No sirve aquí: no permite zonas, ni columnas transversales, ni enlazar cada caja a su nota.
- **Guardar los scripts en el vault.** Descartado: son herramienta de generación, no contenido. Van a `.claude/`.

## Consecuencias

- Siete lienzos publicados: mapa maestro de AD, coerción/relay, ADCS, Kerberos, delegación, escalada en Windows y almacenes de credenciales.
- **Coste de mantenimiento real**: si una nota enlazada desde un lienzo se renombra, el enlace se rompe **en silencio** — el lienzo no aparece en los chequeos de wikilinks rotos de Obsidian igual que una nota. Hay que reconstruirlo desde su spec tras cualquier renombrado del sub-tema.
- El generador es **parte del vault ahora**: si se pierde `.claude/scripts/`, los lienzos siguen funcionando pero dejan de ser editables de forma razonable.
- `README.md` del generador documenta las decisiones no obvias que costaron tiempo encontrar: por qué las flechas van sin `startBinding`, por qué el modo es `raw` y no `parsed`, por qué hay que cerrar las hojas de Obsidian antes de escribir, y la regla de que una etiqueta de flecha necesita hueco físico entre columnas.

## Apunte operativo descubierto después

El plugin tiene `"compress": true` en su configuración, que es **ajuste del usuario**: en cuanto se abre un lienzo en Obsidian, el bloque JSON se reguarda como `compressed-json`. No se toca. Consecuencia para quien audite: <mark style="background: #FFB8EBA6;">las herramientas que leen el JSON crudo dejan de funcionar en cuanto el lienzo se ha abierto una vez</mark>. Para auditar geometría hay que regenerar desde la spec, que vuelve a escribir `raw`. Los wikilinks se siguen leyendo en ambos formatos, así que la comprobación de enlaces rotos no se ve afectada.
