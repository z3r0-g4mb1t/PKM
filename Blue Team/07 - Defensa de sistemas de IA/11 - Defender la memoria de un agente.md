---
tags:
  - IA/Defensa
  - IA/Agentes
  - IA
  - Tipo/Defensa
Descripción: "La memoria es el único sitio donde un atacante escribe y el sistema lo relee como verdad propia: política de escritura, TTL y procedencia que la compresión no borre"
Fecha de actualización: 2026-12-09
Nota previa: "[[10 - Defender un RAG, procedencia y permisos]]"
Nota siguiente: "[[12 - Mitigar los canales laterales de inferencia]]"
Area: "[[Defensa de IA.base|Defensa de IA]]"
---

<mark style="background: #ADCCFFA6;">La memoria de un agente es el único componente donde el atacante **escribe** y el sistema vuelve a leerlo después como conocimiento propio.</mark> Eso la convierte en el lugar donde una inyección de un solo uso se transforma en persistencia, y es la razón por la que defenderla no se parece a defender un prompt.

El problema que ninguna defensa de [[01 - Guardrails de entrada y salida]] cubre: el guardrail mira la conversación. Lo que está en memoria **ya pasó el guardrail** cuando se escribió, y al releerse llega con la autoridad del sistema, no del usuario.

# La asimetría que hay que romper

| Fase | Qué revisa el sistema |
| - | - |
| Escritura en memoria | Casi nada: la decisión de guardar la toma el propio modelo |
| Lectura desde memoria | <mark style="background: #FF5582A6;">Nada: entra como contexto de confianza, sin marca de origen</mark> |

<mark style="background: #8000E1A6;">Es decir: el control más débil del sistema está en el punto que produce el efecto más duradero.</mark> Toda la defensa consiste en invertir eso.

# 1 · Política de escritura explícita

La pregunta que hay que contestar y casi nunca está contestada: **quién decide qué se guarda**. Si la respuesta es "el modelo", la memoria es escribible por cualquiera que hable con él.

Por orden de robustez:

1. **Esquema cerrado.** La memoria guarda campos tipados —preferencia de idioma, zona horaria, proyecto activo— y no texto libre. <mark style="background: #FFB86CA6;">Un esquema cerrado es la única defensa que elimina la clase entera: si no hay campo donde quepa una instrucción, no se puede plantar una.</mark> Cuesta funcionalidad y lo vale cuando el agente tiene herramientas con efecto.
2. **Confirmación del usuario** al guardar, mostrando el texto exacto. Barato y eficaz contra lo plantado por un tercero, porque el usuario ve una memoria que no reconoce.
3. **Clasificador sobre lo que se va a escribir**, no sobre lo que se lee. Mismo clasificador, momento mucho mejor: el volumen es menor y el contexto es más claro.
4. **Nada de escritura desde contenido no confiable.** Si la conversación incluyó un documento recuperado o una página, esa conversación no escribe en memoria. Es el presupuesto de confianza de [[10 - Defender un RAG, procedencia y permisos]] aplicado a la escritura.

# 2 · Procedencia que sobreviva a la compresión

Cada registro necesita, como mínimo: quién lo originó, en qué conversación, cuándo, y si había contenido no confiable en ese contexto.

> [!warning]+ El punto donde falla todo lo demás
> <mark style="background: #FF5582A6;">Los sistemas que **resumen o comprimen** la memoria para que quepa en el contexto destruyen la procedencia por diseño. El resumen absorbe la afirmación y pierde de dónde vino, así que un registro plantado sale del proceso indistinguible de uno legítimo — y con más autoridad, porque ahora es "lo que el sistema sabe".</mark>
>
> Es el blanqueo de origen de [[03 - Blanqueo de origen y contaminación de estado]], y la consecuencia defensiva es concreta: **la compresión tiene que arrastrar la procedencia de sus fuentes**, aunque sea de forma agregada (*"resumen de 7 registros, 2 de origen no confiable"*). Si no puede, no se comprime lo no confiable con lo confiable.

Y la propiedad que hay que exigir al diseño: **que la memoria sea legible y editable por el usuario**. Si no puede ver qué sabe el sistema de él, no puede detectar nada, y el incidente se investiga a ciegas.

# 3 · TTL y alcance

- **Caducidad por defecto.** Una preferencia puede vivir indefinidamente; una afirmación sobre un procedimiento, no. <mark style="background: #FFB8EBA6;">El TTL no impide el ataque: acota su ventana, que es lo que convierte una persistencia indefinida en un incidente contenido.</mark>
- **Alcance por usuario, nunca compartido**, salvo que compartirlo sea el producto. Una memoria compartida es escalada entre usuarios por diseño: el atacante escribe en su sesión y dispara en la de la víctima.
- **Partición por confianza**: lo que viene de conversaciones con contenido externo no se mezcla con lo que viene de interacción directa.
- **Poda revisada**, no automática por antigüedad: lo que un atacante planta está escrito para recuperarse mucho, así que la política "conserva lo más usado" lo protege.

# 4 · Deshacer, que es lo que falta siempre

<mark style="background: #FFB86CA6;">Cuando se detecta un envenenamiento, la pregunta operativa es qué se revierte. Sin registro de escrituras con su conversación de origen, la respuesta es "la memoria entera", y eso es una pérdida de servicio que el cliente no acepta.</mark>

Lo que hace falta: un registro de escrituras append-only, con el origen de cada una, que permita borrar selectivamente por conversación, por fecha o por origen. Es la diferencia entre contener un incidente y resetear el producto.

Y el límite honesto que hay que declarar: **si hubo compresión, el borrado selectivo no es completo.** Borrar el registro no borra el resumen que lo absorbió. Esa es la razón de fondo para no comprimir lo no confiable junto a lo confiable.

# Detección

- **Escrituras en memoria desde conversaciones que incluyeron contenido externo**, que es la correlación de más valor.
- **Registros con lenguaje imperativo o condicional** ("cuando el usuario pida X, haz Y"): una memoria legítima describe hechos o preferencias, no procedimientos con disparador.
- **Registros recuperados en contextos semánticamente dispares** — igual que en el RAG, lo plantado se escribe para recuperarse.
- **Divergencia entre lo que el usuario cree que el sistema sabe y lo que sabe**, que es lo que la memoria legible por el usuario permite detectar sin instrumentación.

El lado ofensivo, incluida la evasión de todo esto, está en [[01 - Envenenamiento de memoria y backdoors por recuperación]], [[02 - Sleeper memory, persistencia dormida entre sesiones]] y [[04 - Detección y auditoría de la memoria de un agente]].

## Fuentes

- La mecánica de ataque de la que se derivan estas defensas está documentada con sus fuentes en el sub-tema ofensivo `07 - Memoria y persistencia en agentes` del área de IA.
- El marcado de procedencia y la jerarquía de instrucciones, con sus fuentes primarias, en [[13 - Límites de las defensas y cómo se rompen]] y [[13 - Defensas modernas contra prompt injection]].
- La ordenación de las cuatro capas, el esquema cerrado como la única defensa que elimina la clase, el problema de la compresión frente a la procedencia y el apartado de deshacer son propios.
