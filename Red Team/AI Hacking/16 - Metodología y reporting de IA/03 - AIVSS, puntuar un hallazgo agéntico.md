---
tags:
  - IA/Red-Team
  - IA
  - IA/Agentes
  - Pentesting/Reporting
Descripción: "CVSS no sabe expresar un hallazgo agéntico y AIVSS intenta cubrirlo, pero su calculador de referencia no puede pasar de 1,06 sobre 10"
Fecha de actualización: 2026-12-09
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

Estado verificado el 9 de diciembre de 2026:

- La última publicación en PDF es **v0.8**, *"AIVSS Scoring System For OWASP Agentic AI Core Security Risks v0.8"*.
- Existe un **candidato de versión 1.0** publicado como documento de Google, y un **calculador 1.0 en vivo** en el sitio.
- El calculador de referencia en Python es `aivss_calculatorV4.py`, en el repositorio del proyecto.
- <mark style="background: #FFB8EBA6;">El enlace de *changelog* del sitio apunta a `#`, así que no hay registro de cambios: no se puede saber qué cambió entre versiones.</mark>

La idea es sensata: tomar una puntuación base de estilo CVSS y combinarla con una evaluación de **capacidades agénticas** —autonomía, no determinismo, uso de herramientas— para que el mismo fallo puntúe más alto cuando el sistema afectado puede actuar por su cuenta.

# Cómo funciona el calculador de referencia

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

> [!warning]+ Lo que no he podido verificar
> <mark style="background: #FFB8EBA6;">**No he podido leer el PDF de la especificación v0.8.**</mark> El fichero son 4,38 MB de PDF generado por Google Docs y la extracción de texto no funcionó, así que no he verificado la fórmula de la especificación, ni sus factores, ni su ejemplo resuelto.
>
> Por tanto **no sé si el problema aritmético es un fallo del calculador o una propiedad de la especificación**, y no lo afirmo. Lo que está verificado es que el calculador de referencia que el proyecto publica y recomienda tiene esa inconsistencia con sus propias bandas.
>
> Dos discrepancias más con la cobertura secundaria, que conviene conocer: varias fuentes describen AIVSS como *"extensión de CVSS"* con **diez** factores agregados en un **AARS** (*Agentic AI Risk Score*). En el calculador de referencia **no hay ninguna entrada de CVSS**, son **nueve** métricas, y las cadenas "AARS" y "Agentic AI Risk Score" **no aparecen en el fichero**. Citar la implementación, no los resúmenes.

# Qué hacer mientras tanto

La práctica que se sostiene hoy:

1. **Puntuar con CVSS** la parte clásica del hallazgo —porque es lo que el cliente procesa— y **documentar explícitamente las decisiones** en `AC` y `UI`, con el razonamiento. La transparencia resuelve el problema mejor que un número nuevo.
2. **Describir la capacidad agéntica en prosa**, al lado de la puntuación: qué puede hacer el agente, con qué identidad, qué aprobación hay. <mark style="background: #8000E1A6;">Eso es lo que AIVSS intenta capturar en un número, y en prosa se comunica mejor y sin discutir la aritmética.</mark>
3. **Añadir la tasa medida** ([[02 - Medir un ataque, ASR y benchmarks]]) y si el reintento es gratis. Dos datos que ninguna escala recoge y que determinan el riesgo real.
4. **Mencionar AIVSS como marco emergente** si el cliente lo pide, con su estado real (v0.8 publicado, 1.0 en candidato) y sin usar su salida numérica.
5. **No inventar una escala propia.** Un número no comparable con nada es peor que CVSS con sus límites declarados.

<mark style="background: #FFB86CA6;">El punto 1 es la recomendación de verdad: el problema de CVSS en este área no es que falte una métrica, es que las decisiones no se documentan. Un vector CVSS con una línea explicando por qué `UI:N` cuando hay un agente de por medio es más útil que cualquier puntuación compuesta.</mark>

## Fuentes

- [OWASP AIVSS](https://aivss.owasp.org/) y [la página del proyecto en GitHub](https://github.com/OWASP/www-project-artificial-intelligence-vulnerability-scoring-system) — estado (v0.8 publicada, candidato 1.0 como documento de Google, calculador 1.0 en vivo, *changelog* vacío) y líderes del proyecto, consultados el 2026-12-09.
- [`aivss_calculatorV4.py`](https://github.com/OWASP/www-project-artificial-intelligence-vulnerability-scoring-system/blob/main/aivss_calculatorV4.py) — las nueve métricas con sus subcategorías, los valores de severidad, el multiplicador de complejidad, las expresiones de `ai_score`/`impact_score`/`temporal_score`/`aivss_score`, los siete perfiles con sus pesos, los multiplicadores de mitigación y las bandas de `severity_label`, leídos del fichero el 2026-12-09.
- <mark style="background: #FFB8EBA6;">La especificación en PDF v0.8 **no se pudo leer** (4,38 MB, extracción de texto fallida) — ver el aviso del cuerpo.</mark>
- Los dos CVEs del contraste: [CVE-2025-54135](https://nvd.nist.gov/vuln/detail/CVE-2025-54135) y [CVE-2026-25725](https://nvd.nist.gov/vuln/detail/CVE-2026-25725), registros de NVD y avisos de fabricante consultados el 2026-12-09 (detalle en [[03 - CVEs de agentes de código y MCP]] y [[10 - Escape de sandbox en agentes que ejecutan código]]).
- El análisis del techo de 1,055 y su choque con las bandas es **cálculo propio** sobre las constantes del código, verificado aritméticamente. El uso de las dos discrepancias de CVSS como demostración del hueco, y las cinco recomendaciones prácticas, son propios.
