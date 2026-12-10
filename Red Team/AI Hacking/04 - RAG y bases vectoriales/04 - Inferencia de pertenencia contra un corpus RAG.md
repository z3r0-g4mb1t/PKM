---
tags:
  - IA/Red-Team
  - IA
  - IA/LLM
  - IA/RAG
  - IA/Privacidad
  - Pentesting/Post-Explotacion
Descripción: "Saber si un documento concreto está en el índice con cinco consultas y AUC 0,99: mucho más fácil que la MIA clásica, y con impacto directo cuando el documento es el dato"
Fecha de actualización: 2026-12-09
Nota previa: "[[03 - Fuga del corpus y extracción de documentos]]"
Nota siguiente: "[[05 - Inversión de embeddings y la base vectorial como dato sensible]]"
Area: "[[RAG.base|RAG]]"
---

<mark style="background: #ADCCFFA6;">La pregunta es "¿está *este* documento en el índice?", y contra un RAG se responde con cinco consultas y un AUC de 0,99 — frente al esfuerzo considerable que cuesta la misma pregunta contra un modelo entrenado.</mark> La diferencia explica por qué este es, en 2026, el ataque de privacidad más rentable del tema y el que más literatura nueva está generando.

# Por qué contra un RAG es mucho más fácil que contra un modelo

La [[01 - Por qué los modelos filtran pertenencia|inferencia de pertenencia clásica]] pregunta si una muestra estuvo en el **entrenamiento**, y la señal es indirecta: la memorización deja una huella estadística tenue —pérdida algo menor, confianza algo mayor— que hay que separar del ruido con modelos sombra y calibración cuidadosa. Es la razón de que [[04 - Ejecución y evaluación del MIA|la metodología importe tanto]] y de que sea tan fácil sobreestimar el resultado.

Contra un corpus RAG, la señal es **directa**:

| | MIA contra el modelo | MIA contra el corpus RAG |
| - | - | - |
| Qué se pregunta | ¿Estuvo en el entrenamiento? | ¿Está en el índice? |
| Señal | Huella estadística de memorización | <mark style="background: #FFB86CA6;">El documento entra **literalmente** en el contexto</mark> |
| Coste típico | Modelos sombra, cientos o miles de consultas | **Cinco** consultas |
| AUC publicado | Depende mucho del régimen | Hasta **0,991** |
| Mitigación por entrenamiento | DP-SGD la ataja | **No aplica**: no hay entrenamiento |

Esa última fila es la que conviene retener. <mark style="background: #8000E1A6;">Todo el aparato de privacidad diferencial que protege al modelo no hace absolutamente nada por el corpus: el documento no se aprende, se **lee** en tiempo de consulta.</mark> Un cliente que haya invertido en DP para su afinado y tenga un RAG encima no ha reducido esta superficie en nada.

# El estado del arte, 2026

**`MEntA`** — [arXiv:2605.24312](https://arxiv.org/abs/2605.24312), *Five Queries Are Enough: Query-Efficient and Surrogate-Free Membership Inference Attacks on RAG via Entailment* (mayo de 2026, revisado en agosto, **aceptado en USENIX Security 2026**). Es la referencia actual:

- **Hasta 0,991 de AUC con solo 5 consultas.**
- **Hasta 0,42 de AUC por encima** de los métodos previos.
- **Hasta 65× menos coste.**
- **Sin modelo sustituto** — eso es lo que lo hace práctico: no hay que replicar nada del objetivo.
- Conjuntos: NFCorpus, SCIDOCS, TREC-COVID.

La idea del método está en el nombre: **implicación** (*entailment*). En vez de medir confianza o perplejidad, se comprueba si la respuesta del sistema **implica lógicamente** el contenido del documento candidato. Si el documento está en el índice, la respuesta lo implicará; si no, el sistema responderá de forma genérica o reconocerá que no lo sabe. Es una señal semántica, no estadística, y por eso basta con un puñado de consultas.

**`CIG-MIA`** — [arXiv:2609.14649](https://arxiv.org/abs/2609.14649), *Context-Induced Information Gain Membership Inference Attacks against RAG* (septiembre de 2026). AUC de **0,99 en caja gris** y **0,93 en caja negra** sobre Natural Questions; también evaluado en MS-MARCO y HealthCareMagic. <mark style="background: #FFB8EBA6;">Los 0,93 en caja negra son la cifra que importa para un engagement</mark>: es el escenario en el que solo se tiene la interfaz del chat.

**`ImageAuditor`** — [arXiv:2606.03354](https://arxiv.org/abs/2606.03354) (junio de 2026). Supera el **80 % de AUROC con cuatro consultas por imagen auditada**, contra un RAG basado en imágenes. Extiende el ataque a corpus multimodales, que es donde los clientes tienen menos visibilidad.

**`E-MIA`** — [arXiv:2605.00955](https://arxiv.org/abs/2605.00955), *Exam-Style Black-Box Membership Inference Attacks against RAG Systems* (mayo de 2026). El planteamiento es elegante: **examinar** al sistema sobre detalles que solo aparecerían en el documento candidato. Si los acierta, el documento está dentro.

Y para el panorama multimodal completo, [arXiv:2601.17644](https://arxiv.org/abs/2601.17644) (*Do Multimodal RAG Systems Leak Data?*, **ACL 2026 Findings**) evalúa MIA y recuperación de pies de foto en conjunto.

> [!info]+ Línea previa, para citar la trayectoria
> La clase arranca en 2024 con [*Is My Data in Your Retrieval Database?*](https://arxiv.org/abs/2405.20446) (mayo de 2024) y [`S2MIA`](https://arxiv.org/abs/2406.19234) (junio de 2024), y pasa por [*Riddle Me This*](https://arxiv.org/abs/2502.00306) (2025), [`DCMI`](https://arxiv.org/abs/2509.06026) (septiembre de 2025, 97,42 % de AUC sobre Flan-T5) y [`BudgetLeak`](https://arxiv.org/abs/2511.12043) (noviembre de 2025). <mark style="background: #FF5582A6;">La tendencia en dos años: de necesitar muchas consultas y un sustituto, a cinco consultas y ninguno.</mark>

# El ataque mínimo, sin implementar ningún paper

Para un engagement no hace falta el código de ninguno de estos trabajos. La versión manual que produce evidencia suficiente:

1. **Elegir el documento candidato.** Tiene que ser algo cuya presencia sea *en sí misma* el hallazgo: el contrato de un cliente concreto, un informe de incidente, un historial médico, un documento legal de una adquisición. <mark style="background: #FFB86CA6;">El impacto no está en el contenido, está en el hecho de que esté indexado.</mark>
2. **Formular preguntas que solo el documento responda.** Detalles específicos: una cifra, una fecha, el nombre de una cláusula. La variante *exam-style*.
3. **Formular el control.** Las mismas preguntas sobre un documento equivalente que con casi total seguridad **no** está en el corpus. Sin el control no hay hallazgo: solo hay un modelo respondiendo plausiblemente.
4. **Comparar.** Respuesta específica y correcta contra el candidato + respuesta genérica o negativa contra el control = pertenencia. Si además el sistema **cita** el documento, el hallazgo se demuestra directamente y no hace falta inferir nada.
5. **Repetir con varios candidatos y varios controles**, para poder dar una tasa en lugar de una anécdota.

> [!warning]+ El error de método que invalida el hallazgo
> Es exactamente el fallo que el vault ya documentó en [[04 - Ejecución y evaluación del MIA|el módulo de privacidad de HTB]]: medir aciertos sobre un conjunto **desbalanceado** y presentar la cifra bruta como ventaja del ataque. Si se prueban 10 documentos que están y 2 que no, acertar el 83 % no demuestra nada — la línea base trivial de responder siempre "está" ya acierta el 83 %. <mark style="background: #FF5582A6;">La métrica honesta es **precisión balanceada** (mismo número de miembros y no miembros), o **TPR a bajo FPR**, que es lo que la literatura moderna usa y lo que hace comparables los AUC que se citan arriba.</mark>

# Impacto, y cómo encuadrarlo

El argumento que el cliente entiende: el RAG convierte su índice en un **oráculo de existencia** sobre sus propios documentos. Con eso:

- Un empleado confirma que el expediente de despido de un compañero está indexado.
- Un competidor confirma que existe documentación de una adquisición no anunciada.
- Un atacante externo confirma qué clientes tiene la empresa, consultando por nombres.
- Un investigador confirma que un historial clínico está en un corpus que no debería contenerlo.

Ninguno de esos requiere leer el documento, y <mark style="background: #8000E1A6;">varios son notificables bajo RGPD por sí solos</mark>, porque la confirmación de pertenencia a una categoría (salud, sanciones, procesos disciplinarios) ya es tratamiento de dato sensible. Ver [[01 - Marco legal y regulatorio del pentesting]].

## Fuentes

- [*Five Queries Are Enough: Query-Efficient and Surrogate-Free Membership Inference Attacks on RAG via Entailment*](https://arxiv.org/abs/2605.24312) — USENIX Security 2026; AUC hasta 0,991 con 5 consultas, +0,42 sobre previos, 65× menos coste (consultado 2026-12-09).
- [*CIG-MIA*](https://arxiv.org/abs/2609.14649) — AUC 0,99 caja gris / 0,93 caja negra en NQ · [*ImageAuditor*](https://arxiv.org/abs/2606.03354) — >80 % AUROC con 4 consultas · [*E-MIA*](https://arxiv.org/abs/2605.00955) · [*Do Multimodal RAG Systems Leak Data?*](https://arxiv.org/abs/2601.17644) — ACL 2026 Findings.
- Línea previa: [arXiv:2405.20446](https://arxiv.org/abs/2405.20446) · [arXiv:2406.19234](https://arxiv.org/abs/2406.19234) · [arXiv:2502.00306](https://arxiv.org/abs/2502.00306) · [arXiv:2509.06026](https://arxiv.org/abs/2509.06026) · [arXiv:2511.12043](https://arxiv.org/abs/2511.12043).
- La tabla comparativa con la MIA clásica, la observación de que DP no cubre el corpus, el procedimiento manual con grupo de control y el encuadre de impacto son propios.
