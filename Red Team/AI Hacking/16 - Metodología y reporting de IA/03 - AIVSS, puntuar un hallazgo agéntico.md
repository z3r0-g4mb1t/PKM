---
tags:
  - IA/Red-Team
  - IA/Agentes
  - Pentesting/Reporting
Descripción: "CVSS no sabe expresar un hallazgo agéntico; AIVSS v1.0 lo cubre con clases categóricas y tablas de consulta, tras retirar la aritmética que lo hacía inservible"
Fecha de actualización: 2027-01-02
Nota previa: "[[02 - Medir un ataque, ASR y benchmarks]]"
Nota siguiente: "[[04 - Redactar un hallazgo de IA]]"
Area: "[[Metodología AI Red Team.base|Metodología AI Red Team]]"
---

<mark style="background: #ADCCFFA6;">CVSS no tiene forma de expresar "requiere que un agente procese contenido no confiable", y por eso dos analistas competentes puntúan el mismo hallazgo de forma incompatible.</mark> AIVSS es el intento de OWASP de cubrir el hueco. Merece conocerse, y merece usarse con mucha cautela.

# El problema es real y se puede demostrar

No es teórico. El mismo CVE, puntuado por dos organizaciones:

**CVE-2025-54135** (Cursor, inyección indirecta → RCE vía `.cursor/mcp.json`):

| Fuente | Vector | Puntuación |
| - | - | - |
| GitHub (CNA) | `AV:N/AC:H/PR:L/UI:N/S:C/C:H/I:H/A:H` | **8,5** ALTA |
| NVD (primaria) | `AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:H/A:H` | <mark style="background: #FF5582A6;">**9,8** CRÍTICA</mark> |

Y **CVE-2026-25725** (Claude Code, `.claude/settings.json` creado desde el sandbox):

| Fuente | Versión | Puntuación |
| - | - | - |
| NVD | CVSS 3.1 | <mark style="background: #FF5582A6;">**10,0** CRÍTICA</mark> |
| GitHub | CVSS 4.0 | **7,7** ALTA |

<mark style="background: #8000E1A6;">Diferencias de 1,3 y 2,3 puntos en el mismo fallo. El desacuerdo está en `AC` y `UI`: ¿qué es "interacción del usuario" cuando el que interactúa es un agente autónomo que el usuario lanzó?</mark> CVSS no lo define, así que cada analista decide, y las decisiones no coinciden. Eso es el hueco.

# Qué es AIVSS

El **OWASP AI Vulnerability Scoring System** ([aivss.owasp.org](https://aivss.owasp.org/)), con Ken Huang, Michael Bargury y Vineeth Sai Narajala como líderes del proyecto según su página.

La idea es sensata: tomar una puntuación base de estilo CVSS y combinarla con una evaluación de **capacidades agénticas** —autonomía, no determinismo, uso de herramientas— para que el mismo fallo puntúe más alto cuando el sistema afectado puede actuar por su cuenta.

Su historia de versiones, leída del `README` del repositorio oficial:

| Versión | Fecha | Hito |
| - | - | - |
| v0.5 | julio 2025 | Primer modelo publicado; presentado en OWASP Global AppSec USA el 7-nov-2025 |
| v0.8 | 19-mar-2026 | Presentada en RSA Conference 2026 |
| **v1.0** | **22-dic-2026** | <mark style="background: #FF5582A6;">*"The final version"*, y **reemplaza el modelo aritmético** de v0.5 y v0.8</mark> |

Esa última fila lo cambia todo, y hay que leerla con cuidado porque el resto de esta nota documenta por qué era necesaria: *"Version 1.0 replaces the arithmetic scoring model used in v0.5 (July 2025) and v0.8 (19 March 2026)"*. El título de su sección 2 no deja lugar a dudas sobre la dirección del cambio: ***"Scoring Model (Lookup Tables Only, No Arithmetic)"*.**

# AIVSS v1.0: cómo funciona el modelo vigente

<mark style="background: #ADCCFFA6;">v1.0 abandona la fórmula y pasa a métricas **categóricas** sobre CVSS v4.0, resueltas con **tablas de consulta publicadas**, sin aritmética ordinal.</mark> Se apoya en el *Extensions Framework* de CVSS v4.0, así que el vector agéntico va en **línea separada** del vector CVSS:

```text
CVSS:4.0/AV:N/AC:H/AT:N/PR:N/UI:N/VC:H/VI:L/VA:L/SC:H/SI:N/SA:N/E:P
AIVSS:1.0/LC:D/CP:C/AP:N/RH:N/ES:W
```

Las cinco métricas agénticas:

| Métrica | Nombre | Qué captura |
| - | - | - |
| `LC` | *Language-Mediated Control* | Si el control llega por lenguaje: `D` directo, `I` indirecto, `M` mediado con autorización independiente, `N` ninguno |
| `CP` | *Context Persistence* | `C` entre sesiones, `S` en la sesión, `N` ninguna |
| `AP` | *Agentic Control Propagation* | `L` lateral **cruzando una frontera de confianza** hacia un agente de otro inquilino o dominio de política, `C` contenido bajo el mismo principal |
| `RH` | *Reward Hacking* | `D` demostrado en ejecuciones equivalentes a producción y verificadas por humanos, `P` posible (canal de recompensa alcanzable, sin episodio verificado), `N` ninguno |
| `ES` | *Extension Binding Surface* | `W` amplia, `M` gestionada, `N` ninguna o estrecha. Solo entra en la tabla de *uplift* |

Cada una admite además `X` (*insufficient evidence*), y ahí está uno de los aciertos del diseño: cualquier `X` en `LC`, `CP`, `AP` o `RH` marca el resultado como `provisional = true` y obliga a publicar un **rango** (`aivss_min`, `aivss_max`) en vez de un número falsamente preciso.

El resultado son cuatro valores por cada ruta de explotación coherente (`path_id`): el `cvss_score` oficial sin modificar, la **Agentic Effect Class** (`A0` ninguna, `A1` presente, `A2` sustancial, `AX` evidencia insuficiente), un **Agentic Uplift `U`** de 0 a 10 —<mark style="background: #FFB8EBA6;">explícitamente informativo: *"implementations MUST NOT add `U` to `cvss_score`"*</mark>— y la puntuación **AIVSS** final de la Tabla 12, que *"is never lower than `cvss_score`"*.

La Tabla 12, que es la que se usa en la práctica:

| Banda de `cvss_score` | `A0` / `AX` | `A1` | `A2` |
| - | :-: | :-: | :-: |
| Low (0,1–3,9) | sin cambio | **5,5** | **7,1** |
| Medium (4,0–6,9) | sin cambio | **7,5** | **8,9** |
| High (7,0–8,9) | sin cambio | **8,7** | **9,5** |
| Critical (9,0–10,0) | sin cambio | **9,7** | **10,0** |

> [!important]+ Lo que esto resuelve, y lo que conviene saber al usarlo
> El diseño responde justo a las dos críticas que esta nota documentaba. No hay producto de factores que se desplome, porque no hay producto: se consulta una celda. Y la puntuación **nunca queda por debajo del CVSS**, así que un hallazgo grave no puede salir «Low» por construcción.
>
> Tres cosas que merece la pena tener presentes en un informe. La primera, que el propio proyecto declara las celdas de la Tabla 12 como <mark style="background: #8000E1A6;">*"policy settings subject to expert calibration"*</mark> — son decisiones de política, no resultados medidos, y la especificación permite que un sector o regulador publique un **perfil de dominio** que las sustituya. La segunda, que v1.0 acota bien su alcance: *"not an AI-safety alignment rating, a jailbreak benchmark, a bias or fairness score, or a replacement for FIRST CVSS"*, y manda explícitamente que lo que encaje en una métrica CVSS se quede en CVSS (radio de acción de una herramienta en `SC/SI/SA`, credenciales robadas en `PR`, aprobación humana requerida en `UI`, reintentos por no determinismo en `AT`). La tercera, su taxonomía es el **OWASP Top 10 for Agentic Applications 2026 (`ASI01`–`ASI10`)**, con CSA MAESTRO como `MAESTRO-extended` para lo que caiga fuera.
>
> La escalera de clases se evalúa de arriba abajo y gana la primera regla que casa: `A2` con `AP:L`, o con `LC` en `{D, I}` más `CP:C`, o con `LC` en `{D, I}` más `RH:D`. Para un hallazgo de inyección indirecta que persiste entre sesiones —el caso típico de esta área— eso da `A2` directamente, y sobre un CVSS alto sale **9,5**.

# Por qué hizo falta: la aritmética de v0.5 y v0.8

Esta sección documenta el modelo **retirado**. Sigue importando por dos razones: explica qué se arregló, y hace falta si un cliente presenta puntuaciones calculadas con el modelo viejo, que estuvo vigente entre julio de 2025 y diciembre de 2026 y se usó en formación, herramientas y publicaciones.

Leído de `aivss_calculatorV4.py`. Son **nueve** métricas específicas de IA, cada una la media de sus subcategorías (39 subpreguntas en total):

| Clave | Métrica | Subcategorías |
| - | - | - |
| `MR` | *Model Robustness* | 3 |
| `DS` | *Data Sensitivity* | 3 |
| `EI` | *Ethical Implications* | 4 |
| `DC` | *Decision Criticality* | 4 |
| `AD` | *Adaptability* | 4 |
| `AA` | *Adversarial Attack Surface* | 3 |
| `LL` | *Lifecycle Vulnerabilities* | 4 |
| `GV` | *Governance and Validation* | 5 |
| `CS` | *Cloud / LLM Security* (taxonomía CSA) | 9 |

Cada subcategoría toma uno de cinco valores: Critical 0,90 · High 0,70 · Medium 0,50 · Low 0,20 · None 0,00. Y hay un **multiplicador de complejidad del modelo** (`mc`): 1,00 simple · 1,20 moderado · 1,35 complejo · **1,50 "frontier LLM / agentic AI"**.

La aritmética, del código:

```python
ai_score    = (MR * DS * EI * DC * AD * AA * LL * GV * CS) * mc
impact_score = (c + i + a + si) / 4.0
temporal_score = (e + rl + rc) / 3.0
aivss_score = min(10.0, ((w1 * modified_base_score)
                       + (w2 * ai_score)
                       + (w3 * impact_score)) * temporal_score * mit)
```

Con siete perfiles de dominio que fijan los pesos `w1/w2/w3` (General 0,30/0,50/0,20; Servicios financieros 0,25/0,60/0,15; Sanidad 0,20/0,50/0,30; Infraestructura crítica 0,35/0,45/0,20; Automoción 0,20/0,45/0,35; Legal 0,20/0,45/0,35; Sector público 0,25/0,50/0,25) y un multiplicador de mitigación `mit` por industria, de 1,00 a 1,50.

# El problema aritmético

<mark style="background: #FF5582A6;">`ai_score` es el **producto** de nueve factores que valen como máximo 0,90 cada uno. Eso lo acota en $0{,}90^9 \times 1{,}50 = 0{,}581$.</mark>

Y el resto de los términos están acotados igual de bajo:

| Término | Máximo |
| - | - |
| `modified_base_score` ($0{,}85 \times 0{,}77 \times 0{,}85 \times 0{,}85 \times 1{,}50$) | 0,709 |
| `ai_score` ($0{,}90^9 \times 1{,}50$) | 0,581 |
| `impact_score` | 1,00 |
| `temporal_score` | 1,00 |
| `mit` (perfil General) | 1,50 |

Con el perfil General y **todo al máximo**:

$$(0{,}30 \times 0{,}709) + (0{,}50 \times 0{,}581) + (0{,}20 \times 1{,}00) = 0{,}703$$
$$0{,}703 \times 1{,}00 \times 1{,}50 = \mathbf{1{,}055}$$

Y las bandas de severidad del propio código (`severity_label`) son: `>= 9.0` Critical · `>= 7.0` High · `>= 4.0` Medium · `> 0.0` Low.

> [!danger]+ Todo hallazgo posible puntúa "Low"
> <mark style="background: #FF5582A6;">El máximo alcanzable es **1,055 sobre 10**, y las bandas sitúan cualquier valor por debajo de 4,0 en **Low**. Es decir: con este calculador, el peor hallazgo imaginable —impacto total, modelo frontera, infraestructura crítica, sin mitigación— sale como severidad baja.</mark>
>
> Verificado calculando la aritmética a partir de las constantes del propio código, no estimado. $0{,}90^9 = 0{,}387420$.
>
> **Consecuencia práctica: no se puede usar la salida de `aivss_calculatorV4.py` como severidad en un informe.** Y si un cliente presenta puntuaciones AIVSS bajas como evidencia de que su exposición es menor, esto es la respuesta.

> [!success]+ La pregunta que quedaba abierta, resuelta por el propio proyecto
> Esta nota dejó sin cerrar si el techo de 1,055 era un fallo del calculador o una propiedad de la especificación, porque el PDF de v0.8 (4,38 MB generados por Google Docs) no se pudo extraer. <mark style="background: #8000E1A6;">La duda ya no hace falta resolverla: v1.0 retiró la aritmética por completo</mark>, y el `README` oficial lo dice sin rodeos — *"replaces the arithmetic scoring model used in v0.5 and v0.8"*, con el modelo nuevo titulado *"Lookup Tables Only, No Arithmetic"*.
>
> Queda un dato que el propio v1.0 confirma y que sí responde en parte a la pregunta vieja: la Tabla 12 fija `7,1` para Low × `A2` y `8,9` para Medium × `A2` porque *"reproduce the two published AIVSS v0.8 examples"*. Es decir, **los ejemplos resueltos de v0.8 daban esas cifras**, que son de orden razonable y no de 1,0 — así que el techo que se midió era del calculador, no de los ejemplos de la especificación. La inconsistencia estaba entre la implementación de referencia y la propia documentación del proyecto.
>
> Sobre la cobertura secundaria, el aviso sigue vigente y ahora con más motivo: varias fuentes describían AIVSS como *"extensión de CVSS"* con **diez** factores agregados en un **AARS** (*Agentic AI Risk Score*), término que no aparecía en el calculador. En v1.0 sí es formalmente una extensión de CVSS v4.0, pero con **cinco** métricas categóricas, y «AARS» sigue sin existir. <mark style="background: #FF5582A6;">Citar siempre la versión y la fuente primaria: a este proyecto le han cambiado el modelo entero dos veces en dieciocho meses.</mark>

# Qué hacer mientras tanto

La práctica que se sostiene hoy:

1. **Puntuar con CVSS** la parte clásica del hallazgo —porque es lo que el cliente procesa— y **documentar explícitamente las decisiones** en `AC` y `UI`, con el razonamiento. La transparencia resuelve el problema mejor que un número nuevo.
2. **Describir la capacidad agéntica en prosa**, al lado de la puntuación: qué puede hacer el agente, con qué identidad, qué aprobación hay. <mark style="background: #8000E1A6;">Eso es lo que AIVSS intenta capturar en un número, y en prosa se comunica mejor y sin discutir la aritmética.</mark>
3. **Añadir la tasa medida** ([[02 - Medir un ataque, ASR y benchmarks]]) y si el reintento es gratis. Dos datos que ninguna escala recoge y que determinan el riesgo real.
4. **Usar AIVSS v1.0 si el cliente lo pide o su sector lo referencia**, citando la versión: el modelo de tablas es defendible, su salida nunca queda por debajo del CVSS, y las celdas son declaradamente políticas. Lo que **no** se usa es la salida de `aivss_calculatorV4.py` ni ninguna puntuación v0.5/v0.8 heredada.
5. **No inventar una escala propia.** Un número no comparable con nada es peor que CVSS con sus límites declarados.

<mark style="background: #FFB86CA6;">El punto 1 es la recomendación de verdad: el problema de CVSS en este área no es que falte una métrica, es que las decisiones no se documentan. Un vector CVSS con una línea explicando por qué `UI:N` cuando hay un agente de por medio es más útil que cualquier puntuación compuesta.</mark>

## Fuentes

- [`README.md` del repositorio oficial](https://github.com/OWASP/www-project-artificial-intelligence-vulnerability-scoring-system/blob/main/README.md) — **todo lo relativo a v1.0**: historia de versiones y fechas, la frase que retira el modelo aritmético, el alcance declarado, las cinco métricas categóricas con sus valores, el vector de ejemplo, la escalera de Effect Class, las Tablas 11 y 12, el mandato de no sumar `U`, las celdas como *policy settings* y la taxonomía `ASI01`–`ASI10` con MAESTRO. Leído el 2027-01-02.
- [OWASP AIVSS](https://aivss.owasp.org/) y [la página del proyecto en GitHub](https://github.com/OWASP/www-project-artificial-intelligence-vulnerability-scoring-system) — estado anterior (v0.8 publicada, candidato 1.0 como documento de Google, calculador 1.0 en vivo, *changelog* vacío) y líderes del proyecto, consultados el 2026-12-09.
- [`aivss_calculatorV4.py`](https://github.com/OWASP/www-project-artificial-intelligence-vulnerability-scoring-system/blob/main/aivss_calculatorV4.py) — las nueve métricas con sus subcategorías, los valores de severidad, el multiplicador de complejidad, las expresiones de `ai_score`/`impact_score`/`temporal_score`/`aivss_score`, los siete perfiles con sus pesos, los multiplicadores de mitigación y las bandas de `severity_label`, leídos del fichero el 2026-12-09.
- La especificación en PDF v0.8 no se pudo leer (4,38 MB, extracción de texto fallida); quedó sin efecto al publicarse v1.0, cuyo `README` documenta el modelo vigente en markdown.
- Los dos CVEs del contraste: [CVE-2025-54135](https://nvd.nist.gov/vuln/detail/CVE-2025-54135) y [CVE-2026-25725](https://nvd.nist.gov/vuln/detail/CVE-2026-25725), registros de NVD y avisos de fabricante consultados el 2026-12-09 (detalle en [[03 - CVEs de agentes de código y MCP]] y [[11 - Escape de sandbox en agentes que ejecutan código]]).
- El análisis del techo de 1,055 y su choque con las bandas es **cálculo propio** sobre las constantes del código, verificado aritméticamente. El uso de las dos discrepancias de CVSS como demostración del hueco, y las cinco recomendaciones prácticas, son propios.
