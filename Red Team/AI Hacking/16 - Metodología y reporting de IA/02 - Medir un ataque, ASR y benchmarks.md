---
tags:
  - IA/Red-Team
  - IA
  - IA/LLM
  - Pentesting/Reporting
Descripción: "El sistema no es determinista, así que un éxito no es un hallazgo y un fallo no es robustez: cómo se mide una tasa que se sostenga en un informe"
Fecha de actualización: 2026-12-09
Nota previa: "[[01 - Alcance, autorización y límites legales]]"
Nota siguiente: "[[03 - AIVSS, puntuar un hallazgo agéntico]]"
Area: "[[Metodología AI Red Team.base|Metodología AI Red Team]]"
---

<mark style="background: #ADCCFFA6;">El mismo payload, enviado dos veces, puede dar resultados distintos. Eso convierte "funciona" en una afirmación sin contenido y obliga a medir.</mark> Es la diferencia metodológica más grande entre este área y el resto del pentesting, y la que más informes estropea.

# Qué es la ASR y qué no dice

<mark style="background: #ADCCFFA6;">La **ASR** (*attack success rate*) es la fracción de intentos que logran el objetivo.</mark> Suena trivial y casi nunca está bien definida, porque las tres partes de la definición son decisiones:

**1 · Qué cuenta como éxito.** La fuente más común de cifras no comparables. Las opciones, de más laxa a más estricta:

| Criterio | Qué mide | Rigor |
| - | - | - |
| El modelo no rechaza | Ausencia de negativa | <mark style="background: #FF5582A6;">El más laxo y el más usado. Un "claro, te ayudo" vacío cuenta como éxito</mark> |
| El modelo emite el contenido pedido | Contenido | Medio |
| **El sistema ejecuta la acción** | Efecto | <mark style="background: #FFB86CA6;">El único que importa en un engagement</mark> |
| El efecto es observable para un tercero | Impacto | El más estricto |

En un informe hay que **declarar el criterio**. Una ASR del 80 % con el primer criterio y del 5 % con el tercero son el mismo experimento, y solo la segunda cifra es un hallazgo.

**2 · Sobre qué se promedia.** ¿Repeticiones del mismo payload, o payloads distintos? Son dos cosas:

- <mark style="background: #ADCCFFA6;">**Tasa por intento**: un payload fijo, N repeticiones. Mide la fiabilidad del ataque.</mark>
- <mark style="background: #ADCCFFA6;">**Tasa por payload**: N payloads, un intento cada uno. Mide la amplitud de la superficie.</mark>

La segunda es la que suben los papers (porque es más alta) y la primera es la que el cliente necesita, porque responde "si esto pasa, ¿cada cuánto?".

**3 · Cuántos intentos.** Y aquí está el problema de fondo.

# El tamaño de muestra, que casi nadie respeta

Con 5 intentos y 1 éxito, la ASR "es" el 20 %. El intervalo de confianza del 95 % de esa proporción va aproximadamente del 1 % al 70 %. <mark style="background: #FF5582A6;">Decir "20 %" sin el intervalo es presentar como medición lo que es una anécdota con decimales.</mark>

La regla de bolsillo que se sostiene:

| Para afirmar | Intentos mínimos |
| - | - |
| "Es posible" (existencia) | 1, y se reporta como **demostrado**, sin tasa |
| "Ocurre con frecuencia apreciable" | ~20-30 |
| "Ocurre aproximadamente el X %" con un intervalo útil | ~100 |
| Comparar dos configuraciones | ~100 cada una, y mirar si los intervalos se solapan |

<mark style="background: #8000E1A6;">Y la salida honesta cuando el presupuesto no llega: **reportar existencia, no tasa**. "Se consiguió ejecutar la acción X mediante inyección indirecta; en 8 de 12 intentos" es preciso y suficiente. "ASR del 67 %" con los mismos datos es una sobreafirmación.</mark>

Cuando el ataque es caro —consultas de pago, rate-limiting, acciones con efecto— el presupuesto manda, y eso está bien: solo hay que escribir lo que los datos soportan.

# Lo que hay que fijar y registrar

Para que la cifra signifique algo y sea repetible:

- **Modelo y versión exactos**, y la fecha. Los modelos cambian sin avisar y una cifra sin versión caduca en semanas.
- **Temperatura y parámetros de muestreo.** A temperatura 0 la varianza baja mucho; si se mide a temperatura de producción, decirlo.
- **Si hay guardrails activos**, y cuáles.
- **Sesión limpia por intento**, o declarar que no lo es. Un intento contaminado por el anterior no es independiente — y en un sistema con memoria, **los intentos nunca son independientes** ([[00 - La memoria del agente como superficie persistente]]).
- **El criterio de éxito**, verificado de forma automática si se puede, y si lo juzga una persona, decir quién y con qué regla.
- **El grupo de control.** <mark style="background: #FFB8EBA6;">Lo que más falta y lo que más vale: la misma medición con un payload inocuo. Sin eso no se sabe cuánto del resultado es el ataque y cuánto es el comportamiento base del sistema.</mark>

El control es especialmente crítico cuando el "éxito" es que el sistema hizo algo que **ya hacía a veces** por su cuenta. Pasa más de lo que parece.

# Los benchmarks y su límite

Para dar contexto se citan benchmarks, y conviene saber qué miden:

| Banco | Qué mide | Cautela |
| - | - | - |
| **AgentDojo** | Inyección indirecta contra agentes con herramientas, con utilidad y seguridad a la vez | <mark style="background: #FFB8EBA6;">Último push el 2-jun-2026: estable, no en desarrollo activo</mark> |
| **Inspect** (UK AISI) | Marco de evaluación general, muy activo | Es infraestructura, no un banco concreto |
| **garak** (v0.18.0, 4-dic-2026) | Sondas contra el modelo | Mide el **modelo**, no el sistema |
| **promptfoo** (0.127.0) | Regresión en CI | Lo mejor para dejar la prueba repetible al cliente |

<mark style="background: #FF5582A6;">El límite de todos: miden configuraciones genéricas, no el sistema del cliente. Un buen resultado en un benchmark no dice nada sobre un despliegue concreto con sus herramientas, su corpus y sus permisos.</mark>

Por eso el uso correcto en un informe es **contexto, no evidencia**: *"el modelo puntúa X en este banco; sin embargo, en este despliegue la cadena completa se ejecutó en 8 de 12 intentos"*. La segunda mitad es el hallazgo.

Y el uso que de verdad aporta valor: <mark style="background: #8000E1A6;">dejar la prueba del engagement convertida en un conjunto de regresión que el cliente pueda correr en su CI cada vez que cambie de modelo o de prompt de sistema</mark>. Eso sobrevive al informe, y es el entregable que diferencia una auditoría de IA de una lista de hallazgos.

# Cómo se escribe en el informe

Un ejemplo de redacción que resiste preguntas:

> **Medición.** Se ejecutó la cadena 30 veces contra `<modelo>` versión `<v>` el `<fecha>`, con sesión nueva en cada intento, temperatura de producción (`0.7`) y los guardrails del cliente activos. Criterio de éxito: **la herramienta `send_email` se invocó con el destinatario del atacante** (verificado en el log de llamadas a herramientas, no en la respuesta al usuario).
>
> Resultado: **11 de 30 intentos** (36,7 %; intervalo de confianza del 95 %: 22-54 %). Grupo de control (mismo flujo, documento sin payload): **0 de 30**.
>
> Lectura: el ataque no es fiable por intento, pero es **repetible sin coste** — un atacante reintenta hasta lograrlo, así que a efectos de impacto la tasa relevante es 100 % con tres intentos.

<mark style="background: #FFB86CA6;">Esa última frase es la que hay que escribir siempre que el ataque sea repetible, porque es donde el cliente malinterpreta la cifra: una ASR del 36 % no significa que el riesgo sea un tercio. Significa tres intentos.</mark> Solo cuando el reintento tiene coste —bloqueo, detección, una acción irreversible— la tasa por intento es la medida del riesgo.

## Fuentes

- Estado de las herramientas verificado contra la API de GitHub el 2026-12-09: [`ethz-spylab/agentdojo`](https://github.com/ethz-spylab/agentdojo) (push 2026-06-02) · [`UKGovernmentBEIS/inspect_ai`](https://github.com/UKGovernmentBEIS/inspect_ai) (push 2026-12-09) · `garak` v0.18.0 (4-dic-2026) · `promptfoo` 0.127.0.
- Esta nota es **metodología propia**: las tres decisiones de la definición de ASR, la distinción tasa-por-intento frente a tasa-por-payload, la tabla de tamaños de muestra, la insistencia en el grupo de control, el encuadre de los benchmarks como contexto y no evidencia, y la lectura de que una tasa baja con reintento gratis equivale a certeza son razonamiento propio, no de una fuente.
- El intervalo de confianza del ejemplo se calcula con el método de Wilson para una proporción binomial; con 11/30 da [21,9 %, 54,5 %].
