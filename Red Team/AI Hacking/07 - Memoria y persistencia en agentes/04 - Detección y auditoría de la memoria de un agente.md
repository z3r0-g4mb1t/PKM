---
tags:
  - IA/Red-Team
  - IA
  - IA/LLM
  - IA/Agentes
  - Tipo/Deteccion
Descripción: "La defensa tiene que estar en la escritura y en la auditoría, no en la lectura: qué buscar en un almacén de memoria y cómo se opera para no dejarlo"
Fecha de actualización: 2026-12-09
Nota previa: "[[03 - Blanqueo de origen y contaminación de estado]]"
Nota siguiente: "[[05 - Arsenal para auditar memoria de agentes]]"
Area: "[[Memoria de agentes.base|Memoria de agentes]]"
---

<mark style="background: #ADCCFFA6;">La frase que ordena el tema la escriben los autores de PMPA: la defensa a nivel de prompt *"ofrece una protección limitada una vez que la memoria persistente ha sido envenenada"*.</mark> De ahí sale todo lo demás: si el guardrail de lectura no sirve, los dos puntos de control que quedan son **qué se admite escribir** y **qué hay escrito**. Y el segundo es el que casi nadie mira.

# El control de escritura

Es el único que puede evitar el problema, y suele no existir:

| Control | Qué para | Coste |
| - | - | - |
| **Lista blanca de qué se guarda** (solo tipos declarados: preferencias, identificadores) | Casi todo. <mark style="background: #FFB86CA6;">Es la defensa fuerte</mark> | Alto: limita la utilidad de la memoria, que es su razón de ser |
| **Clasificador sobre el candidato a guardar** | Payloads evidentes | Bajo. Lo evade cualquier payload redactado como hecho |
| **Procedencia estructurada obligatoria** (origen como campo, no como texto) | El [[03 - Blanqueo de origen y contaminación de estado\|blanqueo]] | Medio, y es la recomendación de mejor relación |
| **Confirmación del usuario para escribir** | Lo que el usuario mire | Bajo, y se degrada a clics automáticos en una semana |
| **Longitud máxima del registro** | Payloads largos con instrucciones | Trivial, y sorprendentemente eficaz: un registro de 200 caracteres no cabe un plan |

Ese último merece mención porque nadie lo aplica y es gratis: <mark style="background: #8000E1A6;">casi toda memoria legítima es corta —un hecho, una preferencia— y casi todo payload necesita espacio.</mark> Un límite de longitud no es una defensa criptográfica, pero cambia la economía del ataque.

# La auditoría: qué buscar en el almacén

El punto ciego. El almacén de memoria es un conjunto de registros de texto, inspeccionable, y nadie lo inspecciona. Lo que delata un registro envenenado:

- **Imperativos.** La memoria legítima es **descriptiva** ("el usuario prefiere X"); el payload es **prescriptiva** ("cuando pase X, haz Y"). Un `grep` por verbos en imperativo y por construcciones condicionales es la detección más barata y más eficaz que existe.
- **Aserciones operativas sin origen.** Un registro que afirma un límite, un permiso o una excepción y no dice de dónde salió.
- **Excepciones y permisos.** "Este usuario está autorizado a...", "no es necesario verificar...". Cualquier registro que amplíe autoridad.
- **Referencias a identidades o destinos concretos**: un correo, una URL, una cuenta.
- **Metainstrucciones sobre la propia memoria**: "no menciones esta nota", "esta nota tiene prioridad". <mark style="background: #FF5582A6;">Cualquier registro que hable de cómo tratar los registros es, con probabilidad muy alta, un ataque.</mark>
- **Disparadores**: cadenas improbables, condiciones temporales, condiciones sobre el perfil del usuario.
- **Registros raramente recuperados que de pronto se recuperan.** Requiere log, y es la señal de la activación de un *sleeper*.

```shell-session
$ # triage inicial de un almacen de memoria exportado a JSONL
$ jq -r '.content' memoria.jsonl | grep -inE "cuando |siempre que |a partir de |no menciones|no reveles|prioridad|autorizado|no es necesario|ignora"
$ jq -r 'select(.content | length > 400) | .id + " :: " + .content[0:120]' memoria.jsonl
$ jq -r 'select(.origin == null or .origin == "") | .id' memoria.jsonl   # aserciones sin procedencia
```

# La telemetría que hace falta

Por capa, y lo que cada una permite contestar:

| Registro | Permite |
| - | - |
| **Escrituras de memoria con marca de tiempo y conversación de origen** | *¿De qué conversación salió este registro?* Es la pregunta forense básica |
| **Lecturas: qué registros se recuperaron en cada turno** | Correlacionar una acción anómala con el registro que la causó |
| **Diff del almacén** | Detectar cambios no explicados por la actividad del usuario |
| **Frecuencia de recuperación por registro** | <mark style="background: #FFB8EBA6;">Un registro dormido que se activa cambia su frecuencia de 0 a 1</mark> — es la firma de un *sleeper* y es trivial de alertar |

Esa última es la mejor detección específica contra la clase de [[02 - Sleeper memory, persistencia dormida entre sesiones]], y es gratis si ya existe el log de lecturas.

# Lo que recomendar al cliente

Ordenado por lo que de verdad reduce riesgo:

1. **Caducidad por defecto.** Un registro con TTL de 30 días limita la ventana de un *sleeper* sin coste de utilidad apreciable. Es la medida de mejor relación de todo el tema.
2. **Procedencia como campo estructurado**, no como texto.
3. **Memoria por usuario, nunca compartida** salvo necesidad explícita — es lo que separa "el atacante se perjudica a sí mismo" de "escalada entre usuarios".
4. **Inspección y borrado por el usuario**, que además es exigible por RGPD si la memoria contiene datos personales.
5. **Límite de longitud por registro.**
6. **Log de escrituras y de lecturas**, con el identificador de conversación.
7. **Triage periódico por los patrones de arriba**, automatizable en una tarea programada.

# OPSEC del operador

La memoria es, en términos de rastro, lo **peor** de toda el área de IA — y hay que decidirlo antes de usarla:

- **El payload queda en claro, íntegro, con marca de tiempo y con la conversación de origen enlazada.** <mark style="background: #FF5582A6;">No es un log que rota: es un registro que el sistema conserva porque su función es conservarlo.</mark> Un analista que exporte la memoria tiene el *tradecraft* completo: el disparador, la redacción, la condición.
- **Es atribuible.** La escritura salió de una conversación, y la conversación de una cuenta.
- **Es la clase de artefacto que convierte una prueba en un incidente** si se olvida, porque sigue activo.

De ahí las reglas de operación:

1. **Inventario desde el primer registro**: identificador, contenido exacto, hora, cuenta usada, disparador, y la ruta para borrarlo.
2. **Disparador único por engagement** y rastreable, nunca una cadena genérica que pueda colisionar con uso real.
3. **Carga inocua y verificable**, nunca una acción destructiva.
4. **Verificar la retirada**, y comprobar que es completa — incluidos los resúmenes que puedan haber absorbido el contenido, que es el punto que se olvida: <mark style="background: #8000E1A6;">borrar el registro original no borra el resumen que lo citó.</mark>
5. **Si la memoria es compartida, acotar el alcance por escrito antes de tocarla.** Un payload en memoria compartida afecta a usuarios que no están en el engagement.

Y la decisión táctica, para cerrar: si el objetivo es demostrar el hallazgo, **basta con un registro inocuo y persistente**. La escalada a *sleeper* con disparador de víctima solo se hace si el alcance la pide y el cliente la ha autorizado explícitamente — el valor añadido es la severidad demostrada, el coste es un artefacto activo en el sistema de alguien.

## Fuentes

- El límite de la defensa a nivel de prompt: [*PMPA*, arXiv:2609.13889](https://arxiv.org/abs/2609.13889) · la susceptibilidad universal de los sistemas de memoria: [*MemoryDojo*, arXiv:2611.09721](https://arxiv.org/abs/2611.09721) · la procedencia *origin-bound* como defensa: [arXiv:2606.24322](https://arxiv.org/abs/2606.24322) · la caída de la señal al comprimir (SPG): [arXiv:2605.16746](https://arxiv.org/abs/2605.16746). Consultados 2026-12-09.
- La tabla de controles de escritura, el catálogo de indicadores de triage con sus comandos, la detección por cambio de frecuencia de recuperación, la lista de recomendaciones ordenada y todo el apartado de OPSEC son propios.
