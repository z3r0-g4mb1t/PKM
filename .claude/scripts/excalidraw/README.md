# Generador de lienzos Excalidraw del PKM

Scripts que usa **Claude** para generar los diagramas `.excalidraw.md` del vault. Samuel edita los lienzos directamente en Excalidraw; esto es solo la vía para crearlos desde cero, donde colocar 250+ elementos a mano es inviable.

## Los tres scripts

| Script | Qué hace |
| - | - |
| `New-Excalidraw.ps1` | Toma una spec JSON compacta (`specs/*.json`) y emite el `.excalidraw.md` completo |
| `Build-Diagram.ps1` | Ciclo completo: cerrar hojas → generar → verificar en disco → abrir → contrastar → captura |
| `Zoom-Shot.ps1` | Encuadra una región del lienzo y la captura, para revisar zona a zona |

## Uso

```powershell
$S = "C:\Users\z3r0\Documents\PKM\.claude\scripts\excalidraw"
& powershell -ExecutionPolicy Bypass -File "$S\Build-Diagram.ps1" `
    -Spec "$S\specs\ad-master.json" `
    -VaultPath "Red Team/Active Directory/15 - Playbook/Mapa maestro del compromiso de AD.excalidraw.md" `
    -Shot "mapa.png"

# revisar una zona concreta (coordenadas del lienzo, no de pantalla)
& powershell -ExecutionPolicy Bypass -File "$S\Zoom-Shot.ps1" -X 0 -Y 530 -W 1910 -H 1080 -Shot "z1.png"
```

Requiere **Obsidian abierto** (los scripts hablan con él por la CLI `obsidian` y por CDP para las capturas).

## Decisiones de diseño que no son obvias

Cada una se tomó tras romper el lienzo de alguna forma:

- **Sin `startBinding`/`endBinding` en las flechas.** Excalidraw recalcula el extremo de una flecha *bound* hacia el centro del nodo, y eso destroza cualquier ruta ortogonal en L: una flecha pasó de 734 px de alto a 4382. Se escribe la geometría explícita y se renderiza exacto. Coste aceptado: mover una caja ya no arrastra su flecha.
- **`excalidraw-plugin: raw`, sin sección `## Text Elements`.** En modo `parsed` el plugin re-parsea esa sección y, con textos multilínea, los anclajes `^id` no casan: fundió los 93 textos del mapa maestro en un solo elemento de 5242 px. En `raw` manda el JSON. Los `link` de cada forma **sí** sobreviven.
- **Cerrar toda hoja Excalidraw antes de escribir.** El plugin mantiene la escena en memoria y la re-guarda encima del fichero generado, convirtiéndolo además a ` ```compressed-json `. `Build-Diagram.ps1` lanza excepción si detecta `compressed-json` en disco — es la señal de que Obsidian se apropió del fichero.
- **Token `@@PTS_<id>@@` para los `points`.** `ConvertTo-Json` de PowerShell envuelve los arrays jagged en `{"value":[...],"Count":2}`. Se serializa un marcador de texto y se sustituye por el JSON literal después. Para verificar hay que mirar el **texto crudo** del fichero: un `ConvertFrom-Json | ConvertTo-Json` de comprobación vuelve a envolverlo y da falso positivo.
- **Router ortogonal con función de coste**, no ruteo ingenuo. Puntúa `cruces×100000 + sentido_equivocado×40000 + etiqueta_ilegible×20000 + codos×300 + longitud×0.1`, y hace *snap* a recta cuando los centros quedan a ≤30 px (si no, la curvatura dibuja un "ganchito" en el tramo inicial). El generador imprime `ruteo limpio` o la lista de avisos.
- **La etiqueta se mide por su ANCHO, no por su centro, y contra TODAS las cajas** (incluidas las dos que la flecha une). Es el chequeo que más defectos reales ha cazado: una etiqueta como `con el hash del servicio` necesita ~190 px y un hueco entre columnas de 50 px la escribe encima de ambas cajas, pero su punto central cae en el hueco y el chequeo ingenuo la daba por buena. Regla práctica: con columnas separadas 50 px solo caben etiquetas de ≤5 caracteres (`sí`, `no`, `si no`); para algo más largo, o abres el hueco o quitas la etiqueta y metes la condición en la caja destino — que suele ser donde ya estaba.

## Paleta semántica

El color **significa** algo; no es decoración.

| Rol | Trazo / relleno | Qué marca |
| - | - | - |
| `main` | `#1971c2` / `#a5d8ff` | línea principal: se hace siempre |
| `decision` | `#f08c00` / `#ffec99` | decisión (rombo) |
| `branch` | `#2f9e44` / `#b2f2bb` | rama condicional |
| `output` | `#9c36b5` / `#eebefa` | salida o puente a otra zona |
| `trap` | `#e03131` / `#ffc9c9` | trampa, ruido, no-hacer |
| `cross` | `#0c8599` / `#99e9f2` | transversal: OPSEC, scope, datos |

Fuentes: `5` Excalifont (manuscrita), `6` Nunito (sans), `7` Comic Shanns (código).

## Dónde viven los lienzos

**Junto a sus notas**, no en `03 - Archivos/`: `Red Team/Active Directory/15 - Playbook/Mapa maestro del compromiso de AD.excalidraw.md`. Misma convención que el `.canvas` del recon web.

`valida-mapa.sh` excluye `*.excalidraw.md` de todos los conteos de nota (su cuerpo es JSON y falsearía «notas sin Descripción» y «notas de >2.500 palabras») y los cuenta aparte.

> Los ficheros intermedios (capturas, JSON de verificación) van a `%TEMP%\excalidraw-build`, o a `$env:CLAUDE_SCRATCH` si está definido. `-VaultPath` es **relativa a la raíz del vault**; `New-Excalidraw.ps1` por su cuenta usa `-Out` con ruta absoluta.
