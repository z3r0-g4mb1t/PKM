---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-26
Estado: Aceptada
---

## Contexto

La sección «Los ejes del vault» de la Home medía **volumen**: por cada tag `Tipo/*`, el total de notas y un gráfico de barras por área raíz. Las dos métricas eran inservibles:

- Un conteo sin denominador no dice nada — «Arsenal: 113», ¿de cuántos?
- El desglose por área raíz no informa: Red Team concentra 1.505 de 1.976 notas con `Area` (76 %), así que las cuatro tarjetas repetían «gana Red Team».
- El filtro `.filter(([k]) => RAICES[k])` descartaba en silencio las notas de `Inglés/`, que sí entraban en el total de la cabecera: total ≠ suma de barras, sin aviso.

Además la taxonomía de ejes se contradecía entre sus tres fuentes: `CLAUDE.md` hablaba de «los 3 ejes» (investigar/fuentes · detección · arsenal), el Temario declaraba 4 fichas (Arsenal · Detección · Defensa · Puertas de entrada) y el vault tenía esos 4 tags más `Tipo/Proyecto`. El «eje 1» de `CLAUDE.md` no tenía tag ni podía tenerlo.

Medición del 2026-12-26 contra los 274 `.base` Level 2 con notas: Arsenal cubría 102, Detección 97, Defensa 45 y Puertas de entrada 241. 56 sub-temas de Red Team no tenían ni arsenal ni detección.

## Decisión

1. **La tarjeta de cada eje mide cobertura, no volumen**: `cubiertos/total` sobre los `.base` Level 2 que reciben notas, con barra de porcentaje, y el cuerpo lista **los sub-temas que faltan** ordenados por número de notas.
2. **Cada hueco enlaza a su `.base` Level 2**, no al Level 0 del área: es donde hay que ir a escribir la nota que falta.
3. **Alta de `Tipo/Playbook`** como quinto eje: el procedimiento de principio a fin de un sub-tema (línea principal, ramas con disparador, criterio de abandono). Es lo que `pkm-copilot` necesita en modo atasco y que hasta ahora tenía que reconstruir desde notas atómicas sueltas.
4. **`CLAUDE.md` pasa a declarar 5 ejes** alineados con los 5 tags y las 5 fichas del Temario. El antiguo «eje 1» se degrada a **regla de calidad transversal** («investigar siempre, fuentes por-claim»), que aplica a toda nota y por eso no lleva tag ni tarjeta.
5. `Tipo/Proyecto` queda explícitamente **fuera** de los ejes: marca la nota-artefacto de portfolio y ya tenía su propia sección en la Home.

## Alternativas descartadas

| Alternativa | Por qué no |
| - | - |
| Añadir «Fuentes» como eje medido del cuerpo (`## Fuentes` vía `metadataCache`) | Choca de frente con la ADR 063, que decidió que la ausencia de `## Fuentes` **no es señal de calidad** porque buena parte del vault es síntesis propia. Se deja como tensión abierta en `CLAUDE.md` hasta decidir el formato de citación |
| Separar `Tipo/Introduccion` del bloque de ejes por estar al 90 % | Descartado por el usuario: prefiere las cinco tarjetas juntas aunque una esté casi completa |
| Dar de alta también `Tipo/Comparativa`, `Tipo/Caso-Real` y `Tipo/Troubleshooting` | Tienen 6, 5 y 3 notas de facto. Crearlos fabricaría justo los «tags de un solo uso» que la propia auditoría marca como deuda, y añadiría tres columnas en rojo a un panel que ya tiene tres ejes por debajo del 40 % |
| `Tipo/Estado` (límites y obsolescencia, ~20 notas) | Se solapa con `Tipo/Arsenal`: la mitad son notas `NN - Arsenal y estado de X en 2026` ya tagueadas como Arsenal. Queda como segundo candidato |

## Consecuencias

- La Home deja de felicitarse y pasa a señalar trabajo: hoy marca 172 sub-temas sin arsenal, 177 sin detección y 264 sin playbook.
- `Tipo/Playbook` arranca con **10 notas** (metodologías de Wi-Fi, AI Hacking, recon web, footprinting, servicios comunes, bug bounty y Common Applications). Quedan fuera por tener otro eje asignado las de `Tipo/Deteccion` y `Tipo/Arsenal` con «metodología» en el título.
- **Pendiente**: `Red Team/Active Directory/15 - Playbook/80 - Playbook de un compromiso de AD` es el playbook más evidente del vault y se quedó sin taguear porque otra sesión estaba renumerando el área. Taguearlo al cerrarla.
- `Red-Team.base` gana una vista «Playbooks»; el Temario, una ficha de eje en `## Ejes`.
- Como el eje arranca con cobertura 10/274, la tarjeta de Playbook saldrá casi vacía una buena temporada. Es intencional: es el hueco real, no un fallo del panel.
