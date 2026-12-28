---
tags:
  - Proyectos
  - Go
  - Active-Directory
  - Evasion
  - Tipo/Proyecto
Descripción: "Puntúa qué objetos de un dominio huelen a honeytoken antes de tocarlos, invirtiendo la literatura defensiva de despliegue de señuelos para convertirla en heurísticas ofensivas"
Fecha de actualización: 2026-12-28
Nota previa: "[[04 - Planificador de spraying con modelo de bloqueo]]"
Nota siguiente: "[[06 - Cartógrafo de pivoting y alcanzabilidad]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 3
Esfuerzo: 3-4 semanas
Lenguaje: Go
---

**Nombre propuesto**: `mirage`

La cuenta `svc_sqlbackup` tiene un `SPN` registrado, `Password never expires`, y en el campo `description` pone *"cuenta de servicio SQL — pwd en el share de TI"*. Es el mejor objetivo de Kerberoasting que has visto en el dominio. También es, con bastante probabilidad, <mark style="background: #FFB86CA6;">un honeytoken cuya única función es que la toques y el SOC sepa que estás dentro</mark>.

Los señuelos de identidad son producto de mercado, y hay literatura abundante sobre cómo desplegarlos bien. Toda esa literatura es un manual de instrucciones que el atacante puede leer al revés.

# El problema que resuelve

Un ejercicio evasivo se pierde por tocar lo que no había que tocar, y las trampas de identidad son el mecanismo con mejor relación señal/ruido que tiene un defensor: <mark style="background: #ADCCFFA6;">cualquier interacción con un objeto señuelo es sospechosa por definición, así que la alerta se dispara sin falsos positivos y con máxima prioridad</mark>. No hay umbral que superar ni comportamiento que promediar. En Defender for Identity esto es literal: una cuenta etiquetada como *honeytoken* genera alerta ante **cualquier** actividad de autenticación, sin aprendizaje previo ni umbral.

Frente a eso, el atacante no tiene nada. BloodHound ordena los caminos por facilidad de explotación, y un señuelo bien puesto es —por diseño— el camino más fácil del grafo. **La herramienta que usas para priorizar te lleva directamente a la trampa.**

# Alcance del proyecto

Un analizador que consume datos de enumeración de AD (recolección propia por LDAP, o el JSON de un `SharpHound`/`SoapHound` ya existente) y emite una puntuación de sospecha por objeto, con las razones desglosadas. No decide por ti: te da el razonamiento para que decidas.

Las heurísticas salen de invertir las guías de despliegue defensivo. Un señuelo tiene que parecer jugoso y a la vez nadie lo usa, y esa contradicción deja huella en los atributos:

| Señal | Por qué delata al señuelo |
| --- | --- |
| `lastLogon` nulo o antiquísimo con `pwdLastSet` reciente | La contraseña se rota (script de mantenimiento del señuelo) pero nadie inicia sesión jamás. Es la contradicción más difícil de disimular |
| `SPN` registrado sin servicio escuchando | Un `SPN` de `MSSQLSvc/host:1433` cuyo host no tiene el 1433 abierto no es una cuenta de servicio real |
| `description` demasiado servicial | Contraseñas insinuadas o rutas a shares en el campo de descripción. Ocurre en la vida real, pero es también el cebo más usado |
| Ausencia total de sesiones y de tickets | El objeto no aparece en ninguna sesión ni en logs de acceso a recursos |
| Antigüedad de creación anómala | Creado en lote junto a otros objetos "jugosos", fuera de la secuencia de altas de la organización |
| ACL demasiado conveniente | Un `GenericAll` de *Domain Users* sobre una cuenta privilegiada no aparece por accidente |
| `objectSid` fuera de la secuencia | Señuelos creados a posteriori rompen la correlación entre RID y fecha de creación de los objetos vecinos |
| Anomalía onomástica | El nombre no sigue el patrón del resto del dominio, o lo sigue *demasiado* bien comparado con las cuentas reales |

La salida útil no es un booleano sino un **triaje**:

```shell-session
$ mirage score --input bloodhound.zip --focus kerberoastable
svc_sqlbackup      RIESGO ALTO   (82/100)
  · lastLogon nunca, pwdLastSet hace 6 días         [+30]
  · SPN MSSQLSvc/srv-db02:1433, puerto cerrado      [+25]
  · description insinúa ubicación de credenciales   [+15]
  · RID 4871 fuera de secuencia temporal            [+12]
svc_iis_pool       riesgo bajo   (14/100)
  · sesiones observadas en 3 hosts los últimos 30 d [-20]
```

# Funcionalidades principales

- **Puntuación explicada**, nunca opaca. Cada punto sumado dice qué atributo lo justificó — es lo que permite al operador discrepar con criterio.
- **Calibración contra el propio dominio**: las heurísticas se normalizan sobre la población real. Una organización donde *todas* las cuentas de servicio tienen `lastLogon` vacío convierte esa señal en ruido, y la herramienta debe darse cuenta sola.
- **Modo pasivo puro**: todo se resuelve con lecturas LDAP normales de un usuario autenticado, sin tocar el objeto sospechoso. Consultar el estado de un señuelo no debe ser lo que dispare el señuelo.
- **Verificación lateral no intrusiva**: contrastar un `SPN` con un `TCP connect` al puerto declarado es barato y desambigua mucho, pero ya es tráfico. Debe ser opcional y quedar registrado.
- **Salida enriquecida hacia BloodHound**, marcando los nodos sospechosos para que la priorización visual deje de mentir.

# Funcionalidades secundarias

- **Perfil del dominio como artefacto propio**: la distribución real de `lastLogon`, de antigüedad de contraseña, de longitud de nombre y de secuencia de RID. Es el subproducto de la calibración y, por sí solo, un buen apartado de informe — le dice al cliente cómo es su propio parque.
- **Detección de altas en lote**: agrupar objetos por proximidad de RID y de `whenCreated` para encontrar la tanda en la que se plantaron los señuelos. Un despliegue de deception hecho en una tarde deja un bloque contiguo.
- **Contraste con lo que ve el grafo**: cruzar la puntuación con la centralidad del nodo en BloodHound. <mark style="background: #8000E1A6;">Un objeto con puntuación alta de señuelo *y* posición privilegiada en el grafo es el caso más peligroso</mark>, porque es exactamente el camino que la priorización automática va a recomendar primero.
- **Modo *purple***: el informe invertido, para el cliente — qué señuelos suyos son detectables y por qué, que es una auditoría de calidad de su despliegue de deception.
- **Extensión a otros dominios de señuelo**: ficheros canario en shares, claves AWS plantadas en repositorios, entradas señuelo en gestores de contraseñas. El modelo de puntuación explicada se reutiliza entero.

# Casos de uso y actores

**Actores:**

- **Red teamer en ejercicio evasivo**, el caso canónico: la prioridad es no disparar la alerta de máxima confianza.
- **Operador junior**, el destinatario menos obvio y quizá el más importante: convierte en heurísticas explícitas un instinto que hoy solo tiene el veterano y que no se transfiere.
- **Pentester en un dominio grande**, donde la revisión manual de 30.000 objetos no es una opción.
- **Equipo de deception del cliente** (uso defensivo): validar que sus señuelos no son detectables antes de confiar en ellos.

**Casos de uso:**

- Antes de Kerberoastear, ordenar los objetivos por sospecha y dejar fuera los dos que huelen a trampa.
- Antes de lanzar el plan de spraying de `sprayplan` (04), marcar en la lista las cuentas que no se bloquean nunca porque no quieren bloquearse.
- Explicarle a un compañero por qué esa cuenta tan apetecible es sospechosa, con cuatro razones y no con «me da mala espina».
- Entregar al cliente la lista de sus propios señuelos detectables, ordenada por lo fácil que es olerlos.

# Qué existe ya y dónde se queda corto

La asimetría es total y es lo que hace interesante el proyecto. Del lado defensivo hay producto maduro y mucha guía publicada —Microsoft documenta las buenas prácticas de honeytoken en Defender for Identity, TrustedSec publicó el patrón de la cuenta trampa para detectar spraying, Thinkst y Acalvio venden la capacidad, y hay proyectos que van más lejos y **plantan caminos falsos en el propio grafo de BloodHound** para desviar al atacante—.

Del lado ofensivo no hay nada equivalente. La detección de señuelos se hace hoy por instinto del operador experimentado, y ese instinto no escala a un dominio de 30.000 objetos ni se transfiere a un compañero junior. Convertirlo en heurísticas explícitas y auditables es aportación real.

# Lo que la defensa de 2026 te va a romper

> [!warning]+ Errata: la deception automática de Microsoft se retiró, y eso cambia el argumento
> La versión anterior de esta nota daba por hecho que Microsoft integraba señuelos «de serie». Hay que precisar, porque son dos cosas distintas y una ya no existe. La capacidad de **deception de Defender for Endpoint** —la que generaba y desplegaba automáticamente cuentas, hosts y cebos falsos— **se retiró de la vista previa pública**: el alta de nuevos tenants se bloqueó el 18 de agosto de 2025 y los señuelos y cebos existentes se eliminaron el 31 de octubre de 2025. Lo que **sí** sigue vivo es el etiquetado de *honeytoken* en **Defender for Identity**, que es otra cosa: no crea nada, se limita a marcar una cuenta existente para que cualquier actividad sobre ella genere alerta. <mark style="background: #FF5582A6;">La consecuencia refuerza el proyecto en lugar de debilitarlo</mark>: sin generación automática, los señuelos vuelven a desplegarse a mano, y lo que se despliega a mano arrastra precisamente las contradicciones de atributo que estas heurísticas buscan.

- **Y a la vez, ahí está el límite honesto del proyecto.** El etiquetado de MDI es metadata de la consola: **no cambia un solo atributo del objeto en el directorio**. Una cuenta real, usada, con sesiones y con historial, etiquetada como honeytoken, es indetectable desde LDAP — y dispara la misma alerta de máxima confianza. `mirage` detecta señuelos **mal desplegados**, que son la mayoría, no señuelos bien hechos. Decir esto en el README vale más que inflar la precisión.
- **La recolección se detecta, y la vía silenciosa dejó de serlo.** Alimentar el análisis requiere enumerar el directorio, y MDI cubre eso con la alerta de reconocimiento de principales de seguridad por LDAP (ID externo 2038), que tiene un periodo de aprendizaje de **diez días** tras desplegar el sensor. La alternativa que popularizó SOAPHound —recolectar por **ADWS** en lugar de por LDAP— era la salida hasta hace poco: las notas de versión de MDI de **enero de 2026** añadieron una alerta de *posible enumeración de Active Directory vía ADWS*. La vía tranquila de 2024 es la vía vigilada de 2026, y el proyecto debe asumir que **la recolección ya no es gratis** — motivo adicional para trabajar sobre un export que otro ya pagó.
- **La contramedida sigue siendo barata y ahora más probable.** Un defensor que lea esto puede darle sesiones sintéticas a sus señuelos y romper la mitad de las heurísticas. Con la deception automática retirada, los equipos que se tomen en serio el engaño van a hacerlo a mano y con más cuidado, no con menos.
- **El grafo también puede estar envenenado.** Hay técnica publicada para plantar aristas falsas en los datos que consume BloodHound. Si la entrada del análisis es un `SharpHound` zip, hay que contemplar que parte de lo que se puntúa no existe en el directorio.

# Por qué Go

Aquí el argumento no es la concurrencia: es el **tamaño del dato y el sitio donde se procesa**. Un export de `SharpHound` de un dominio grande son cientos de megabytes de JSON, y recorrerlo con `encoding/json` en modo *streaming* —token a token, sin cargar el documento entero en memoria— es directo en Go y es lo que permite analizar 30.000 objetos en una máquina del cliente sin consumir gigabytes.

El segundo motivo es el mismo del resto del tramo: un binario único que se ejecuta sobre un export, en el *jump box*, sin instalar nada. Y el tercero, la **verificación lateral**: contrastar cientos de `SPN` contra el puerto que declaran son cientos de `net.DialTimeout` concurrentes con presupuesto, que es una goroutine por comprobación y un limitador — el patrón nativo del lenguaje.

> [!important]+ El contraste con el proyecto 24
> El [[24 - Verificador de rutas de Active Directory]] resuelve un problema vecino y está en Python, con razón: lo suyo es **reimplementar la lógica de acceso efectivo de Windows**, y eso es razonamiento, no sistemas. `mirage` es estadística descriptiva sobre un dataset grande más un barrido de red: por eso cae del lado Go. La línea que separa ambos tramos está en el [[35 - Estándar de ingeniería del catálogo Go]].

# Arquitectura

El núcleo es un **motor de puntuación calibrada** y es puro: entra una población de objetos, salen puntuaciones con razones. La calibración es parte del núcleo, no un preproceso, porque cada señal necesita la distribución de la población para significar algo.

```mermaid
flowchart TB
  subgraph ING["Ingesta · adaptadores"]
    I1["SharpHound zip<br/>json streaming"]
    I2["SoapHound / ADWS"]
    I3["LDAP propio<br/>go-ldap + GSSAPI"]
  end
  ING --> NORM["Normalizador<br/>→ modelo de objeto único"]
  NORM --> CAL
  subgraph nucleo["Núcleo puro · sin red"]
    CAL["Calibrador de población<br/>distribuciones, cuantiles, MAD"]
    subgraph SC["Señales · interfaz común"]
      S1["Contradicción lastLogon ↔ pwdLastSet"]
      S2["SPN sin servicio"]
      S3["description servicial"]
      S4["Ausencia de sesiones"]
      S5["RID fuera de secuencia"]
      S6["Alta en lote"]
      S7["ACL conveniente"]
      S8["Anomalía onomástica"]
    end
    CAL --> SC
    SC --> AGG["Agregador<br/>puntuación + razones + confianza"]
  end
  VER["Verificación lateral opcional<br/>TCP connect con presupuesto"] -.confirma S2.-> AGG
  AGG --> OUT1["Triaje CLI<br/>ordenado y explicado"]
  AGG --> OUT2["Enriquecimiento BloodHound<br/>OpenGraph: nodos marcados"]
  AGG --> OUT3["Perfil del dominio<br/>subproducto de la calibración"]
  AGG -.puntuaciones.-> SPRAY["sprayplan · 04"]
```

Cada señal implementa la misma interfaz de dos métodos —puntuar un objeto dada la población, y explicar por qué— y eso es lo que permite añadir una señal nueva sin tocar el agregador, y probar cada una por separado contra una población sintética construida a mano.

# Stack de implementación (Go)

| Capa | Elección | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Ingesta de exports | `encoding/json` con `Decoder.Token` + `archive/zip` | Un export de dominio grande son cientos de MB; el modo *streaming* lo recorre sin cargarlo entero. Ambos son stdlib | `json.Unmarshal` a un mapa — reserva el documento completo en memoria y se cae en un dominio grande |
| LDAP propio | `go-ldap/ldap/v3` + `jcmturner/gokrb5` | Misma pieza que el proyecto 04: con los defaults de Windows Server 2025 hace falta firma y channel binding | Simple bind — falla contra un DC 2025 nuevo, y el fallo parece «no hay datos» |
| Estadística de calibración | `gonum.org/v1/gonum/stat` | Cuantiles y **desviación absoluta mediana (MAD)** en vez de media y desviación típica: la población de un dominio tiene colas largas y la media no describe nada | Umbrales fijos — la crítica central que el propio proyecto hace a las herramientas actuales |
| Verificación lateral | `net.DialTimeout` + `errgroup.SetLimit` + `x/time/rate` | Cientos de comprobaciones de puerto con presupuesto y cancelación; cada una queda registrada | Barrido sin límite — convierte una verificación en un escaneo que el cliente verá |
| Comparación de nombres | Distancia de edición sobre los tokens del nombre, no sobre la cadena | El patrón onomástico de un dominio es `<inicial><apellido>` o `svc_<servicio>`: lo que importa es la **forma**, no la similitud literal | Levenshtein sobre el nombre completo — mide parecido entre nombres, no conformidad con el patrón |
| Salida a BloodHound | Formato **OpenGraph** | Es la vía soportada para añadir nodos y propiedades propias al grafo sin parchear el ingestor | Modificar el zip de SharpHound — frágil y se rompe con cada cambio de esquema |
| Modelo de objeto | Tipos de valor con `Option`-like explícito para ausencia | `lastLogon` **ausente** y `lastLogon = 0` son cosas distintas y la señal principal depende de distinguirlas. El valor cero de Go las confunde | `int64` crudo — convierte «no tengo el dato» en «nunca inició sesión», que es la señal estrella. Falso positivo garantizado |
| Trazas | `log/slog` JSON | Cada punto sumado trazado; la explicación es el producto | `fmt.Printf` |
| CLI | `spf13/cobra` | `score`, `profile`, `verify`, `export` | Flags a mano |

# Plan de implementación por fases

1. **Ingesta y modelo de objeto (días 1-4).** Lectura *streaming* del zip de SharpHound, normalización a un modelo propio, y —lo crítico— la distinción explícita entre atributo ausente y atributo a cero. Probado contra un export real de un laboratorio.
2. **Calibrador de población (días 5-8).** Distribuciones, cuantiles y MAD sobre las señales numéricas, y el subcomando `profile` que emite el perfil del dominio. Sin señales todavía: el criterio es que el perfil describa bien un dominio realista.
3. **Señales y agregador (días 9-15).** Las ocho señales, cada una como implementación de la interfaz común, probadas por separado contra poblaciones sintéticas. El agregador con puntuación, razones y confianza. Al final de esta fase `mirage score` ya ordena.
4. **Verificación lateral y enriquecimiento (días 16-20).** `TCP connect` con presupuesto para desambiguar los `SPN`, y la salida OpenGraph que marca los nodos en BloodHound.
5. **Calibración fina y entregable (días 21+).** Ajuste de pesos contra el laboratorio con señuelos reales, modo *purple*, y el informe con el falso positivo documentado.

# Cosas a tener en cuenta

> [!warning]+ Esto genera falsos positivos y hay que asumirlo
> Las cuentas de servicio abandonadas reales se parecen mucho a un señuelo: nadie inicia sesión, la descripción es antigua y el `SPN` apunta a un servidor que ya no existe. <mark style="background: #FF5582A6;">Una herramienta que vete objetivos legítimos te quita hallazgos buenos</mark>. Por eso la salida es una puntuación con razones y no una lista negra: la decisión la toma el operador, la herramienta solo evita que la tome a ciegas.

- **La calibración es la diferencia entre útil e inútil.** Umbrales fijos fallan porque cada dominio tiene su normalidad. La única forma de que las señales signifiquen algo es medirlas contra la distribución del propio dominio.
- **Cuidado con lo que la propia enumeración dispara.** Recolectar sesiones (`-c All` de SharpHound) es ruidoso de por sí y algunas defensas lo alertan. Si el objetivo es no ser visto, la recolección debe limitarse a lo que se saca del DC por LDAP — o, mejor, trabajar sobre un export que ya existía.
- **La contramedida existe y es barata.** Un defensor que lea esto puede darle sesiones sintéticas a sus señuelos y romper la mitad de las heurísticas. Vale la pena decirlo en el informe: <mark style="background: #8000E1A6;">un señuelo detectable es un señuelo inútil, así que este proyecto también es un test de calidad del despliegue de deception del cliente</mark>. Ese doble uso es lo que lo hace muy vendible en un ejercicio *purple*.
- **`lastLogon` no se replica entre DC.** Es la trampa técnica del proyecto: el atributo es local a cada controlador y el valor «bueno» exige consultar a todos o usar `lastLogonTimestamp`, que se replica pero con una latencia de hasta 14 días por defecto. <mark style="background: #FFB8EBA6;">Leer `lastLogon` de un solo DC y concluir «nunca inició sesión» es el falso positivo más fácil de cometer</mark>, y es precisamente la señal de más peso.
- **No es solo AD.** El mismo razonamiento aplica a ficheros canario en shares, claves AWS plantadas en repositorios y entradas señuelo en gestores de contraseñas. Buen camino de ampliación una vez validado el modelo.

# Dónde se tuerce

- **Se implementan las señales antes que el calibrador.** Es el orden tentador y produce exactamente la herramienta de umbrales fijos que el proyecto critica. Sin la fase 2, las ocho señales son ruido con nombres bonitos.
- **Se persigue la precisión en vez de la explicación.** La tentación de entrenar un clasificador sobre un dataset de señuelos conocidos. Aparte de que el dataset no existe, un veredicto sin razones es inútil aquí: el valor es que el operador pueda discrepar, y para discrepar necesita ver el porqué.
- **Se confunde «no tengo el dato» con «el dato es cero».** El bug específico de este proyecto, y lo bastante caro como para estar en el stack y en los *gotchas*. Si se mete tarde, hay que revisar las ocho señales.
- **Se amplía a otros dominios de señuelo antes de validar AD.** Ficheros canario y claves plantadas son la rama fácil; el modelo no está validado hasta que ordena bien un dominio con señuelos reales mezclados con cuentas abandonadas reales.

# Fuera de alcance

No explota nada ni intenta desactivar señuelos: solo los identifica. Y no pretende certeza — el objetivo es reducir la probabilidad de pisar una trampa, no eliminarla. No recolecta por su cuenta si hay un export disponible, no modifica el directorio, y no detecta señuelos cuya única marca es una etiqueta en la consola del defensor, porque desde el directorio son invisibles.

# El entregable

**Criterio de terminado.** En un laboratorio con señuelos desplegados según las guías de Microsoft y TrustedSec, mezclados con cuentas de servicio reales y con cuentas abandonadas reales, la herramienta los ordena por sospecha con los señuelos arriba y explica cada punto; la calibración se adapta a un segundo dominio con una normalidad distinta sin tocar los pesos; y una cuenta real meramente etiquetada como honeytoken sale con puntuación baja y la herramienta **lo declara como límite conocido** en vez de fallar en silencio.

**La métrica de impacto.** <mark style="background: #FF5582A6;">La posición media del señuelo en la lista que BloodHound recomienda, frente a su posición en la lista reordenada</mark>. La forma de la cifra es «de los cinco objetivos que BloodHound pone primero por facilidad, N son señuelos; tras reordenar, los cinco primeros son reales». Es el argumento entero del proyecto medido en un número. La métrica de apoyo, la incómoda y la que pedirá un revisor: la tasa de falsos positivos sobre **cuentas abandonadas reales**, contada a mano una por una, porque es el error que le cuesta hallazgos al operador.

**El laboratorio.** GOAD o `samba` como base, con un script que planta tres poblaciones mezcladas y etiquetadas como verdad-terreno: señuelos desplegados según la guía de Microsoft, señuelos desplegados según el patrón de TrustedSec, y cuentas de servicio **abandonadas de verdad** —`SPN` hacia un host que ya no existe, `description` de 2019, sin sesiones—. Esa tercera población es la que hace honesto el laboratorio; sin ella, cualquier heurística parece perfecta. Un cuarto grupo con sesiones sintéticas, para medir cuánto cuesta romper las heurísticas.

**La demo.** La reordenación, en treinta segundos: la vista de objetivos Kerberoasteables de BloodHound con el mejor candidato arriba, y al lado la misma lista tras `mirage`, con ese candidato marcado en rojo y cuatro razones concretas debajo. El README abre con el problema: *la herramienta que usas para priorizar te lleva primero a la trampa, porque la trampa está diseñada para ser el camino más fácil*.

# Conexiones en el vault

La perspectiva defensiva del engaño está en el bloque de doctrina defensiva de Blue Team; la lógica de por qué el defensor invierte en trampas y qué le cuesta al atacante, en [[01 - Frameworks de threat intelligence y la Pyramid of Pain]]. La técnica que más se beneficia de este filtro es el Kerberoasting de [[28 - Kerberoasting]], y el cruce con el planificador de [[04 - Planificador de spraying con modelo de bloqueo]] es directo y bidireccional. Comparte con el [[09 - Priorizador de superficie de ataque]] el principio de puntuar por anomalía calibrada contra la población propia, y con el [[24 - Verificador de rutas de Active Directory]] el objetivo de que el grafo deje de mentir —aunque por otra vía—. El contrato de ingeniería del tramo está en el [[35 - Estándar de ingeniería del catálogo Go]].

> [!info]+ Fuentes
> - Microsoft, [*Deceptive defense — best practices for identity based honeytokens in Defender for Identity*](https://techcommunity.microsoft.com/blog/microsoftthreatprotectionblog/deceptive-defense-best-practices-for-identity-based-honeytokens-in-microsoft-def/3851641) — cómo se despliegan; leído al revés, cómo se detectan.
> - Microsoft Learn, [*Compromised credential alerts*](https://learn.microsoft.com/en-us/defender-for-identity/compromised-credentials-alerts) — la alerta de actividad sobre honeytoken y por qué no tiene umbral ni aprendizaje (consultado 2026-12-28).
> - Microsoft, [MC1137611 — *Deception feature in Microsoft Defender for Endpoint will be retired from public preview*](https://mc.merill.net/message/MC1137611) — bloqueo de altas el 18 de agosto de 2025 y eliminación de señuelos y cebos el 31 de octubre de 2025; el dato que corrige la versión anterior de esta nota.
> - Microsoft Learn, [*What's new in Defender for Identity*](https://learn.microsoft.com/defender-for-identity/whats-new) — la alerta de enumeración de AD vía ADWS (enero de 2026) y el periodo de aprendizaje de la alerta de reconocimiento LDAP.
> - TrustedSec, [*Detecting Password Spraying with a Honeypot Account*](https://trustedsec.com/blog/detecting-password-spraying-with-a-honeypot-account) — el patrón concreto que este proyecto busca evitar.
> - APT29a, [*Deploying honeytokens in Active Directory & how to trick attackers with deceptive BloodHound paths*](https://apt29a.blogspot.com/2019/11/deploying-honeytokens-in-active.html) — el envenenamiento del grafo, que es el motivo de no fiarse de la priorización por facilidad.
