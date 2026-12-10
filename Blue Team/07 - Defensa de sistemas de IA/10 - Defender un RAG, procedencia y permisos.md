---
tags:
  - IA/Defensa
  - IA/RAG
  - IA
  - Tipo/Defensa
Descripción: "El corpus es la superficie y el guardrail no la cubre: procedencia por fragmento, permisos espejo en el momento de recuperar y presupuesto de confianza"
Fecha de actualización: 2026-12-09
Nota previa: "[[09 - Evaluar el safety tuning y el over-refusal]]"
Nota siguiente: "[[11 - Defender la memoria de un agente]]"
Area: "[[Defensa de IA.base|Defensa de IA]]"
---

<mark style="background: #ADCCFFA6;">Un RAG convierte un problema de contenido en un problema de control de acceso, y ahí es donde se puede defender de verdad.</mark> Los guardrails de [[01 - Guardrails de entrada y salida]] miran el prompt del usuario; en un RAG el payload no entra por ahí, entra por un documento que el sistema recupera y trata como contexto de confianza.

# Las tres defensas que funcionan

## 1 · Procedencia por fragmento

El corpus almacena fragmentos; casi ninguna implementación almacena **de dónde vino cada uno**. Lo que hay que persistir junto al vector:

| Campo | Para qué |
| - | - |
| Origen | Sistema, documento, URL |
| Autor y nivel de confianza | <mark style="background: #FFB86CA6;">¿Lo escribió un empleado, un cliente, o cualquiera en internet?</mark> |
| Fecha de ingesta | Permite acotar el daño de una ventana comprometida |
| Pipeline de ingesta | Qué proceso lo metió |

Con eso se puede hacer lo único que de verdad limita el ataque: <mark style="background: #FF5582A6;">**marcar el contenido no confiable en el propio contexto** y dar al modelo instrucción explícita de no obedecer instrucciones que vengan de fragmentos marcados.</mark> Es la familia *spotlighting* / jerarquía de instrucciones.

No es una barrera —el modelo puede ignorar la marca— pero sube el coste de forma medible y, lo más importante, **hace auditable el incidente**: cuando algo sale mal, se sabe qué fragmento lo causó y de dónde vino. Sin procedencia, la investigación posterior no es posible.

## 2 · Permisos espejo en el momento de recuperar

El fallo estructural más común: el índice vectorial se construye con una identidad de servicio que lee todo, y la recuperación no vuelve a comprobar permisos. <mark style="background: #8000E1A6;">El resultado es que el RAG se convierte en un canal de lectura universal sobre documentos a los que el usuario no tiene acceso — y no hay ninguna violación de control de acceso visible en los logs del repositorio original, porque el que leyó fue el servicio.</mark>

Lo correcto, por orden de robustez:

1. **Filtrar en la consulta al índice**, con los permisos del usuario como predicado. No post-filtrar: post-filtrar deja que el documento llegue al contexto, y lo que entra en el contexto ya influye en la respuesta aunque no se cite.
2. **Reevaluar en el momento de recuperar**, no en el de indexar. Los permisos cambian; el índice no se reconstruye cada vez.
3. **Un índice por frontera de confianza** cuando los niveles son pocos y claros. Menos elegante y mucho más difícil de romper.

## 3 · Presupuesto de confianza para la acción

La defensa que corta la cadena entera, y vale para cualquier agente con RAG:

> **Si en el contexto hay contenido no confiable, las herramientas con efecto quedan deshabilitadas.**

<mark style="background: #FF5582A6;">Esto es lo que impide que un documento envenenado se convierta en una acción. No hace falta detectar el payload: basta saber que había contenido de origen no confiable en la ventana.</mark> Es un control binario, barato, que no depende de clasificar intenciones — la propiedad que lo distingue de todo lo demás en esta carpeta.

Variantes según cuánto se pueda apretar: degradar a solo-lectura, exigir aprobación humana explícita, o requerir que el usuario confirme la acción con el parámetro a la vista.

# Lo que no funciona

| Defensa | Por qué falla |
| - | - |
| Clasificador de inyecciones sobre los fragmentos | Son de solo texto y el payload puede llegar por imagen, PDF o metadatos |
| Sanitizar el documento al ingerirlo | No hay sintaxis que sanitizar: el payload es prosa |
| Confiar en que el modelo cite sus fuentes | <mark style="background: #FFB8EBA6;">Un fragmento influye en la respuesta aunque no aparezca citado</mark> |
| Listas de bloqueo de frases | Reformulación infinita a coste cero |
| Revisión humana del corpus | No escala y el payload puede ser invisible al ojo |

# Higiene de ingesta

Lo aburrido y lo que más daño evita:

- **Quién puede escribir en el corpus, documentado y revisado.** Es la pregunta que casi ningún cliente tiene contestada, y la respuesta suele incluir rutas que nadie consideró: un buzón compartido, una carpeta en la nube, un wiki abierto, un formulario web.
- **Separar corpus por confianza**: interno curado, interno abierto y externo no se mezclan en el mismo índice.
- **Extracción que conserve lo invisible** para poder inspeccionarlo: texto en blanco, capas de PDF, metadatos. Si el extractor los descarta silenciosamente, el payload sigue entrando pero ya no se puede auditar.
- **Reindexado con revisión** de lo añadido desde la última pasada, no re-revisión total.

# Detección

Lo que de verdad se puede vigilar, porque la petición en sí es legítima:

- **Fragmentos recuperados con frecuencia anómala**, sobre todo si se recuperan para consultas semánticamente dispares. <mark style="background: #FFB86CA6;">Un fragmento envenenado tiende a estar escrito para recuperarse mucho, y eso deja una firma estadística.</mark>
- **Llamadas a herramientas en conversaciones que recuperaron contenido no confiable**, que es la correlación que importa.
- **Fragmentos cuya ingesta no tiene pipeline identificable.**
- **Cambios en la distribución de orígenes** del corpus a lo largo del tiempo.

El ángulo ofensivo de todo esto, incluido cómo se evaden estas defensas, está en [[01 - Envenenamiento del corpus de un RAG]] y en [[07 - Detección y evasión en ataques a RAG]].

## Fuentes

- La familia de defensas por marcado de procedencia y jerarquía de instrucciones está tratada con sus fuentes primarias en [[13 - Defensas modernas contra prompt injection]] (*spotlighting*, StruQ, SecAlign, CaMeL).
- El patrón de permisos espejo y el fallo de la identidad de servicio compartida se desarrollan desde el lado ofensivo en [[06 - Aislamiento multi-tenant y fuga entre inquilinos]] y [[02 - Identidad y delegación entre agentes]].
- El presupuesto de confianza como control binario, la ordenación de las tres defensas, la tabla de lo que no funciona y la lista de detección son propios, derivados de la mecánica de ataque documentada en el área ofensiva.
