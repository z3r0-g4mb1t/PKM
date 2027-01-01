---
tags:
  - PKM/Decisiones
Fecha de actualización: 2027-01-01
Estado: Aceptada
---

## Contexto

El grado de Ingeniería Informática (UCLM) exige acreditar un **B1 de lengua extranjera** para expedir el título. Se necesitaba material de estudio propio, completo y **autocontenido**, para preparar el examen (referencia inicial: Cambridge B1 Preliminary; desde 2027-01-01, Aptis ESOL General, ver «Actualización» al final) sin depender de webs externas dispersas. El vault estaba enfocado 100 % a ciberseguridad, así que el idioma es un dominio nuevo dentro del PKM.

## Decisión

Crear un **área nueva de primer nivel `Inglés/`** (hermana de Red Team, Blue Team, Redes, Ingeniería), con la misma jerarquía `.base` de 3 niveles del vault (ADR 009):

- **Level 0** `Inglés.base` — panel del área.
- **Level 1** `Gramática.base` y **Level 2** por sub-tema (Tiempos verbales, Modales, Condicionales, Sustantivos/artículos/cuantificadores, Adjetivos/adverbios, Estructuras verbales, Oraciones, Preposiciones).
- **Level 2** directos para Vocabulario, Writing, Speaking, Reading y Listening, Recursos y práctica, y Guía y examen.

Convenciones: notas atómicas encadenadas (Zettelkasten `prev`/`next`) por sub-tema; **teoría en español, ejemplos en inglés**; glosario de colores y callouts estándar; **ejercicios variados con solución en callout desplegable** en cada nota de gramática/vocabulario, incluyendo casos atípicos, trampas de examen y fallos típicos. Familia de tags nueva `Ingles/…` (Gramatica, Vocabulario, Writing, Speaking, Reading, Listening, Examen, Recursos) + reutilización de `Tipo/Introduccion` y `Tipo/Arsenal`. Total inicial: **76 notas + 16 `.base`** (hoy, 141 + 17).

## Alternativas descartadas

- **Colgarlo de `02 - Recursos/` o `Ingeniería/`** — el idioma no es un recurso auxiliar ni parte de la ingeniería; es un dominio de estudio con entidad propia y volumen suficiente para un área.
- **Un único documento largo (o el tracker HTML) como material** — no encaja con el PKM: se pierde la navegación por grafo, los `.base` y el repaso atómico. El tracker HTML se mantiene aparte como plan temporal; la teoría vive en notas.
- **Enlazar a webs externas para la teoría** — contradice el requisito explícito de autocontención; las webs quedan solo para ejercicios y simulacros (nota `Recursos y práctica`).
- **Tags con tilde (`Inglés/…`)** — se usa `Ingles/…` sin tilde para robustez, aunque la carpeta sí lleva tilde (`Inglés/`).

## Consecuencias

- El Level 0 `Inglés.base` filtra por `file.folder.startsWith("Inglés/")`; el Level 1 `Gramática.base` por `startsWith("Inglés/01 - Gramática/")`, lo que **autoexcluye** al propio índice (su carpeta no lleva la barra final). No se toca `CLAUDE.md` ni la Home/Temario (decisión del usuario: área aparte).
- Se introduce la familia de tags `Ingles/…`, primera taxonomía no-ciberseguridad del vault; futuras auditorías de tags deben contemplarla como legítima, no como huérfana.
- Los `.base` se crearon por fuera de Obsidian: requieren un **reload** de la app para indexar (los índices aparecen vacíos hasta recargar el caché de metadatos).
- Deuda menor asumida: parte del vocabulario se cubre "por lo más rentable". Aptis no publica una lista cerrada de palabras, así que la lista B1 de Cambridge queda enlazada solo como referencia de nivel.

## Actualización 2027-01-01: el examen pasa a ser Aptis ESOL General

**Qué cambia.** El área deja de preparar Cambridge B1 Preliminary y prepara un solo examen: **Aptis ESOL General, presencial**, el 26 de febrero de 2027 en Talavera (segundo intento posible, 19 de marzo). Está en el Anexo I de certificados que admite la UCLM, cuesta unos 95 €, da resultados en 48-72 horas y el nivel global sale de la media de las cuatro destrezas, lo que favorece un perfil con reading y listening altos y writing y speaking flojos.

**Alternativas descartadas.**
- **CertAcles** — la siguiente convocatoria útil era el 22 de mayo.
- **Linguaskill** — 130 € y desplazamiento a Getafe (UC3M).
- **LanguageCert B1** — en Talavera solo se ofrecía en modalidad online, que la UCLM no admite.
- **Cambridge, Trinity, EOI** — más caros o con calendarios más lejanos.
- **Mantener el área neutra para varios exámenes** — los formatos no se parecen (Aptis tiene Core, chat escrito y speaking grabado sin examinador), y practicar el equivocado cuesta horas.

**Consecuencias.**
- Reescritas las notas de Guía, Writing, Speaking, Reading y Listening y Recursos. De las 15 notas específicas de Cambridge, 13 tienen sustituta y 2 desaparecen (artículo e historia, que Aptis no pide); siguen en el historial de git.
- Carpeta nueva `07 - Banco de ejercicios` con su `.base` Level 2. Total: **141 notas + 17 `.base`**.
- `02 - Vocabulario` pasa de 17 a 35 notas: medido contra la lista Oxford 3000, solo cubría el 27 % de las palabras B1 y ahora cubre el 90 %. Las tablas largas son para cribar, no para memorizar; el plan de 8 semanas lo reparte así.
- Cada nota de gramática gana un apartado de matices y otro final, **Con truco**, pensado para el repaso a la semana y no para el primer estudio.
- El área caduca con el examen: si se aprueba, lo reutilizable es la gramática y el vocabulario; lo específico de Aptis puede archivarse.
