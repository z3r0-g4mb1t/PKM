---
tags:
  - Proyectos
  - Python
  - IA/Red-Team
  - IA/Privacidad
  - Tipo/Proyecto
Descripción: "Audita cuánta pertenencia filtra un modelo con ataques MIA modernos (LiRA, RMIA) y un baseline ciego de control, reportando TPR a bajo FPR en vez de una ventaja inflada"
Fecha de actualización: 2026-12-27
Nota previa: "[[26 - Modelador de máquina de estados OAuth-OIDC]]"
Nota siguiente: "[[28 - Cartógrafo de abuso de delegación Kerberos]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 4
Esfuerzo: 3 semanas
Lenguaje: Python
---

**Nombre propuesto**: `memberaudit`

Un *membership inference attack* (MIA) decide si un registro concreto estuvo en el conjunto de entrenamiento de un modelo. Es la prueba de privacidad por excelencia —y con el RGPD y la regulación de IA, un requisito real de auditoría—, pero está plagada de metodología mala: se mide con métricas engañosas (la famosa "ventaja" que el propio material de HTB calcula mal por el desbalance del conjunto), con modelos sombra que no replican al objetivo, y con umbrales que filtran información. `memberaudit` hace un MIA **metodológicamente correcto** y reporta lo que de verdad importa: <mark style="background: #FFB86CA6;">TPR a bajo FPR</mark>, no una accuracy inflada.

Estándar de ingeniería y stack común: [[34 - Estándar de ingeniería del catálogo Python]].

# El problema que resuelve

Medir la fuga de pertenencia bien es sorprendentemente difícil, y hacerlo mal lleva a conclusiones falsas en las dos direcciones: infravalorar la fuga (y dar por privado un modelo que no lo es) o sobrevalorarla (y alarmar sin base). Los errores típicos, documentados incluso en material didáctico: calcular la "ventaja" como `accuracy − 0.5` sobre un conjunto desbalanceado 2:1 (donde "siempre miembro" ya acierta el 66,7 %), entrenar los modelos sombra con regularización que el objetivo no tiene (rompiendo la premisa del ataque), y comparar umbrales sin ruido que filtran información. `memberaudit` implementa los ataques del estado del arte (LiRA, RMIA) con la metodología correcta y evalúa por **TPR@FPR bajo**, que es la métrica que la comunidad adoptó justamente porque la accuracy media engaña.

# El fallo metodológico que invalida casi toda la literatura

Y hay un error más profundo que los tres anteriores, publicado después de que esta nota se escribiera, que cambia el diseño del proyecto.

Das, Zhang y Tramèr (ETH Zurich) examinaron **ocho conjuntos de evaluación de MIA publicados** y encontraron que **ataques "ciegos" —que no miran el modelo en absoluto— superan a los MIA del estado del arte** sobre ellos. Los baselines ciegos son triviales: para los datasets con desplazamiento temporal, poner un umbral sobre la fecha extraída de cada muestra; para los demás, un clasificador de bolsa de palabras o n-gramas. Su conclusión es demoledora: <mark style="background: #FF5582A6;">esas evaluaciones no dicen nada sobre la fuga de pertenencia del modelo</mark>, porque los conjuntos de miembros y no-miembros provienen de distribuciones distintas, y el ataque está detectando el desplazamiento de distribución, no la memorización.

En paralelo, Duan et al. (COLM 2024) probaron cinco ataques comunes contra modelos Pythia entrenados sobre The Pile y encontraron que los MIA **apenas superan al azar** en la mayoría de configuraciones, por dos causas estructurales: datasets enormes con pocas iteraciones de entrenamiento, y una frontera intrínsecamente difusa entre miembro y no-miembro. Los éxitos aparentes en algunos escenarios, dicen, vienen del mismo desplazamiento de distribución.

> [!danger]+ Sin baseline ciego, la cifra no significa nada
> Esto convierte el **baseline ciego en un componente obligatorio del diseño**, no en una comprobación opcional. La regla es simple y dura: *si un ataque que nunca consulta al modelo iguala o supera a LiRA sobre tu conjunto de evaluación, tu conjunto está sesgado y tu número mide el sesgo, no la fuga*. El proyecto tiene que **negarse a reportar** en ese caso, igual que ya se niega a reportar una "ventaja" sobre un conjunto desbalanceado. Es la misma filosofía llevada un nivel más abajo.
>
> La recomendación de los autores también entra en el diseño: evaluar sobre modelos con una **separación train/test limpia y conocida** (The Pile, o un subconjunto aleatorio de DataComp/DataComp-LM), no sobre conjuntos construidos a posteriori.

# Alcance del proyecto

Cuatro piezas:

1. **Entrenador de modelos sombra.** Entrena N modelos que replican la arquitectura y el régimen de entrenamiento del objetivo (misma regularización, mismo early stopping o su ausencia) sobre subconjuntos conocidos, para calibrar la distribución de la señal de ataque bajo las hipótesis "miembro" y "no miembro".
2. **Batería de ataques.** Desde el ataque clásico basado en pérdida o confianza hasta LiRA (*Likelihood Ratio Attack*, calibrado por ejemplo) y RMIA (relativo, más eficiente en muestras). Caja negra (solo scores) y caja gris (logits) según el acceso al objetivo.
3. **Brazo de control ciego.** Los baselines que no consultan el modelo: umbral temporal, bolsa de palabras, n-gramas. **Se ejecutan siempre, en paralelo al ataque real.**
4. **Evaluador honesto.** Reporta ROC completa, **TPR a FPR = 0,1 % / 1 %**, precisión balanceada y AUC — no la "ventaja" cruda. Cuantifica la incertidumbre (intervalos por bootstrap) y **bloquea el informe** si detecta desbalance, mismatch de régimen o un baseline ciego competitivo.

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| --- | --- |
| Ataques modernos (LiRA, RMIA) | El clásico basado en pérdida subestima la fuga; LiRA/RMIA son el estado del arte y detectan lo que el clásico no ve |
| **Baseline ciego como control permanente** | Si un ataque que ignora el modelo gana, la evaluación mide desplazamiento de distribución. Es el único control que valida el resto de cifras |
| Métrica TPR@low-FPR | Un modelo que filtra el 0,1 % de miembros con altísima confianza es un problema aunque su accuracy media parezca inocua |
| Modelos sombra fieles al régimen del objetivo | Replicar regularización y early stopping del objetivo evita el sesgo que invalida el ataque |
| Detección de sesgos que bloquea el informe | Avisa —y se niega a emitir cifra— ante desbalance de clases, mismatch de régimen o baseline ciego competitivo |
| Modo caja negra y caja gris | Se adapta al acceso real: solo API de scores, o logits completos si el objetivo lo permite |

# Funcionalidades secundarias

- **Auditoría de defensas**: medir la reducción de fuga que aporta DP-SGD (con su ε) o PATE, para verificar que la privacidad diferencial declarada se traduce en robustez real al MIA.
- **Por-registro**: no solo una cifra global, sino qué registros concretos son más vulnerables (los outliers filtran más) — accionable para un DPO.
- **Coste por consulta**: si el objetivo cobra o limita consultas, RMIA es preferible por eficiencia; modelar el presupuesto de consultas (enlaza con [[12 - Fuzzer adversarial de clasificadores]]).
- **Informe de riesgo de privacidad**: traducir el resultado a lenguaje de riesgo (RGPD / AI Act) — con la advertencia legal que se explica más abajo, que es parte del entregable y no una nota al pie.

# Casos de uso y actores

- **AI red teamer / auditor de privacidad** evaluando un modelo entrenado con datos sensibles (salud, finanzas).
- **Equipo de ML / DPO**: medir la fuga antes de publicar un modelo o una API, y verificar que su DP-SGD funciona.
- **Investigación / docencia**: un MIA bien hecho como referencia, frente a la abundancia de implementaciones con metodología defectuosa — que, según la literatura de 2024-2025, es casi toda.

# Qué existe ya y dónde se queda corto

- **ML Privacy Meter** (NUS) y partes de la **Adversarial Robustness Toolbox (ART)** implementan MIA. Buenas bases, pero el ecosistema arrastra implementaciones didácticas con los sesgos descritos, y el foco en TPR@low-FPR, el baseline ciego y el bloqueo automático de cifras sesgadas no están integrados de serie.
- **MIMIR** (Duan et al.) es el paquete de referencia para MIA sobre LLM y aporta el marco de evaluación honesto, pero está orientado a la investigación sobre modelos de lenguaje, no a la auditoría de un modelo concreto de un cliente.
- El material formativo (incluido el de HTB, con erratas conocidas: "ventaja" mal calculada, modelos sombra con régimen distinto, umbral sin ruido) enseña la versión defectuosa.
- LiRA y RMIA son papers; llevarlos a una **herramienta de auditoría reproducible con controles metodológicos cableados** es el hueco.

# Lo que la defensa de 2026 te va a romper

La "defensa" relevante en este proyecto no es un WAF: es que **el modelo bien entrenado no filtra**, y que la ley no acepta la prueba.

- **Los modelos grandes filtran poco por construcción.** Datasets enormes vistos pocas veces, como demostró Duan et al., producen MIAs cercanos al azar. Para un LLM pre-entrenado, el veredicto honesto va a ser casi siempre «no medible». <mark style="background: #8000E1A6;">El territorio donde el MIA sí funciona es el modelo pequeño, sobreajustado y entrenado sobre pocos datos sensibles</mark> — el clasificador de riesgo crediticio, el modelo de diagnóstico del hospital, el *fine-tune* sobre datos de clientes. Ahí es donde el proyecto tiene valor, y conviene decirlo en el alcance en vez de prometer auditar GPT.
- **DP-SGD funciona, y Opacus lo hace fácil.** Un objetivo que ya entrena con privacidad diferencial va a dar negativo. Eso no resta: medir la caída de fuga bajo DP-SGD **es** el entregable de verificación para un equipo que ha invertido en ello y quiere saber si le ha servido.
- **El MIA no prueba lo que un abogado necesita.** Hay trabajo explícito sobre esto (*Membership Inference Attacks Cannot Prove that a Model Was Trained On Your Data*), y afecta de lleno a la funcionalidad de informe de cumplimiento: un TPR alto es evidencia de **fuga estadística**, no prueba jurídica de que un registro concreto se usó para entrenar. El informe tiene que distinguir las dos afirmaciones de forma explícita, porque un cliente que las confunda construirá un argumento legal sobre una base que no lo sostiene.
- **El acceso se está cerrando.** Las APIs comerciales devuelven cada vez menos: etiqueta en vez de scores, scores truncados, logits nunca. Caja negra pura es mucho más débil que caja gris, y el nivel de acceso tiene que ir en la cabecera del informe, no en un apéndice.

# Por qué Python

Es entrenar y consultar modelos de ML: `pytorch`/`scikit-learn` para los modelos sombra, `numpy`/`scipy` para la calibración estadística de LiRA (razón de verosimilitud gaussiana) y las curvas ROC. Todo el tooling de privacidad (ML Privacy Meter, ART, MIMIR, Opacus para DP-SGD) es Python. Es, literalmente, el único ecosistema donde este proyecto es viable sin reimplementar el framework de ML.

# Arquitectura

La arquitectura debe **hacer difícil equivocarse en la metodología**, porque ahí es donde falla casi todo MIA publicado. Tres decisiones estructurales, y la tercera es nueva:

1. El régimen de entrenamiento de los modelos sombra se **deriva del objetivo**, no se configura aparte, forzando la fidelidad que la premisa del ataque exige.
2. El evaluador solo expone **TPR@low-FPR y precisión balanceada**, y **se niega a reportar** una "ventaja" cruda sobre un conjunto desbalanceado.
3. El **baseline ciego corre siempre**, y si gana, el evaluador no emite cifra: emite un diagnóstico de sesgo del conjunto de evaluación.

La métrica correcta y sus controles están cableados en el diseño, no delegados al usuario.

```mermaid
flowchart TB
  TGT["Modelo objetivo<br/>(caja negra/gris)"] --> REG["Régimen inferido<br/>(regularización, early stop)"]
  REG --> SHW["Entrenador de<br/>modelos sombra"]
  SHW --> ATK{"Ataque (Strategy)"}
  ATK --> LOSS["Clásico (pérdida)"]
  ATK --> LIRA["LiRA"]
  ATK --> RMIA["RMIA"]
  DATA["Conjunto de evaluación"] --> BLIND["Brazo ciego<br/>(fecha, bag-of-words, n-gramas)<br/>NO consulta el modelo"]
  LIRA --> EVAL["Evaluador<br/>ROC · TPR@0,1%/1% · bal-acc"]
  RMIA --> EVAL
  LOSS --> EVAL
  BLIND --> GUARD["Guardia metodológica"]
  EVAL --> GUARD
  GUARD --> OUT{"¿el ciego gana?"}
  OUT -->|sí| BLOCK["BLOQUEADO:<br/>el conjunto está sesgado"]
  OUT -->|no| RPT["Informe con cifra válida"]
```

- **Régimen inferido**: replica arquitectura y regularización del objetivo; sin esto, los shadow models no representan y el ataque miente.
- **Ataques** (Strategy): clásico / LiRA / RMIA bajo una interfaz común.
- **Brazo ciego**: los baselines triviales, como control permanente. Barato de ejecutar y el que decide si todo lo demás vale.
- **Guardia metodológica**: compara ataque vs ciego, comprueba balance y régimen, y **bloquea** si algo falla. Es la pieza que hace del proyecto una herramienta de auditoría y no otra implementación más.

## El orden de las comprobaciones

Lo que distingue a `memberaudit` es que las comprobaciones van **antes** del resultado, no después. Entrenar N modelos sombra es caro; descubrir luego que el conjunto estaba sesgado es tirar el cómputo.

```mermaid
flowchart TB
  A["Conjunto de evaluación"] --> B{"¿Balanceado?"}
  B -->|no| STOP1["PARAR: la 'ventaja'<br/>no es interpretable"]
  B -->|sí| C["Ejecutar brazo ciego<br/>(minutos, sin modelo)"]
  C --> D{"¿AUC del ciego<br/>≈ azar?"}
  D -->|no| STOP2["PARAR: desplazamiento<br/>de distribución detectado.<br/>Rehacer la partición"]
  D -->|sí| E{"¿Régimen del objetivo<br/>inferible y replicable?"}
  E -->|no| WARN["Continuar marcando<br/>el resultado como no calibrado"]
  E -->|sí| F["Entrenar N sombras<br/>(horas/días de GPU)"]
  F --> G["LiRA / RMIA"]
  G --> H["TPR@low-FPR<br/>+ intervalos bootstrap"]
  H --> I["Informe, con el nivel de acceso<br/>y el AUC del ciego en la cabecera"]
```

<mark style="background: #FFB8EBA6;">El brazo ciego cuesta minutos y protege días de GPU</mark>: es la comprobación con mejor relación coste-beneficio de todo el proyecto, y es la que la literatura demuestra que casi nadie hace.

Decisión de ingeniería: LiRA exige entrenar N modelos sombra (caro), así que el diseño separa el **entrenamiento (cacheable, reutilizable entre corridas)** del ataque, y ofrece RMIA como camino eficiente cuando el presupuesto de cómputo o de consultas aprieta.

# Stack de implementación (Python)

| Capa | Librería | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Modelos | `pytorch` / `scikit-learn` | Entrenar objetivo y sombra; PyTorch para redes, sklearn para modelos clásicos — todo el tooling de privacidad es Python | Otro ecosistema — sin librerías de MIA |
| Estadística | `numpy` / `scipy.stats` | La razón de verosimilitud de LiRA es gaussiana; curvas ROC, TPR@FPR y bootstrap con `scipy` | Métricas a ojo — el error que el proyecto corrige |
| Base MIA | `ml_privacy_meter` / ART / `MIMIR` | Implementaciones a extender, no a reescribir; encima se añaden el foco en TPR@low-FPR, el brazo ciego y la guardia | Reimplementar el ataque desde cero |
| Brazo ciego | `scikit-learn` (bag-of-words, n-gramas) + reglas de fecha | Los baselines son deliberadamente triviales: esa es su virtud como control | Omitirlo — invalida todo el resto |
| Defensas | `opacus` | DP-SGD de referencia para el modo "auditar la defensa" y verificar que ε se traduce en robustez | Implementar DP-SGD a mano — contabilidad delicada |
| Reproducibilidad | semillas + `dvc`/`mlflow` | Semillas y versionado de datos y modelos → la auditoría es repetible y defendible | Corridas sin traza — no auditable |

> **Transversal**: `uv`, `ruff`, `mypy --strict`, `rich`/`structlog`, `uv tool`/`pipx` — detalle en [[34 - Estándar de ingeniería del catálogo Python]].

# Plan de implementación por fases

1. **Guardia metodológica + brazo ciego + ataque clásico (semana 1)**: el orden invertido respecto a la versión anterior de esta nota. Primero los controles: balance, baseline ciego y bloqueo. Luego el MIA basado en pérdida sobre un modelo de laboratorio sobreajustado, reportando ROC y TPR@1 %FPR. **Los controles antes que los ataques, porque son lo que hace válido el resto.**
2. **Modelos sombra fieles**: entrenamiento de N sombras con régimen derivado del objetivo, cacheable entre corridas.
3. **LiRA + RMIA**: los ataques del estado del arte bajo la interfaz común; RMIA para el caso de presupuesto ajustado.
4. **Auditoría de defensas + informe**: medir la caída de fuga bajo DP-SGD/PATE, análisis por-registro (outliers), y el informe en lenguaje de riesgo **con la distinción explícita entre evidencia estadística y prueba jurídica**.

# Cosas a tener en cuenta

> [!warning]+ La metodología ES el proyecto
> Un MIA con modelos sombra que no replican el régimen del objetivo, evaluado por "ventaja" sobre un conjunto desbalanceado, o sobre una partición con desplazamiento de distribución, produce un número sin sentido. El valor entero de `memberaudit` está en hacerlo bien. Copiar la implementación defectuosa de un tutorial es exactamente el error a evitar — y, según la literatura de 2024-2025, es lo que hace casi toda la literatura.

- **El acceso al objetivo condiciona el ataque.** Caja negra (solo la etiqueta) es mucho más débil que caja gris (scores/logits). Reportar bajo qué modelo de acceso se midió; no mezclar.
- **Entrenar N modelos sombra es caro.** LiRA necesita varios; RMIA es más eficiente. Modelar el coste y ofrecer el ataque proporcionado al presupuesto.
- **La fuga es por-ejemplo, no uniforme.** Los outliers y los registros raros filtran mucho más que la media. Una cifra global esconde el riesgo real de los individuos vulnerables — reportar la cola, no solo el promedio.
- **DP no es binario.** Un ε alto "cumple" DP y aun así filtra. Verificar la robustez empírica al MIA, no fiarse del ε declarado.
- **Fuga estadística ≠ prueba de entrenamiento.** Es una distinción legal, no un matiz técnico, y hay literatura específica. El informe no puede dejar que el cliente las confunda.

# Dónde se tuerce

- **Implementar LiRA antes que la guardia.** Es el orden intuitivo y el que produce un número bonito e inválido. La guardia primero, aunque parezca que no es «el proyecto».
- **Elegir el dataset cómodo.** La tentación es construir la partición miembro/no-miembro a posteriori, que es precisamente lo que introduce el desplazamiento de distribución. Partición limpia y conocida, con el train/test real del modelo.
- **Apuntar a un LLM.** Auditar la privacidad de un modelo de lenguaje grande suena mucho mejor y, según Duan et al., va a dar casi azar. El modelo pequeño y sobreajustado es donde el proyecto demuestra algo.
- **Vender el informe como prueba legal.** Es el fallo con más consecuencias y el menos técnico. El entregable afirma fuga medida, no procedencia probada.

# Fuera de alcance

No es un ataque de extracción de datos de entrenamiento textual (la memorización en LLM es tema aparte) ni de inversión de modelo. No entrena el modelo objetivo — lo audita. No implementa las defensas, las evalúa (Opacus/PATE ya existen). No produce prueba jurídica de procedencia de datos.

# El entregable

**Criterio de terminado.** Sobre un modelo de laboratorio sobreajustado y con partición train/test limpia, LiRA/RMIA reportan un TPR@1 %FPR significativo con intervalos de confianza y el brazo ciego sale en el azar (validando la cifra); sobre el mismo modelo entrenado con DP-SGD, la fuga cae de forma medible; y la herramienta **bloquea** tres intentos de evaluación sesgada —desbalance, mismatch de régimen y partición con desplazamiento temporal— en vez de emitir la cifra inflada.

**La métrica de impacto.** No es un TPR: es <mark style="background: #FF5582A6;">la tasa de evaluaciones sesgadas que la herramienta detecta y rechaza</mark>. Se construye un banco de evaluaciones deliberadamente defectuosas —incluyendo réplicas de los sesgos que Das et al. encontraron en datasets publicados— y se mide cuántas bloquea. La cifra que se enseña: «de N evaluaciones con sesgo conocido, rechaza N, y sobre las M limpias produce la misma TPR que ML Privacy Meter». Esa segunda mitad importa: demuestra que la guardia no es un filtro que rechaza todo.

**El laboratorio.** Tres modelos y dos particiones. Modelos: uno pequeño y deliberadamente sobreajustado (donde el MIA funciona), el mismo entrenado con DP-SGD vía Opacus (donde no debería), y uno bien regularizado (el control negativo). Particiones: una limpia con train/test conocido, y **una con desplazamiento temporal plantado a propósito** para que el brazo ciego la cace. Todo con semilla fijada y versionado, porque una auditoría que no se reproduce no es una auditoría.

**La demo.** El bloqueo. Treinta segundos: se le pasa una evaluación con desplazamiento temporal, la herramienta corre el brazo ciego en dos minutos, obtiene AUC 0,82 sin tocar el modelo, y se niega a continuar con el mensaje *«el conjunto de evaluación es separable sin el modelo: cualquier cifra de MIA sobre él mide la partición, no la fuga»*. Ninguna otra herramienta hace eso, y un auditor de privacidad entiende el valor al instante. El README abre con el dato de Das et al.: *en ocho conjuntos de evaluación publicados, un ataque que no mira el modelo gana al estado del arte*.

# Conexiones en el vault

Es la industrialización de todo el sub-tema de privacidad: [[00 - Amenazas de privacidad en modelos de ML]], [[01 - Por qué los modelos filtran pertenencia]], [[02 - El ataque de shadow models]], [[03 - Entrenar los shadow models y el clasificador de ataque]] y [[04 - Ejecución y evaluación del MIA]] (donde vive la errata de la "ventaja" que este proyecto corrige). La auditoría de defensas conecta con [[05 - Privacidad diferencial, épsilon y el mecanismo gaussiano]], [[06 - DP-SGD, clipping, ruido y contabilidad con Opacus]] y [[08 - PATE, ensemble de profesores y agregación con ruido]]; el arsenal, con [[13 - Arsenal para auditoría de privacidad]]. El presupuesto de consultas comparte modelo con [[12 - Fuzzer adversarial de clasificadores]] del tramo de Go.

> [!info]+ Fuentes
> - Das, Zhang, Tramèr (ETH Zurich), [*Blind Baselines Beat Membership Inference Attacks for Foundation Models*](https://arxiv.org/abs/2406.16201) — ataques ciegos que superan al SOTA en 8 conjuntos publicados, y la recomendación de evaluar con train/test limpio (consultado 2026-12-27).
> - Duan et al., [*Do Membership Inference Attacks Work on Large Language Models?*](https://arxiv.org/abs/2402.07841) (COLM 2024) — los MIA apenas superan al azar en LLM pre-entrenados; el paquete MIMIR.
> - Carlini et al., [*Membership Inference Attacks From First Principles*](https://arxiv.org/abs/2112.03570) (LiRA, IEEE S&P 2022) — TPR@low-FPR como métrica correcta.
> - Zarifzadeh et al., [*Low-Cost High-Power Membership Inference Attacks*](https://arxiv.org/abs/2312.03262) (RMIA) — ataque eficiente en muestras.
> - [*Membership Inference Attacks Cannot Prove that a Model Was Trained On Your Data*](https://arxiv.org/pdf/2409.19798) — el límite de lo que el informe puede afirmar legalmente.
> - NUS, [ML Privacy Meter](https://github.com/privacytrustlab/ml_privacy_meter) — base de auditoría a extender.
