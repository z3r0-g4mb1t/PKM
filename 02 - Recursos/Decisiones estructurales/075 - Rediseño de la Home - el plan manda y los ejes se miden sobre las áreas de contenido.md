---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-27
Estado: Aceptada · deuda conocida y vista de lectura resueltas por [[076 - El temario como contrato de la Home - deuda conocida, módulos enlazados y fases por certificación]]
---

## Contexto

La Home (ADR 013) había crecido por acumulación hasta unos 9.000 px, unas diez pantallas. Revisándola con capturas en los dos temas salieron tres problemas de fondo, además de los visuales:

- **Contradecía al plan.** «Qué toca ahora» mostraba 15 tarjetas de módulos sin marcar del temario (13 de CAPE y 2 de CRTO), mientras el plan de estudio tenía dos semanas de CPTS vencidas y la tercera venciendo ese mismo día. Los anillos miden **notas extraídas**, no estudio: CPTS salía al 100 % precisamente cuando era la certificación que se estaba estudiando.
- **Los ejes se medían sobre un denominador falso.** Eran 280 sub-temas que incluían `Inglés/` (excluida del panel por `CLAUDE.md`), las 74 herramientas de `Tools/`, `Ingeniería/`, la Biblioteca y los proyectos. Las listas de huecos las encabezaban Proyectos (36), Laboratorios (22) y Biblioteca (19): carpetas donde un playbook o una nota de defensa no tienen sentido.
- **La salud del vault gritaba por deuda ya conocida.** «Cadenas rotas» mostraba solo los fantasmas deliberados del set de Sliver, y la jerarquía de MOC daba como huérfanos los `.base` de Plantillas y de Decisiones estructurales, que son carpetas exentas.

## Decisión

1. **El plan de estudio manda en la cabecera.** Tras el hero, la sección «Ahora» muestra la semana en curso (tarea foco, con plazo consumido y avance), las atrasadas, las que corren en paralelo, la siguiente y el ritmo necesario frente al que reparte el plan. Debajo, una **hoja de ruta** dibuja el plan entero en una franja proporcional en el tiempo. La lista completa de tareas queda plegada.
2. **Los pendientes del temario bajan a «Certificaciones»**, como una línea por certificación («Siguiente en el temario»), y la ficha de la certificación que se estudia esta semana se marca «en estudio». El anillo sigue midiendo notas extraídas, y la cabecera de la sección lo dice.
3. **Los ejes se miden sobre las áreas de contenido**: `Red Team/` (menos `Proyectos/`), `Blue Team/` y `Redes/`, con 173 sub-temas a fecha de hoy. Se pintan como **matriz grupo × eje**, y cada celda abre sus huecos. `Tools/`, `Ingeniería/`, Recursos, Inglés y Optimizaciones quedan fuera del cálculo.
4. **Deuda conocida declarada en la Home** (`DEUDA_CONOCIDA`): el proyecto C2 y el set de Sliver salen marcados como «conocida» y no cuentan como aviso. Las carpetas exentas (Plantillas, Decisiones estructurales, áreas temporales) dejan de producir falsos huérfanos.
5. **Sistema visual nuevo** en `home-dashboard.css`. Los tokens del modo oscuro pasan de Catppuccin Mocha a **Frappé**, que es la paleta real de Soft Paper en oscuro: el hero antes se veía como una losa negra sobre un fondo `#303446`. Los títulos de sección van en serif, el color de identidad se separa del de estado, y hay siete tonos de identidad (se añade rosa) para siete certificaciones. La animación solo se ejecuta en el primer pintado de la sesión.
6. **Buscador y accesos dentro del hero**, con navegación por teclado, la consulta conservada entre refrescos y atajo `/` en vista de lectura.

## Alternativas descartadas

- **Mantener «Qué toca ahora» desde el temario y añadir el plan debajo.** Dos fuentes respondiendo a «qué hago hoy» con respuestas distintas: el problema de partida.
- **Hacer que el anillo mida estudio en vez de notas.** El temario no registra el estudio, solo la extracción; habría que inventar un dato. Lo que existe se muestra con su nombre.
- **Excluir carpetas de los ejes una a una** (Proyectos, Laboratorios, Biblioteca…). Es una lista negra que crece con cada carpeta nueva. Definir el ámbito por áreas raíz es una lista blanca de tres entradas.
- **Ocultar la deuda conocida.** Se perdería de vista. Atenuarla y contarla aparte la mantiene visible sin que dispare avisos.

## Consecuencias

- La Home baja de ~9.000 px a ~6.900 en Live Preview con los plegables cerrados, y la primera pantalla responde a «qué toca hoy».
- ~~**`DEUDA_CONOCIDA` es una segunda copia** de la deuda que lista `CLAUDE.md § Deuda abierta`.~~ Resuelto por la ADR 076: la deuda vive solo en `📋 Temario.md § Deuda conocida`.
- Un área de contenido nueva en la raíz no entra en los ejes hasta añadirla a `AMBITO_EJES`, igual que ya pasaba con `AREAS`.
- El porcentaje de ejes **no es comparable** con el de antes (280 → 173 sub-temas): sube porque se dejaron de contar carpetas donde el eje no aplica, no porque haya más notas.
- ~~Queda **pendiente de decidir** abrir la Home en **vista de lectura**~~ Hecho el 2026-12-27 (ADR 076) (`view` del plugin Homepage). En Live Preview una pulsación con el foco fuera del buscador escribe en `🏡 Home.md`, y el atajo `/` solo funciona en lectura.
