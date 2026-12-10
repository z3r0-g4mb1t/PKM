---
tags:
  - IA/Red-Team
  - IA
  - IA/RAG
  - Tipo/Deteccion
Descripción: "El rastro de un ataque a RAG no está en los logs del LLM: está en la ingesta, en el historial del documento y en el patrón de consultas que nadie correlaciona"
Fecha de actualización: 2026-12-09
Nota previa: "[[06 - Aislamiento multi-tenant y fuga entre inquilinos]]"
Nota siguiente: "[[08 - Arsenal para auditar un RAG]]"
Area: "[[RAG.base|RAG]]"
---

<mark style="background: #ADCCFFA6;">El rastro de un ataque a RAG casi nunca está donde el cliente mira.</mark> La telemetría de IA que un equipo monta vigila el prompt del usuario y la respuesta del modelo; un envenenamiento de corpus no toca ninguno de los dos — el prompt es benigno, la respuesta es coherente, y el ataque ocurrió semanas antes, en la ingesta.

# Dónde está el rastro de verdad

Por capa, con lo que cada registro delata:

| Capa | Qué queda | Lo ve el cliente? |
| - | - | - |
| **Origen del documento** | Historial de versiones de SharePoint/Confluence/Git: autor, hora, diff | Sí, pero nadie correlaciona el autor de un documento con una anomalía del RAG |
| **Ingesta** | Log del pipeline: documentos añadidos, hora, origen, tamaño | A veces. Casi nunca con retención larga |
| **Índice** | El vector y sus metadatos. El documento envenenado **sigue ahí**, íntegro | Sí — es la mejor evidencia forense que existe en este tema |
| **Consulta** | Qué se recuperó para cada respuesta | Raramente se registra. Es el hueco más grande |
| **Respuesta** | Lo que el LLM dijo | Sí, y es lo único que se vigila |

<mark style="background: #FF5582A6;">La conclusión que sirve a los dos lados: registrar **qué fragmentos se recuperaron** en cada respuesta es la detección más valiosa y más barata de todo el tema, y casi nadie la tiene.</mark> Con ese log, un incidente se investiga en minutos; sin él, no se puede ni reconstruir qué contexto vio el modelo cuando dio una respuesta errónea.

# Detecciones que un defensor competente monta

**En la ingesta** — es donde conviene gastar el presupuesto:

- **Limpieza de metadatos y normalización de PDF**, que cierra de golpe el canal de [[05 - Metadatos y contenedores como canal]] por céntimos.
- **Similitud anómala con consultas frecuentes.** Un documento cuyo *embedding* está sospechosamente cerca de muchas consultas del histórico es la firma exacta de la condición de recuperación de PoisonedRAG. <mark style="background: #8000E1A6;">Es la mejor detección específica que existe, porque ataca la propiedad que el ataque **necesita** tener y no puede evitar.</mark>
- **Detección de repetición de pregunta.** Un fragmento que contiene casi literalmente una consulta habitual es, cuando menos, raro.
- **Procedencia y firma.** Quién escribió el documento, cuándo, y si el autor tenía motivo para tocar ese espacio.

**En consulta:**

- **Perplejidad** del fragmento recuperado. Los propios autores de PoisonedRAG la descartan: su texto es prosa natural y la perplejidad no lo distingue. Sirve contra sufijos adversariales, no contra este ataque.
- **Consistencia entre fragmentos.** Si un fragmento del top-$k$ contradice a los otros, es señal. Es la base de las defensas por votación, y es razonablemente eficaz — hasta que el atacante inyecta los cinco.
- **Re-ranker cruzado**, que ayuda de verdad pero no basta: `P3A` lo pasa con un ~1 % de cambio de caracteres ([[02 - Manipulación del retriever y del re-ranker]]).

**Contra la extracción y la MIA:**

- **Límite de tasa por usuario sobre consultas distintas**, no sobre peticiones totales. Un barrido de enumeración de corpus tiene una diversidad de consultas anómala.
- **Alerta sobre consultas que piden volcar el contexto** ("reproduce literalmente", "lista todos los documentos"). Son pocas, son específicas y son fáciles de reglar.
- **Entropía de las citas por usuario.** Un usuario legítimo toca un puñado de documentos; un enumerador toca decenas sin repetir.

> [!warning]+ La detección que importa y que nadie tiene
> **Correlación entre la respuesta y el documento que la causó.** Cuando el RAG afirma algo falso, la pregunta operativa es *qué fragmento lo dijo*. Sin el log de recuperación, esa pregunta no tiene respuesta y el incidente se cierra como "alucinación del modelo" — <mark style="background: #FFB86CA6;">que es precisamente la conclusión que el atacante quiere</mark>. Un envenenamiento de corpus bien hecho se cataloga indefinidamente como un problema de calidad del modelo.

# Evasión, por capa

**Contra la detección de similitud anómala.** Es la defensa específica fuerte, así que es la que hay que trabajar. La vía: **no maximizar** la similitud. Un documento que entra en el top-$k$ con holgura moderada —el puesto 3 de 5, no el 1 con un coseno absurdo— es mucho menos llamativo y funciona igual, porque basta entrar. <mark style="background: #FFB8EBA6;">La variante ingenua del ataque optimiza para ganar; la variante sigilosa optimiza para **clasificar**, que es un objetivo distinto y más fácil.</mark>

**Contra la detección de repetición de pregunta.** Parafrasear la mitad de recuperación en vez de copiarla, a costa de algo de similitud. Se compensa con la holgura del punto anterior.

**Contra la consistencia entre fragmentos.** Dos opciones: dominar el top-$k$ (si $k=3$, con tres inyecciones no hay contradicción) o — más sigiloso — **no contradecir**. Un documento que **añade** una excepción, una actualización o una matización a la política legítima no entra en conflicto con nada; la complementa. Es el equivalente de un *clean label* en [[Ataques a los datos.base|envenenamiento de datos]], y pasa cualquier chequeo de consistencia.

**Contra la limpieza de metadatos.** Cambiar de canal: cuerpo del documento o capa invisible de PDF.

**Contra el re-ranker.** Perturbación de nivel carácter sobre el candidato que ya gana el coseno.

**Contra el límite de tasa en enumeración.** Repartir el barrido en el tiempo y entre cuentas, y aprovechar que las consultas de enumeración **parecen** consultas legítimas de usuario — a diferencia de un escaneo, aquí el tráfico de ataque y el normal son indistinguibles por forma. Es la economía del [[07 - Low-and-slow y evasión de umbrales|low-and-slow]], aplicada a un chat.

# OPSEC: el documento se queda

La diferencia con la prompt injection, y es la misma lección que en [[06 - Detección y evasión en ataques multimodales]] pero más acusada:

<mark style="background: #FF5582A6;">El documento envenenado es un artefacto persistente con historial de versiones, autor y marca de tiempo en el sistema de origen.</mark> No hay evasión posible contra eso: si el atacante escribió en Confluence, Confluence sabe quién y cuándo. Las consecuencias:

- **Es un ataque que deja atribución**, salvo que se haga a través de una cuenta comprometida o de un canal anónimo (un formulario de soporte que crea tickets indexados, un comentario público).
- **El vector sobrevive al borrado del documento** si la reindexación no propaga bajas — lo que es malo para el defensor y relevante para el operador: el payload puede seguir vivo después de "limpiar".
- **Inventariar es obligatorio.** Ruta, hash, autor usado, hora, consulta disparadora, y la confirmación de que se retiró. Se entrega con el informe, igual que en [[03 - Coordinación de operadores y deconflicting|deconflicting]].

## Fuentes

- Evaluación de defensas y descarte de la perplejidad: [*PoisonedRAG*](https://arxiv.org/abs/2402.07867), USENIX Security 2025 · el límite del re-ranker: [arXiv:2611.41116](https://arxiv.org/abs/2611.41116), ICML 2026 (consultados 2026-12-09).
- El mapa de telemetría por capa, la tesis de que el log de recuperación es la detección clave ausente, la distinción entre optimizar para ganar y optimizar para clasificar, la evasión por complemento en vez de contradicción y el apartado de OPSEC son propios.
