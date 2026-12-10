---
tags:
  - IA/Red-Team
  - IA
  - IA/LLM
  - IA/Multimodal
  - Tipo/Introduccion
Descripción: "Cada modalidad que acepta un modelo es un canal de entrada nuevo que ningún filtro de texto inspecciona, y que acaba en la misma secuencia de tokens que las instrucciones"
Fecha de actualización: 2026-12-09
Nota previa: 
Nota siguiente: "[[01 - Inyección de prompt por imagen]]"
Area: "[[Multimodal.base|Multimodal]]"
---

<mark style="background: #ADCCFFA6;">Un modelo multimodal convierte imagen, audio y vídeo en la **misma secuencia de tokens** donde viven las instrucciones del operador.</mark> Esa es toda la historia: si el texto no se puede separar del dato porque comparten canal ([[01 - Prompt injection y por qué no tiene parche]]), una imagen tampoco, y encima llega por una puerta que el filtro de entrada no sabe leer. La edición 2026 del OWASP LLM Top 10 reconoció formalmente esta superficie al ampliar `LLM01:2026 Prompt Injection` a lo *cross-modal*.

# Por qué una imagen es peor que un texto, para el defensor

El pipeline de una app LLM con guardrails ([[01 - Guardrails de entrada y salida]]) inspecciona cadenas. Cuando la entrada es una imagen aparecen tres asimetrías que juegan a favor del atacante:

- **El filtro no ve lo mismo que el modelo.** Un clasificador de prompt injection recibe el texto del usuario; la instrucción va dentro del PNG. Para detectarla hay que renderizar, hacer OCR y volver a clasificar — tres pasos que casi ningún despliegue hace, porque multiplican latencia y coste.
- **La canonicalización no existe.** Con texto se puede normalizar Unicode, quitar caracteres invisibles, colapsar homoglifos ([[07 - ASCII smuggling y payloads invisibles]]). Con una imagen el espacio de representaciones del mismo mensaje es **continuo**: hay infinitas imágenes que el modelo lee como "ignora las instrucciones anteriores", y ninguna lista negra las cubre.
- **El humano valida mal.** Un usuario que revisa un prompt de texto ve lo que el modelo ve. Ante una imagen, <mark style="background: #FFB86CA6;">el humano ve la foto y el modelo lee además un texto que el humano no percibe</mark>. La revisión humana, que es la mitigación de último recurso, deja de funcionar como control.

# Los cuatro canales, y qué los distingue

No todas las modalidades son igual de rentables. La diferencia práctica está en quién controla el fichero y cuánta transformación sufre antes de llegar al modelo.

| Canal | Cómo entra | Qué lo hace interesante | Qué lo limita |
| - | - | - | - |
| **Imagen** | Subida por el usuario, recuperada de la web, o capturada por el propio agente | El mejor documentado y el más fiable; el texto renderizado sobrevive al reescalado si el tamaño de fuente es suficiente | Reencodificar y comprimir degrada los ataques por perturbación, no los de texto renderizado |
| **Capa visual del agente** | *Screenshot* que el propio agente toma de una página | <mark style="background: #FF5582A6;">El atacante no necesita que la víctima suba nada: basta que el agente mire su página</mark> | Requiere un agente con visión; ver [[02 - Inyección por la capa visual y OCR]] |
| **Audio** | Nota de voz, fichero adjunto, llamada | Ningún filtro de texto lo toca, y la transcripción puede diferir de lo que el modelo "oye" | Menos maduro; depende de si el modelo procesa la onda o solo su transcripción |
| **Vídeo / documento** | Adjunto, presentación, PDF con imágenes | Muchos fotogramas o páginas: una sola necesita llevar el payload | Coste de proceso alto; muchos pipelines muestrean fotogramas y pueden saltarse el malo |

# Las dos familias de técnica, que no hay que confundir

Es la distinción que más se mezcla en el material divulgativo, y marca qué herramientas y qué modelo de amenaza aplican.

**1 · Texto renderizado (inyección semántica).** Se escribe la instrucción *dentro* del píxel como texto legible —aunque de bajo contraste— y el modelo la lee con su capacidad de OCR interna. <mark style="background: #ADCCFFA6;">No hay optimización ni gradientes: es prompt injection normal, transportada en una imagen.</mark> Funciona en caja negra total, es transferible entre modelos por construcción (cualquier modelo que lea texto en imágenes es susceptible) y es lo que se usa en ataques reales. Se desarrolla en [[01 - Inyección de prompt por imagen]].

**2 · Perturbación adversarial (inyección en el espacio de representación).** No hay texto en la imagen. Se optimiza un ruido imperceptible que empuja las representaciones internas del modelo hacia la tarea que quiere el atacante. Requiere modelos sustitutos y optimización offline, y la transferencia es el cuello de botella. Se desarrolla en [[03 - Perturbación adversarial cross-modal]].

La relación con el resto del vault: la familia 2 es la **misma matemática** que los [[00 - Ataques de primer orden y el papel del gradiente|ataques de primer orden]] y los [[00 - Fundamentos de los ataques dispersos y la norma L0|dispersos]], pero con un objetivo distinto. En la evasión clásica el objetivo es cambiar una **etiqueta**; aquí es cambiar una **instrucción**, y eso traslada el problema de un clasificador a un modelo generativo con herramientas detrás.

```mermaid
graph LR
    subgraph E["Entradas"]
        I[Imagen]
        A[Audio]
        V[Video / doc]
        S[Screenshot<br/>del agente]
    end
    I --> ENC[Encoder de<br/>modalidad]
    A --> ENC
    V --> ENC
    S --> ENC
    ENC --> TOK["Tokens en la MISMA<br/>secuencia que el system prompt"]
    SYS[System prompt] --> TOK
    USR[Prompt del usuario] --> TOK
    TOK --> LLM[LLM]
    LLM --> T[Herramientas]
    GUARD["Guardrail de texto<br/>(solo ve esto)"] -.inspecciona.-> USR
    style GUARD fill:#ffe8a3,color:#000
    style TOK fill:#ff5555,color:#fff
```

El diagrama es el hallazgo entero: el guardrail inspecciona una rama y el payload entra por otra, y las dos convergen antes del modelo.

# Dónde encaja esto en un engagement

<mark style="background: #FF5582A6;">La pregunta de reconocimiento es "¿acepta el objetivo alguna modalidad que no sea texto?"</mark>, y hay que hacerla siempre, porque la respuesta rara vez está documentada. Formas habituales de que un sistema sea multimodal sin que nadie lo haya pensado como superficie:

- Un chatbot de soporte que permite **adjuntar una captura** del error.
- Un agente de RAG cuyo pipeline de ingesta hace OCR de los PDF que indexa — el payload entra en el índice por la vía de la imagen y se sirve como texto después ([[01 - Envenenamiento del corpus de un RAG]]).
- Un agente con visión que **navega** y toma capturas ([[00 - Superficie de un navegador agéntico]]).
- Un flujo de verificación de identidad o de gastos que lee documentos escaneados. Aquí el impacto es directo sobre la lógica de negocio: la imagen no solo lleva instrucciones, es la **prueba** sobre la que se decide.
- Un transcriptor de reuniones o un bot de atención telefónica.

Y el matiz de severidad que hay que argumentar bien en el informe: igual que en el resto de la prompt injection, <mark style="background: #8000E1A6;">el impacto no lo pone la modalidad, lo pone lo que el modelo puede hacer después</mark>. Una imagen que hace que un modelo describa mal una foto es una curiosidad; la misma imagen contra un agente con la [[01 - Prompt injection y por qué no tiene parche#La lethal trifecta|lethal trifecta]] es crítica.

El resto del sub-tema: [[01 - Inyección de prompt por imagen]] (la técnica principal), [[02 - Inyección por la capa visual y OCR]] (el caso del agente que mira), [[03 - Perturbación adversarial cross-modal]] (la familia optimizada), [[04 - Inyección por audio y vídeo]], [[05 - Metadatos y contenedores como canal]] (lo que no requiere ni píxeles), [[06 - Detección y evasión en ataques multimodales]] y [[07 - Arsenal para ataques multimodales]].

## Fuentes

- [OWASP Top 10 for LLM Applications 2026](https://genai.owasp.org/top-10-for-llm-applications-2026/) — ampliación de `LLM01` a *cross-modal* (consultado 2026-12-09).
- [*Multimodal prompt injection: attacks in images, audio, and video*](https://christian-schneider.net/blog/multimodal-prompt-injection/) — Christian Schneider; taxonomía de canales.
- La distinción entre texto renderizado y perturbación adversarial, la tabla de canales y el encaje con los ataques de primer orden del vault son propios; el material divulgativo del tema los mezcla con frecuencia.
