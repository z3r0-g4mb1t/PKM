---
tags:
  - Proyectos
  - Python
  - Web/Red-Team
  - Authentication
  - Tipo/Proyecto
Descripción: "Más allá de medir entropía: recupera el estado del PRNG débil (MT19937, LCG, time-seeded) tras un token y predice el siguiente para demostrar el ATO"
Fecha de actualización: 2026-12-27
Nota previa: "[[19 - Constructor de escapes de plantillas]]"
Nota siguiente: "[[21 - Diferenciador de autorización multi-identidad]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 3
Esfuerzo: 2-3 semanas
Lenguaje: Python
---

**Nombre propuesto**: `tokenseer`

Burp Sequencer contesta *"¿tiene este token suficiente entropía?"* con estadística (FIPS 140-2, chi-cuadrado, compresión). Es un buen detector de humo, pero se queda a mitad de camino: un token puede pasar los tests de aleatoriedad estadística y aun así ser **totalmente predecible** si viene de un PRNG no criptográfico cuya salida parece aleatoria pero es determinista. `tokenseer` da el paso que falta: recupera el **estado interno** del generador a partir de tokens observados y <mark style="background: #FFB86CA6;">predice el siguiente token de otro usuario</mark> — la diferencia entre "esto huele mal" y un account takeover demostrado.

Estándar de ingeniería y stack común: [[34 - Estándar de ingeniería del catálogo Python]].

# El problema que resuelve

Muchos backends generan tokens, IDs de reset de contraseña, códigos OTP o nonces con `random` (Mersenne Twister), `rand()` de PHP/glibc (LCG), o sembrando con `time()`. Todos son reversibles: <mark style="background: #ADCCFFA6;">con suficientes salidas consecutivas se reconstruye el estado y se predice el resto</mark>. Burp no lo hace; los PoC que sí existen (`randcrack`, `php_mt_seed`) están sueltos, cada uno para un generador, sin integración con la captura del token ni con la fase de explotación. `tokenseer` unifica: captura → identificación del generador → recuperación de estado → predicción → prueba contra el objetivo.

# El problema real no es resolver el PRNG, es conseguir las muestras

Esta es la corrección que reordena el proyecto entero, y la que lo hace distinto de los PoC existentes.

<mark style="background: #8000E1A6;">Romper MT19937 es un problema resuelto</mark>: `randcrack` recupera el estado con 624 salidas de 32 bits en segundos. La matemática lleva veinte años publicada. Lo que en 2026 **no** está resuelto, y es donde vive la dificultad, es conseguir esas 624 salidas:

- **Tienen que ser consecutivas y sin huecos.** Un servidor con varios workers o hilos intercala las salidas de generadores distintos; lo que recoges es una mezcla de secuencias, no una secuencia. Hay que **detectar y separar flujos**, o reconocer que es imposible.
- **Las defensas de 2026 limitan el volumen.** 624 peticiones de registro o de reset de contraseña contra una API de producción es exactamente el patrón que caza el rate limiting por cuenta y el bot management. El cuello de botella es la recolección, no el cómputo.
- **El token casi nunca es la salida cruda.** Viene codificado (hex, base64, base62), a menudo truncado, a veces mezclado con una parte fija o con un timestamp. Cada transformación reduce los bits útiles por muestra, y por tanto **sube el número de muestras necesarias**.

La consecuencia de diseño es que el proyecto se construye alrededor del **presupuesto de muestras**, no alrededor de los solvers. La pregunta que debe contestar primero, y antes de capturar nada, es: *dado lo que ya observé —la longitud, la codificación, los bits que varían—, ¿cuántas muestras necesito para cada hipótesis de generador, y es alcanzable sin que me bloqueen?* Un solver que necesita 624 muestras cuando la API te corta a 50 es una hipótesis muerta, y saberlo antes de gastar la cuota es el valor operativo.

Por eso **z3 deja de ser un extra y pasa a ser el camino principal**: modelar el PRNG como restricciones permite exprimir muestras parciales (truncadas, con huecos conocidos, mezcladas con un timestamp predecible) que los solvers específicos descartan por no ser la secuencia limpia que esperan.

# Alcance del proyecto

Tres módulos encadenados, con un cuarto transversal:

1. **Colector y normalizador.** Recoge una muestra de tokens (vía proxy/replay), detecta y deshace la codificación (hex, base64, base62), separa la parte variable de la fija, y estima cuántos bits varían realmente.
2. **Estimador de presupuesto.** Antes de capturar, calcula para cada hipótesis cuántas muestras hacen falta dados los bits útiles por token, y las ordena por viabilidad frente al rate limit observado. **Es el primer módulo, no el último.**
3. **Identificador y solver de PRNG.** Prueba hipótesis: MT19937 (624 salidas de 32 bits → recuperar estado), LCG (glibc/PHP → resolver módulo y multiplicador), time-seeded (fuerza bruta de la semilla en una ventana temporal), xorshift128+ (`Math.random()` de V8). Con `z3` como back-end para toda relación estado→token no trivial.
4. **Predictor y validador.** Con el estado recuperado, genera el token pasado/futuro objetivo y lo prueba contra el flujo real (p. ej. el enlace de reset de la víctima), reportando confianza.

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| --- | --- |
| Estimación de muestras antes de capturar | Decide si el ataque es viable **antes** de quemar la cuota de peticiones y disparar el rate limit — el problema real de 2026 |
| Separación de flujos concurrentes | Un servidor multi-worker intercala secuencias; sin separarlas el solver trabaja sobre una mezcla y no converge nunca |
| Recuperación de estado de MT19937 | Con 624 salidas se clona el generador entero: predice todos los tokens siguientes, no una probabilidad |
| Solver SMT (`z3`) para muestras parciales | Cuando el token es una transformación del estado (truncado, XOR, mezcla con timestamp), z3 despeja lo que a mano es intratable y aprovecha muestras que los solvers rígidos tiran |
| Detección de codificación automática | El token casi nunca es la salida cruda del PRNG; deshacer hex/base64/base62 antes de resolver es lo que hace que funcione |
| Prueba de explotación end-to-end | No se queda en "predecible": genera el token de la víctima y lo valida contra el flujo real — evidencia irrefutable para el informe |

# Funcionalidades secundarias

- **Cobertura de generadores**: MT19937 (Python/Ruby), `rand()` glibc, `mt_rand()`/`rand()` de PHP, Java `Random` (LCG de 48 bits, trivial), `Math.random()` de V8 (xorshift128+, recuperable con z3).
- **Veredicto negativo sólido**: si tras los tests el generador parece CSPRNG (no hay estado recuperable), decirlo con confianza — es tan útil para el informe como el positivo.
- **Integración con captura**: importar tokens desde un export de Burp/mitmproxy en vez de recolectar a mano, que además es la vía que **no** gasta cuota propia.
- **Recolección low-and-slow**: espaciar las peticiones bajo el umbral observado y reanudar una captura interrumpida, porque una campaña de 624 muestras puede durar horas.

# Casos de uso y actores

- **Pentester web / bug hunter** ante tokens de sesión, IDs de reset de contraseña o códigos OTP que sospecha débiles.
- **Whitebox / revisor**: confirmar que un `random` en vez de `secrets` es explotable, no solo "mala práctica" — que es la diferencia entre un hallazgo informativo y uno crítico.
- **CTF**: la recuperación de PRNG es un clásico; el proyecto sirve de arsenal reutilizable.

# Qué existe ya y dónde se queda corto

- **Burp Sequencer** mide entropía estadística. No recupera estado ni predice; un token de MT19937 le parece aleatorio.
- **randcrack** (MT19937), **php_mt_seed** (semilla de PHP) y similares: cada uno resuelve un generador aislado, **asumiendo que ya tienes la secuencia limpia y completa**. Sin capa de captura, sin separación de flujos, sin detección de codificación, sin estimación de presupuesto y sin validación contra el objetivo.
- No hay una herramienta que **resuelva el problema de la recolección**, identifique el generador automáticamente, use z3 para las transformaciones y cierre el bucle hasta la prueba de takeover.

El hueco: el eslabón que falta no es la matemática, es **todo lo que hay alrededor de la matemática**.

# Lo que la defensa de 2026 te va a romper

- **`secrets` es el defecto, y eso reduce la población de objetivos.** Django, Flask, Rails y los frameworks mayores generan tokens de sesión con CSPRNG desde hace años. El territorio que queda es el **código propio**: el endpoint de reset que alguien escribió a mano, el OTP del microservicio nuevo, el `id` de invitación del equipo de growth. Es menos superficie pero es donde están los bugs, y el valor del proyecto es poder separar las dos cosas con fundamento.
- **Rate limiting por cuenta y por IP** es el control que de verdad mata el ataque, y lo mata por agotamiento, no por criptografía. De ahí que el estimador de presupuesto sea el módulo 2 y no una funcionalidad secundaria.
- **Bot management y huella de cliente.** 624 peticiones de reset desde la misma huella TLS son el patrón canónico; la huella del cliente te clasifica antes de la primera (ver [[34 - Estándar de ingeniería del catálogo Python]]).
- **Tokens con componente de servidor.** Un patrón defensivo cada vez más común es `HMAC(secreto_servidor, contador)` o firmar el token: aunque el contador sea predecible, sin el secreto no hay predicción. El identificador tiene que reconocer esa forma y emitir un negativo, en vez de insistir con z3 contra algo que es criptografía real.

> [!important]+ El negativo fundamentado es el entregable más probable
> Contra un objetivo de 2026 bien construido, `tokenseer` va a decir «no recuperable» la mayoría de las veces. Eso **no** es un fracaso de la herramienta: es su producto principal en un informe. «Hemos verificado que el generador no es recuperable con N muestras bajo las hipótesis X, Y, Z» es una afirmación de auditoría que hoy nadie puede hacer con rigor, porque Burp solo mide entropía.

# Por qué Python

Es la lengua franca de este ataque: `z3-solver` tiene su binding de referencia en Python, `randcrack`/`php_mt_seed` son Python, y `sympy`/`gmpy2` resuelven la aritmética modular de los LCG. Modelar un PRNG como restricciones y despejar el estado con un SMT solver es idiomático aquí; en un lenguaje compilado sería atarse a la FFI de z3 para no ganar nada.

# Arquitectura

Un **pipeline de fases con contrato explícito** entre ellas, donde el paso central (recuperar estado) es una **familia de solvers intercambiables** (Strategy) que se prueban por hipótesis. Cada solver declara **cuántas muestras necesita** y devuelve un `RecoveredState` o "no aplica". El resto del sistema (colección, predicción, validación) no sabe qué generador es.

```mermaid
flowchart LR
  OBS["Observación inicial<br/>(pocos tokens)"] --> DEC["Decodificador<br/>+ bits útiles"]
  DEC --> BUD["Estimador de presupuesto<br/>muestras × hipótesis"]
  BUD --> COL["Colector<br/>(low-and-slow / import)"]
  COL --> SEP["Separador de flujos<br/>(multi-worker)"]
  SEP --> S{"Solver<br/>(Strategy)"}
  S --> MT["MT19937<br/>(randcrack)"]
  S --> LCG["LCG<br/>(sympy/gmpy2)"]
  S --> Z["z3: relaciones<br/>no lineales y parciales"]
  MT --> PR["Predictor"]
  LCG --> PR
  Z --> PR
  PR --> VAL["Validador<br/>contra el flujo real"]
```

- **Observación → decodificación → presupuesto**: el bucle corto que decide si merece la pena capturar. Barato, y es lo primero que se ejecuta.
- **Colector**: low-and-slow bajo el umbral observado, o importación de una captura existente. Reanudable.
- **Separador de flujos**: detecta si las muestras provienen de más de un generador (varianza de la secuencia, saltos imposibles) y las parte, o declara la mezcla irreparable.
- **Solvers** (`PRNGSolver`): cada uno encapsula su matemática y declara su coste en muestras. `z3` es el back-end al que recurren cuando la relación estado→token no es trivial.
- **Predictor/Validador**: genera el token objetivo y lo prueba contra el flujo (bajo alcance).

## El contrato entre fases

Es lo que hace el pipeline testeable sin red: cada fase es una función pura sobre objetos `pydantic` inmutables, y la única fase con efectos (el validador) queda aislada tras un adaptador.

```mermaid
classDiagram
  class TokenSample {
    <<frozen>>
    +crudo str
    +decodificado bytes
    +bits_utiles int
    +orden int
    +flujo_id int
  }
  class SampleBudget {
    <<frozen>>
    +hipotesis str
    +muestras_necesarias int
    +viable_bajo_rate_limit bool
  }
  class RecoveredState {
    <<frozen>>
    +generador str
    +estado bytes
    +confianza float
  }
  class Prediction {
    <<frozen>>
    +token str
    +posicion int
    +confianza float
  }
  class PRNGSolver {
    <<interface>>
    +coste_en_muestras(TokenSample) int
    +resolver(list~TokenSample~) RecoveredState
  }
  TokenSample --> SampleBudget : alimenta
  SampleBudget --> PRNGSolver : selecciona
  PRNGSolver --> RecoveredState : produce
  RecoveredState --> Prediction : genera
```

Decisión de ingeniería: `coste_en_muestras()` es parte de la interfaz del solver, no un detalle interno. Es lo que permite al estimador ordenar hipótesis **sin ejecutarlas**, y es la pieza que convierte el proyecto en una herramienta de decisión y no en una colección de crackers.

# Stack de implementación (Python)

| Capa               | Librería                        | Por qué (fundamento senior)                                                                                                                                             | Alternativa descartada                          |
| ------------------ | ------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------- |
| Restricciones      | `z3-solver`                     | El binding de referencia del SMT solver es Python; modelar el estado como restricciones es lo que permite usar muestras parciales que los solvers rígidos descartan | Álgebra a mano — intratable con truncado/mezcla |
| MT19937            | `randcrack`                     | Recuperación de estado ya implementada y probada; base a extender, no a reescribir                                                                                      | Reimplementar el twister — bugs sutiles         |
| Aritmética modular | `gmpy2` + `sympy`               | Enteros grandes rápidos (`gmpy2`) y despeje simbólico de LCG (`sympy`); la combinación cubre glibc/PHP/Java                                                             | `int` puro — lento en fuerza bruta de semilla   |
| Captura/validación | transporte tras puerto + `mitmproxy` | Recolectar consecutivos con huella y cadencia controladas; importar capturas evita gastar cuota propia                                                                   | Copiar/pegar tokens — frágil, no reproducible   |
| Test               | `pytest` + `Hypothesis`         | Fixtures con secuencias de PRNG conocidas, y property-based sobre el decodificador: cualquier codificación aplicada y deshecha debe devolver el original | Solo unit tests — el decodificador es donde se cuelan los bugs |

> **Transversal**: `uv`, `ruff`, `mypy --strict`, `rich`/`structlog`, `uv tool`/`pipx` — detalle en [[34 - Estándar de ingeniería del catálogo Python]].

# Plan de implementación por fases

1. **Solver MT19937 end-to-end (semana 1)**: colector → decodificador básico → `randcrack` → predictor, sobre un servicio de laboratorio con `random`. El walking skeleton que prueba el contrato entre fases.
2. **Decodificación robusta + estimador de presupuesto**: deshacer base62/hex/truncado con tests property-based, y el cálculo de muestras necesarias por hipótesis. **El módulo que convierte el proyecto en una herramienta de decisión.**
3. **Back-end z3 + separación de flujos**: modelar como restricciones al menos un caso con transformación no trivial (truncado + mezcla con timestamp) y despejarlo; detectar y partir muestras de varios workers. El diferenciador técnico.
4. **Validador + veredicto negativo + low-and-slow**: cierre end-to-end contra el flujo real (bajo alcance), el "es un CSPRNG / lleva HMAC de servidor, no recuperable" bien fundamentado, y la recolección reanudable bajo rate limit.

# Cosas a tener en cuenta

> [!warning]+ Necesitas salidas *consecutivas* del mismo generador
> MT19937 requiere 624 salidas seguidas y sin huecos para clonar el estado. Si el servidor intercala tokens de varios hilos o procesos con generadores distintos, la secuencia se contamina. Parte del trabajo es detectar y separar flujos — o reconocer cuándo es imposible y decirlo.

- **z3 es potente pero no mágico.** Con demasiadas incógnitas o transformaciones criptográficas reales, no converge. Hay que acotar el modelo y saber cuándo el generador simplemente no es recuperable.
- **La codificación oculta la estructura.** Un token base62 de 22 caracteres puede ser 128 bits de MT19937 truncados. Si no deshaces la codificación primero, el solver trabaja sobre ruido — y además el conteo de bits útiles es lo que alimenta el presupuesto.
- **Predecir el token de otro es acceso no autorizado.** Solo dentro del alcance firmado que impone el [[00 - Guardián de alcance para engagements]]. Fuera de un engagement autorizado, generar el enlace de reset de otro usuario es un delito, no una PoC.
- **`secrets` mata el proyecto — y ese es el punto.** Contra un CSPRNG bien usado no hay nada que hacer; el valor de la herramienta es demostrar cuántos backends *no* lo usan, y certificar con rigor los que sí.

# Dónde se tuerce

- **Coleccionar solvers.** Añadir el sexto generador es cómodo y no mueve la aguja: el cuello de botella es la recolección, no la cobertura de PRNGs. Dos solvers bien integrados con un buen estimador valen más que seis sueltos.
- **Probarlo solo contra un servicio sin rate limit.** Es el laboratorio cómodo que esconde el problema real. El lab tiene que tener límite configurable desde la fase 1, o el estimador de presupuesto nunca se escribe.
- **Reimplementar `randcrack`.** La matemática del twister está resuelta y tiene esquinas sutiles. Extender, no reescribir.
- **Olvidar que el validador toca cuentas reales.** La fase 4 genera el enlace de reset de alguien. Cuentas de prueba propias, alcance firmado, y confirmación explícita antes de validar — igual que el dry-run de [[21 - Diferenciador de autorización multi-identidad]].

# Fuera de alcance

No ataca CSPRNGs ni criptografía real (no es un side-channel de claves). No cubre la fijación ni el robo de sesión por otros medios (XSS, sniffing) — solo la **predicción** por PRNG débil. No genera los tokens del servidor; los observa y modela.

# El entregable

**Criterio de terminado.** Dado un servicio de laboratorio que emite tokens con `random`/`mt_rand`/`time()`, recupera el estado y predice el siguiente token con éxito; z3 resuelve al menos un caso con transformación no trivial (truncado o mezcla con timestamp); y frente a un servicio que usa `secrets` emite un negativo fundamentado.

**La métrica de impacto.** La curva **muestras necesarias vs bits útiles por token**, medida por generador sobre el laboratorio. <mark style="background: #FF5582A6;">La cifra que se enseña: «predice el token con N muestras donde `randcrack` necesita 624, porque z3 aprovecha las truncadas»</mark> — esa reducción es la diferencia entre un ataque viable y uno que el rate limit mata. Métrica secundaria, y la que cierra el informe: **predicción end-to-end del token de reset de una cuenta de prueba**, con la traza completa.

**El laboratorio.** Un servicio con **cuatro generadores conmutables** (`random`, `mt_rand`, `time()`-seeded, `secrets`), y **tres variables de entorno**: codificación de salida (hex / base64 / base62 truncado), número de workers (1 o 4, para generar la mezcla de flujos) y rate limit (ninguno / 50 por hora). Eso convierte el lab en el banco donde se mide la curva y donde se demuestra que la separación de flujos funciona.

**La demo.** El contraste de viabilidad. Treinta segundos: la herramienta observa ocho tokens, no ataca nada todavía, y dice *«hipótesis MT19937: 624 muestras, inviable con rate limit de 50/h. Hipótesis MT19937 truncado vía z3: 71 muestras, viable en 2 h. Hipótesis time-seed: 12 muestras, viable ahora»*. Decidir antes de gastar es lo que ninguna otra herramienta hace, y se entiende en una pantalla. El README abre con eso: *romper MT19937 lleva resuelto veinte años; conseguir 624 muestras de una API de 2026, no*.

# Conexiones en el vault

Es la automatización profunda de [[10 - Ataques a tokens de sesión]] y de [[13 - Session IDs débiles]] (session puzzling). El veredicto de generador débil conecta con [[07 - Reset de contraseña vulnerable]] (predecir el token de reset es el vector estrella) y con la familia JWT de [[03 - Ataque al secreto de firma JWT]] (mismo espíritu: romper la aleatoriedad o el secreto asumido). La restricción de alcance la impone [[00 - Guardián de alcance para engagements]]; la predicción de referencias codificadas la reutiliza [[21 - Diferenciador de autorización multi-identidad]].

> [!info]+ Fuentes
> - PortSwigger, [Analyzing session token generation](https://portswigger.net/burp/documentation/desktop/testing-workflow/vulnerabilities/session-management/analyzing-session-token-generation) — qué mide (y qué no) el análisis de entropía (consultado 2026-12-27).
> - Microsoft Research, [Z3](https://github.com/Z3Prover/z3) — el SMT solver y su binding de Python.
> - Documentación de Python, [`secrets`](https://docs.python.org/3/library/secrets.html) — por qué `random` no es apto para tokens de seguridad.
