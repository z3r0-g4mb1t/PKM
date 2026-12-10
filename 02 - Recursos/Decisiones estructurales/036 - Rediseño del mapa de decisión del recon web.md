---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-08
Estado: Aceptada
---

## Contexto
El lienzo `Mapa de decisión del recon web.canvas` (creado en [[035 - Overhaul senior del Reconocimiento Web y capa operativa (capstone)|ADR 035]]) era correcto pero **demasiado condensado** para usarlo en un pentest o un bug bounty real. Tenía 23 nodos para un sub-tema de 35 notas, una sola columna con cuatro decisiones, y no distinguía el tipo de scope ni cubría la mitad de las ramas reales: DNSSEC, recon horizontal, titularidad de la IP antes de escanear, recon de JS, códigos de estado, tipos de API y defensas.

## Decisión
Rehacer el lienzo sobre el **mismo fichero** (mismo nombre, así que los enlaces desde `00`, `34` y la ADR 035 siguen valiendo):

- **Un solo lienzo con zonas** (nodos `group`): 0 scope · 1 inteligencia de dominio · 2 expansión · 3 resolución, propiedad y sondeo · 4 caracterización · 5 descubrimiento forzado · 6-7 escaneo, validación y salida. A la izquierda, cuatro columnas transversales: leyenda, recon continuo, defensas (síntoma → contramedida) y errores antes de reportar.
- **Entrada por tipo de scope**: *wildcard* entra por la zona 1; apex/lista e IP/ASN, por la 3; una sola app, por la 4. Se marcan con insignias de entrada dentro de cada zona, no con flechas largas que crucen el lienzo.
- **Nodo = técnica + herramienta + flag clave + enlace** a la nota que lo explica. Sin bloques de código.
- **Semántica de color fija**, con leyenda en el propio lienzo: cian paso fijo · amarillo decisión · naranja acción condicional · verde salida o puente a otra área · rojo trampa o fuera de scope · morado transversal · sin color = hueco.
- **Puentes** a otras áreas (Bug Bounty, Common Applications, OSINT, ProjectDiscovery, Nmap/Footprinting, GraphQL, API, OAuth/OIDC, caché, encadenamiento) y **dos notas fantasma** como TODO: `35 - Recon autenticado y mapeo de la aplicación` y `36 - Recon de aplicaciones móviles`.
- La nota `34` se sincroniza: Mermaid con la bifurcación por scope, tabla de entradas, checklist y ramas ampliadas, y un callout de huecos.
- El lienzo se genera desde datos (`mapa-data.json` + un script de maquetación) y se verifica antes de instalarlo: 131 nodos, 125 flechas y 89 wikilinks resueltos (salvo los dos fantasmas). En Obsidian se comprobó que ningún nodo desborda su caja.

## Alternativas descartadas
- **Lienzo maestro + sub-lienzos por fase** — más limpio de ver, pero rompe el flujo continuo y obliga a saltar de fichero en mitad del engagement.
- **Dos mapas, pentest y bug bounty** — duplicaría el 80 % del contenido; lo que de verdad cambia es el tipo de scope, y eso ya se resuelve con la entrada bifurcada.
- **Comandos completos en cada nodo** — convierte el lienzo en una segunda copia de las notas, que se desincroniza en cuanto se actualiza una herramienta.
- **Solo técnica + enlace** — demasiado pobre para usarlo sin abrir cada nota; el flag clave es lo que se consulta con prisa.
- **Excalidraw** — descartado ya en la ADR 035: no tiene wikilinks clicables nativos ni se puede generar ni validar como JSON.

## Consecuencias
- El lienzo es grande (~18.000 px de alto): se navega por zonas con zoom; a vista general solo se leen las etiquetas de zona.
- **El contenido vive en dos sitios** (lienzo y nota 34). La nota 34 es el resumen en texto y el lienzo, el detalle; al cambiar una técnica del sub-tema hay que revisar ambos.
- Erratas corregidas de paso: `amass enum -passive` → `amass enum -d`, porque en v5 el pasivo es el modo por defecto (nota `05`); `EyeWitness` sigue mantenido, el abandonado es `aquatone` (`30 - Bug Bounty/02`); `fireprox` sustituido por `OmniProx`/`axiom` en la nota `34`.
- Las notas fantasma 35 y 36 quedan como trabajo pendiente del sub-tema.
