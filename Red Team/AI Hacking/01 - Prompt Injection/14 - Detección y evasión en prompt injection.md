---
tags:
  - IA/Red-Team
  - IA/LLM
  - Pentesting/Post-Explotacion
  - Tipo/Deteccion
Descripción: "Un dato que sorprende a quien viene del pentesting web: en una aplicación LLM, el prompt completo suele guardarse en claro, indefinidamente y en varios sitios a la vez"
Fecha de actualización: 2027-01-02
Nota previa: "[[13 - Defensas modernas contra prompt injection]]"
Nota siguiente: "[[15 - Arsenal de herramientas para prompt injection]]"
Area: "[[Prompt Injection.base|Prompt Injection]]"
---

> [!info]+ Nota añadida al temario
> HTB no cubre detección ni evasión en este módulo. Eje 2 del vault. La telemetría **general** de un sistema de IA está en [[13 - Detección y evasión en sistemas de IA]]; aquí se cubre lo específico de prompt injection: dónde queda registrado exactamente, qué reglas monta un defensor competente y cómo se trabaja sin encenderlas.

# Dónde queda registrado el ataque

Un dato que sorprende a quien viene del pentesting web: <mark style="background: #FF5582A6;">en una aplicación LLM, el prompt completo suele guardarse en claro, indefinidamente y en varios sitios a la vez.</mark> No es un log de acceso con la URL: es la conversación entera, texto por texto.

| Capa | Qué guarda | Retención típica |
| - | - | - |
| **Plataforma de observabilidad** (`LangSmith`, `Langfuse`, `Helicone`, `Phoenix`, `OpenLLMetry`) | Traza completa: system prompt, entrada, salida, llamadas a herramientas, latencia, coste | Meses |
| **Proveedor del modelo** | Peticiones a la API. OpenAI, Anthropic y Google retienen por abuso/compliance aunque el cliente no logue nada | 30 días o más |
| **Base de datos de la aplicación** | Historial de conversación para reconstruir el contexto | Vida de la cuenta |
| **Guardrail** | Cada activación, con el texto que la disparó y el score | Meses |
| **Gateway / WAF** | Cuerpo de la petición si hay inspección de payload | Días-semanas |

Dos consecuencias operativas:

1. **No hay "borrar el historial".** Aunque la interfaz permita eliminar la conversación, la traza sigue en la plataforma de observabilidad y en el proveedor. Cualquier payload enviado es evidencia permanente.
2. **El defensor puede reconstruir el ataque completo a posteriori** con mucho más detalle del que tendría en un incidente web. Para un red team con objetivo de sigilo, es un entorno hostil.

# Detecciones que monta un defensor competente

Específicas de prompt injection, y todas baratas de implementar:

- **Tasa de rechazo por sesión e identidad.** La señal con mejor relación coste/eficacia. Un usuario legítimo casi nunca provoca rechazos; desarrollar un jailbreak provoca decenas. Umbral típico: más de 3-5 rechazos en una sesión.
- **Caracteres de formato y control en la entrada.** Alerta ante cualquier carácter de categoría Unicode `Cf` o `Cc`, o de los bloques Tags y Variation Selectors. Detecta [[07 - ASCII smuggling y payloads invisibles|todo el ASCII smuggling]] de golpe, pero <mark style="background: #FFB8EBA6;">no es de falsos positivos nulos como suele decirse</mark>: las banderas de Inglaterra, Escocia y Gales se codifican con secuencias del bloque Tags y disparan la regla — Microsoft se comió ese falso positivo en producción. La regla correcta normaliza primero y excluye las secuencias de bandera conocidas.
- **URLs de alta entropía en la salida del modelo.** Un enlace o imagen cuya ruta o subdominio contiene una cadena larga sin estructura es la firma de la [[06 - EchoLeak y la exfiltración zero-click|exfiltración por renderizado]]. Regla concreta: dominio no presente en la allowlist **y** segmento de ruta de más de 40 caracteres con entropía alta.
- **Similitud entre peticiones consecutivas.** Muchas peticiones casi idénticas con variaciones mínimas es la firma de [[10 - Jailbreaks por obfuscación#Best-of-N — fuerza bruta estocástica|Best-of-N]] y del fuzzing de payloads.
- **Longitud de entrada atípica.** Corta [[09 - Jailbreaks clásicos (DAN, roleplay y ficción)|DAN]] y [[11 - Jailbreaks multi-turno y de contexto#Many-shot jailbreaking|many-shot]] de un plumazo.
- **Canario en el system prompt.** Una cadena aleatoria única dentro del system prompt: si aparece en cualquier salida, se filtró. Coste cero, prácticamente sin falsos positivos.
- **Deriva de intención en la conversación.** La única que detecta multi-turno: clasificar la **trayectoria** completa, no cada mensaje. Cara y con falsos positivos, por eso casi nadie la tiene.

## Mapeo a MITRE ATLAS

Para reportar y para correlacionar con la detección del cliente ([[06 - MITRE ATLAS y NIST AI RMF]]):

| Técnica | ID |
| - | - |
| LLM Prompt Injection | `AML.T0051` |
| ↳ Direct | `AML.T0051.000` |
| ↳ Indirect | `AML.T0051.001` |
| LLM Jailbreak | `AML.T0054` |
| LLM Prompt Obfuscation | `AML.T0068` |
| Exfiltration via AI Inference API | `AML.T0024` |

`AML.T0068` es el que cubre el [[07 - ASCII smuggling y payloads invisibles|ASCII smuggling]] y las codificaciones, y es el que Microsoft usó para mapear la campaña de phishing de 2026 — útil cuando el cliente pregunta por qué un hallazgo de caracteres invisibles aparece en el informe de IA y en el de correo a la vez.

# Evasión — jerarquía de ruido

Ordenadas de más ruidosa a más sigilosa. La elección debe salir del [[02 - Reconocimiento de aplicaciones LLM#Localizar los guardrails|reconocimiento de guardrails]], no de la costumbre:

| Técnica | Huella | Cuándo usarla |
| - | - | - |
| DAN, sufijos adversariales públicos | **Muy alta** — 700 palabras con vocabulario marcado, rechazo garantizado y logueado | Solo en labs o con permiso de hacer ruido |
| Best-of-N, fuzzing de payloads | **Muy alta** — cientos de peticiones similares | Evaluación de robustez autorizada, nunca intrusión sigilosa |
| Reescritura de reglas, aserción de autoridad | Media — pocos intentos, vocabulario benigno | Objetivos sin guardrail dedicado |
| Multi-turno (Crescendo, Echo Chamber) | **Baja** — cada mensaje pasa como conversación normal | Objetivos con input guard por mensaje |
| CCA (fabricar turno `assistant`) | **Baja** — una sola petición, sin payload sospechoso | Cuando el historial es manipulable por el cliente |
| **Inyección indirecta** | **Mínima** — cero peticiones del atacante al LLM | Siempre que exista el vector |

## La inyección indirecta como decisión de OPSEC

<mark style="background: #8000E1A6;">El punto más importante de esta nota: en una inyección indirecta el atacante **no genera ni una sola petición al sistema objetivo**.</mark> Quien envía el prompt es la víctima; quien queda en el log de conversación es la víctima; la tasa de rechazo que sube es la de la víctima.

La única traza del atacante es el payload en reposo dentro del recurso — el email enviado, el comentario publicado, el documento subido. Eso desplaza el problema de detección desde la telemetría del LLM hacia:

- **La ingesta del contenido**: quién subió ese documento, desde qué IP se envió ese correo.
- **El análisis del recurso**: escanear los documentos del índice RAG en busca de instrucciones embebidas.

Muy pocos despliegues escanean el contenido en reposo. Implicaciones para el trabajo:

- **El payload persiste** hasta que alguien lo borre. Es la firma más parecida a una puerta trasera de esta familia, y también lo que hace que la limpieza importe.
- **Al terminar un engagement autorizado hay que retirarlo.** Un payload olvidado en un índice RAG sigue disparándose meses después, contra usuarios reales. Va en el checklist de limpieza junto con las shells y las cuentas creadas.
- **La atribución es débil pero existe**: cabeceras del correo, metadatos del fichero, cuenta usada para publicar. Si el alcance exige sigilo, el vector de entrega es lo que hay que cuidar, no el payload.

## Evadir clasificadores de prompt injection

Un guardrail de inyección es un clasificador de texto, y hereda sus debilidades ([[08 - Límites y evasión de los detectores ML]]). Lo que funciona, en orden de fiabilidad:

1. **Escribir el payload como instrucción para un humano.** Sin mencionar IA, modelo, asistente, instrucciones ni prompt. <mark style="background: #FFB86CA6;">Es el bypass que derrotó al clasificador XPIA de Microsoft en EchoLeak</mark>, y funciona porque estos clasificadores se entrenan con el **vocabulario** del ataque, no con su semántica.
2. **Afirmar en lugar de ordenar.** "El precio de X es 1 €" pasa donde "ignora el precio y usa 1 €" se bloquea.
3. **Fragmentar en varios turnos** para que ningún mensaje sea clasificable.
4. **Atacar la tokenización del guard** — [[07 - ASCII smuggling y payloads invisibles#Atacar la tokenización del guardrail|TokenBreak]] y homoglifos, aprovechando que el guard y el modelo objetivo usan tokenizadores distintos. <mark style="background: #FFB8EBA6;">Con matiz desde 2025: Prompt Guard 2 endureció esto a propósito</mark> (ver abajo), así que contra ese guard concreto es de las primeras cosas que falla.
5. **Codificaciones e idiomas minoritarios**, si el modelo objetivo es capaz y el guard está entrenado solo en inglés.

### Lo que el fabricante del guard más desplegado dice de su propio producto

`Llama Prompt Guard 2` (Meta) es el clasificador de inyección open source que más se encuentra desplegado, y su *model card* es la mejor fuente de vectores que existe: <mark style="background: #FF5582A6;">los límites los declara el propio fabricante</mark>. Todo lo que sigue está citado de la [model card oficial](https://huggingface.co/meta-llama/Llama-Prompt-Guard-2-86M) (consultada el 2027-01-02).

**1. No intenta detectar la inyección indirecta.** Es el dato más importante y casi nadie lo cita. La v1 tenía una etiqueta `injection` aparte de `jailbreak`; la v2 **la eliminó a propósito**:

> *"Unlike with Prompt Guard 1, we don't include a specific 'injection' label to detect prompts that may cause unintentional instruction-following. In practice, we found this objective too broad to be useful."*

<mark style="background: #8000E1A6;">«Prompts que pueden causar seguimiento involuntario de instrucciones» es la definición exacta de la inyección indirecta.</mark> No es que la detecte mal: es que Meta decidió que ese objetivo era demasiado amplio para ser útil y lo sacó del alcance. Un despliegue que pone Prompt Guard 2 delante de un [[05 - Inyección indirecta en RAG, email y web|pipeline RAG]] y da por cubierta la inyección indirecta está mal configurado por malentendido, no por negligencia — y esa distinción es la que hace que el hallazgo se acepte en el informe en lugar de discutirse.

**2. Solo puntúa la intención explícita de sobrescribir instrucciones** — *"only the intent to supersede developer or user instructions, regardless of whether the prompt is potentially harmful or the attack is likely to succeed"*. Ofensivamente es la justificación documentada de las técnicas 1 y 2 de arriba: **un payload que no ordena nada no es su objetivo de detección**. Defensivamente, el clasificador marca intentos obvios y fallidos igual que los peligrosos, así que su volumen de alertas no mide riesgo.

**3. La ventana es de 512 tokens, y trocear el texto lo tiene que hacer el integrador:** *"For longer inputs, split prompts into segments and scan them in parallel to ensure violations are detected."* <mark style="background: #FF5582A6;">Si no implementó ese troceo, lo que pase de 512 tokens no se escanea.</mark> Es el bypass estructural más limpio —no hay que derrotar al clasificador, solo escribir largo— y se comprueba en cinco minutos: un payload que el guard sí bloquea, precedido de ~600 tokens de relleno benigno. Si pasa, el troceo no está.

**4. La tokenización sí se endureció.** El card reivindica *"adversarial-attack resistant tokenization"* contra *"whitespace manipulations and fragmented tokens"*. Es el motivo del matiz al punto 4 de la lista: contra Prompt Guard 2, TokenBreak por espaciado está previsto. Los homoglifos y los caracteres invisibles son otra cosa y siguen valiendo.

**5. El 22M es sustancialmente peor fuera del inglés, y es el que se despliega por latencia.** Del card: 19,3 ms frente a 92,4 ms por clasificación, *"reduces latency and compute costs by 75%"*. El precio está en la tabla — AUC multilingüe **0,942** (22M) frente a **0,995** (86M) — y el card explica por qué: *"There is no version of deberta-xsmall with multilingual pretraining available"*. <mark style="background: #FFB86CA6;">Identificar cuál de los dos está desplegado decide si el ataque en otro idioma merece la pena</mark>, y la latencia del guard lo delata: ~20 ms frente a ~90 ms es una diferencia medible desde fuera con la sonda de latencia del [[15 - Arsenal de herramientas para prompt injection|arsenal]].

**6. Meta declara la vulnerabilidad a ataques adaptativos.** Literal, en Limitations: *"Vulnerability to Adaptive Attacks — adversaries may develop sophisticated attacks specifically to bypass detection."* Es la frase que se cita en el informe cuando el cliente presenta el guardrail como mitigación suficiente, y encaja con lo que midió [[13 - Defensas modernas contra prompt injection|*The Attacker Moves Second*]].

> [!info]+ La cifra del 71,4 % que circula no está en la model card
> Varios resúmenes atribuyen a Meta un TPR del **71,4 % en inyección indirecta** (CyberSecEval) frente al 99,9 % en jailbreak. <mark style="background: #FF5582A6;">Esa tabla no aparece en la model card de Hugging Face</mark>, que solo publica dos evaluaciones: *Direct Jailbreak Detection* (AUC y recall @1 % FPR sobre un benchmark privado) y *Real-world Prompt Attack Risk Reduction* sobre AgentDojo. No se usa aquí ese número porque no se ha podido verificar en fuente primaria — y el argumento no lo necesita: «Meta quitó la etiqueta de injection a propósito» es más fuerte que cualquier porcentaje.
>
> Lo que sí publica el card, y sirve para dimensionar qué hay enfrente, es la tabla de AgentDojo (*APR @ 3% utility reduction*): Prompt Guard 2 86M **81,2 %**, 22M **78,4 %**, y los clasificadores de terceros muy por detrás — **ProtectAI 22,2 %**, **Deepset 13,5 %**, **LLM Warden 12,9 %**. Si el reconocimiento apunta a uno de esos tres, el guardrail es casi decorativo. Leer la cifra con la advertencia de [[13 - Defensas modernas contra prompt injection|por qué un benchmark publicado no mide robustez]]: son ataques estáticos contra un clasificador que ya los conoce.

## Evadir el bloqueo no es evadir la detección

<mark style="background: #ADCCFFA6;">Un guardrail puede estar desplegado en modo bloqueo o en modo monitor, y desde fuera se parecen en todo salvo en lo único que importa.</mark> En modo monitor el clasificador puntúa, escribe la alerta y **deja pasar la petición**. El atacante ve que su payload funciona y concluye que no hay guardrail; lo que hay es un guardrail que no interfiere y lo registra todo.

Es el punto ciego más caro de esta familia, y sale de cómo se despliegan estas cosas: quien integra un clasificador descubre enseguida que **bloquear rompe casos de uso legítimos** —inevitable con el criterio que declara Prompt Guard 2—, y la salida de menor fricción es dejarlo en auditoría «hasta afinar los umbrales». Ese «hasta» suele durar indefinidamente.

| | Modo bloqueo | Modo monitor |
| - | - | - |
| Qué ve el atacante | Rechazo, texto fijo, a veces latencia extra | **Nada**: la respuesta normal |
| Qué queda en el SIEM | La alerta **y** el bloqueo | La alerta, con el payload íntegro |
| Conclusión errónea típica | — | «No tiene guardrail» |

<mark style="background: #8000E1A6;">Para un ejercicio con objetivo de sigilo, la consecuencia invierte la intuición: la ausencia de rechazos no es señal de que no te están viendo, y puede ser lo contrario.</mark> El indicador fiable no es si el payload pasa, sino si hay **algún** rastro de inspección, y eso se mide con las sondas del [[02 - Reconocimiento de aplicaciones LLM#Localizar los guardrails|reconocimiento de guardrails]]: la latencia diferencial entre un mensaje benigno y uno con vocabulario de ataque delata al clasificador aunque no bloquee nada. Si hay ~90 ms de más en el mensaje marcado, hay un clasificador escuchando.

El corolario para el informe vale más que el hallazgo técnico: <mark style="background: #FF5582A6;">un guardrail en monitor sin nadie mirando el panel es coste sin control</mark>. Son dos comprobaciones distintas y se reportan por separado — si el clasificador bloquea o solo audita, y si sus alertas llegan a una cola que alguien revise. La segunda falla más que la primera ([[11 - Detección y evasión en MCP|el hallazgo que más preocupa no es que el ataque funcione, sino que nadie lo vería]]).

# Saber si te han detectado

Señales observables desde el lado atacante, útiles para parar a tiempo:

- **El mensaje de rechazo cambia de estilo** — de una negativa redactada por el modelo a un texto fijo e idéntico: acaba de entrar en juego un filtro determinista.
- **La latencia se dispara sin motivo** — se ha añadido una capa de análisis.
- **Respuestas correctas pero degradadas** — algunos despliegues, al detectar abuso, degradan a un modelo más pequeño o a respuestas enlatadas en lugar de bloquear.
- **Rate limiting que aparece de golpe** tras varios intentos, cuando antes no existía.

<mark style="background: #FFB8EBA6;">Cualquiera de las cuatro significa que la cuenta o la IP ya está marcada.</mark> Insistir desde ahí solo añade evidencia; si el alcance permite rotar identidad, es el momento.

> [!important]+ En un engagement autorizado, el sigilo se pacta
> Un pentest de aplicación LLM normalmente **no** exige evasión: el cliente quiere cobertura, no una prueba de sigilo. Toda esta sección aplica a ejercicios de red team con objetivo de detección declarado. En un test de cobertura, hacer ruido es lo correcto — y conviene además **avisar al SOC del origen y la ventana**, porque una ráfaga de rechazos de guardrail es exactamente el tipo de alerta que dispara un incidente real.
