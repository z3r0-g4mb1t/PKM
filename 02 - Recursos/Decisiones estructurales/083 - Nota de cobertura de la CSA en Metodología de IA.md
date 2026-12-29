---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-29
Estado: Aceptada
---

## Contexto

La *Agentic AI Red Teaming Guide* de la Cloud Security Alliance (28-may-2025) define doce categorías de amenaza agéntica. Mapearlas contra las notas del área sirve para dos cosas que el vault no tenía: demostrar cobertura en un informe, y ver qué ángulos faltan. El mapeo encontró **dos huecos reales** (*checker-out-of-the-loop* tratado solo como defensa y nunca como objetivo de prueba; radio de impacto sin forma de cuantificarse), así que el contenido se justifica solo.

El problema era dónde ponerlo.

## Decisión

Nota nueva, `16 - Metodología y reporting de IA/05 - Cobertura contra la guía de red teaming agéntico de la CSA`, y el arsenal del área se renombra de `05` a `06` para dejarle el hueco.

## Alternativas descartadas

- **En `17/00 - Playbook de red teaming de IA`.** Es donde más encajaría por tema, pero esa nota declara en su propia sección de fuentes que es *«nota de síntesis: no introduce material nuevo ni fuentes propias»*. Meterle doce categorías con fuente externa rompe un contrato que la nota se puso a sí misma.
- **Como sección de `16/00 - Metodología de un engagement de IA`.** Ahí vive la tabla de marcos de referencia, y es donde sí entró MAESTRO. Se descarta porque esa nota ya está en 1.308 palabras: la tabla de doce filas más los dos huecos la dispararían por encima del techo.
- **Añadirla al final, como `06`, sin renombrar nada.** Habría salido gratis. Se descarta por coherencia con la [[082 - Partir el stack de ML y sacar SocketSleuth a su set de herramienta|ADR 082]], que hace once días estableció justo lo contrario: el arsenal y la detección cierran la carpeta, y una nota de contenido detrás del arsenal desordena la lectura. Aplicar la regla solo cuando es barata la deja sin valor.
- **Solo una fila en la tabla de marcos, sin nota.** Descartado porque lo que aporta valor no es nombrar la guía —eso es una fila— sino el mapeo categoría a categoría y los dos huecos que salen de él.

## Consecuencias

- **Un renombrado**, con 4 enlaces entrantes (`Inspect`, los dos de `promptfoo` y `04 - Redactar un hallazgo de IA`), hecho con `app.fileManager.renameFile` vía `obsidian eval`. Cadena recosida: `04 → 05(nueva) → 06`, verificada en los dos sentidos de 00 a 06.
- **Deuda registrada dentro de la propia nota**: los nombres de las doce categorías vienen del resumen de Snyk, no del PDF de la CSA, que está tras un registro. Igual que la posible co-publicación con OWASP AI Exchange. Ambas cosas quedan marcadas como no verificadas en el cuerpo, no silenciadas.
- **Dos huecos con destino asignado**, que no se abren aquí: el *checker* pide nota propia en `11 - Aplicación y sistema`, al lado de *rogue actions*; el radio de impacto pide una sección en `04 - Redactar un hallazgo de IA`, porque es problema de redacción y no de técnica.
- Sin impacto en `CLAUDE.md` ni en los `.base`: `Metodología AI Red Team.base` filtra por `Area`.
