---
tags:
  - Proyectos
  - Python
  - Active-Directory
  - Tipo/Proyecto
Descripción: "Enumera las tres delegaciones Kerberos (unconstrained, constrained, RBCD) y traza las cadenas de abuso completas, coerción incluida, que BloodHound modela mal"
Fecha de actualización: 2026-12-27
Nota previa: "[[26 - Auditor de inferencia de pertenencia]]"
Nota siguiente: "[[28 - Diferenciador de parseo WAF ↔ aplicación]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 4
Esfuerzo: 4 semanas
Lenguaje: Python
---

**Nombre propuesto**: `delegmap`

La delegación de Kerberos es uno de los caminos más rentables a Domain Admin y uno de los peor mapeados. Hay tres sabores —*unconstrained*, *constrained* (con o sin protocol transition) y *resource-based* (RBCD)— cada uno con su primitiva de abuso (`S4U2Self`/`S4U2Proxy`, robo de TGT, escritura de `msDS-AllowedToActOnBehalfOfOtherIdentity`), y su explotación suele requerir un segundo ingrediente: **coaccionar** a un objetivo para que autentique. BloodHound modela algunas aristas de delegación, pero la cadena completa —"puedo escribir este atributo, y puedo coaccionar a este DC, luego puedo suplantar a este admin"— queda fragmentada. `delegmap` <mark style="background: #ADCCFFA6;">enumera las tres delegaciones y traza la cadena de abuso entera</mark>, coerción incluida.

Estándar de ingeniería y stack común: [[34 - Estándar de ingeniería del catálogo Python]].

# El problema que resuelve

El operador que domina AD sabe reconocer una delegación explotable, pero reconstruir a mano todas las cadenas en un dominio grande es lento y se pierden combinaciones. Los datos están repartidos en atributos concretos (`userAccountControl` con `TRUSTED_FOR_DELEGATION`, `msDS-AllowedToDelegateTo`, `msDS-AllowedToActOnBehalfOfOtherIdentity`), y la explotabilidad depende de a) qué delegación existe, b) si controlas o puedes obtener la cuenta origen, c) si puedes escribir el atributo RBCD del destino, y d) si tienes un método de coerción hacia una cuenta interesante. `delegmap` cruza los cuatro y **enumera las cadenas viables ordenadas por impacto**, señalando el eslabón que falta cuando la cadena está incompleta.

# Alcance del proyecto

Tres piezas:

1. **Enumerador de delegación.** Vía LDAP (Impacket/`ldap3`) o ADWS, recoge todas las cuentas con delegación: `TRUSTED_FOR_DELEGATION` (unconstrained) y `TRUSTED_TO_AUTH_FOR_DELEGATION`, los SPN de `msDS-AllowedToDelegateTo` (constrained), y quién figura en `msDS-AllowedToActOnBehalfOfOtherIdentity` (RBCD). También quién tiene permiso de **escritura** sobre ese atributo en cada objeto (la primitiva para *montar* un RBCD).
2. **Modelo de coerción.** Cataloga los métodos de coerción disponibles (PetitPotam, PrinterBug, ShadowCoerce, DFSCoerce…) y qué cuentas de máquina/DC son coaccionables — el ingrediente que convierte una delegación "teórica" en explotable.
3. **Constructor de cadenas.** Con `networkx`, une: principal controlado → (escritura RBCD | control de cuenta con delegación | **creación de dMSA**) → coerción de objetivo → suplantación vía S4U → acceso privilegiado. Emite cada cadena con sus pasos, el comando de referencia por paso, y su impacto (¿lleva a DA? ¿a un DC? ¿a un servidor concreto?).

# La primitiva que faltaba: dMSA y BadSuccessor

En mayo de 2025, Yuval Gordon (Akamai) publicó **BadSuccessor**, un abuso de las *delegated Managed Service Accounts* (dMSA) de Windows Server 2025. El mecanismo de migración de dMSA permite que una cuenta **herede los permisos de su predecesora**, y el atributo que establece esa sucesión se puede escribir con permisos relativamente modestos. El dato que lo volvió urgente: <mark style="background: #FF5582A6;">en el 91 % de los entornos examinados por Akamai existían usuarios fuera del grupo de administradores de dominio con los permisos suficientes</mark> para ejecutarlo. Recibió **CVE-2025-53779** y se parcheó en agosto de 2025.

Que esté parcheado no lo saca del proyecto, y conviene entender por qué:

| Aspecto | Qué significa para `delegmap` |
| - | - |
| El parche corrige la **escalada** a privilegios de la cuenta predecesora | Pero la relación de sucesión dMSA **sigue existiendo** como arista de identidad en el grafo |
| La primitiva es «quién puede crear o modificar un dMSA en qué OU» | Es exactamente el mismo tipo de arista que «quién puede escribir el atributo RBCD»: una **capacidad de escritura que fabrica delegación** |
| Los entornos con Windows Server 2025 son minoría todavía | Y por eso casi nadie la audita. Una herramienta que la enumera hoy va por delante del tooling general |
| El permiso necesario es modesto y abunda | Si el 91 % de los entornos lo tenía, el valor de reportarlo es alto aunque el impacto directo esté mitigado |

> [!important]+ El patrón, no el CVE
> BadSuccessor valida la tesis arquitectónica de `delegmap`: <mark style="background: #8000E1A6;">la delegación no es solo lo que está configurado, es lo que **puedes configurar**</mark>. RBCD lo demostró en 2019 (si puedes escribir el atributo, te fabricas la delegación); dMSA lo repite en 2025 con otro atributo. El grafo tiene que modelar **capacidades de escritura que crean delegación** como clase de arista de primera, no como un caso especial de RBCD. Así, la próxima primitiva de la misma familia entra como una entrada de catálogo y no como un rediseño.

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| --- | --- |
| Enumeración de los tres tipos de delegación | Unconstrained/constrained/RBCD tienen abusos distintos; tratarlos juntos y bien es lo que da el mapa completo |
| Detección de escritura sobre el atributo RBCD | La primitiva ofensiva más rentable de 2020+: si puedes escribir `AllowedToActOnBehalf`, montas tu propia delegación |
| **Enumeración de la superficie dMSA** | Quién puede crear o modificar dMSA y en qué OU: la misma clase de primitiva, y casi nadie la audita todavía |
| Modelo de coerción integrado | La delegación sin un método de coerción suele ser inerte; unir ambos es lo que BloodHound no hace de forma completa |
| Cadenas con el eslabón que falta señalado | Una cadena incompleta ("tendrías esto si consiguieras coaccionar X") es una guía de próximos pasos, no un descarte |
| Priorización por impacto | Ordena por destino (DA, DC, servidor sensible), no por longitud; una cadena de 2 pasos a DA vale más que una de 5 a un file server |

# Funcionalidades secundarias

- **Unconstrained + coerción de DC**: el camino clásico "coacciona al DC hacia una máquina con unconstrained → captura su TGT → DCSync", modelado explícitamente.
- **Constrained con protocol transition (S4U2Self)**: distinguir la delegación con `TRUSTED_TO_AUTH_FOR_DELEGATION` (peligrosa: suplanta a cualquiera) de la que exige un ticket reenviable.
- **Verificación de mitigaciones**: marcar cuentas `Protected Users` o con `Account is sensitive and cannot be delegated`, que rompen la cadena — evita perseguir fantasmas (enlaza con el verificador de rutas AD).
- **Export a BloodHound vía OpenGraph**: desde la v8.0 (agosto de 2025) hay tipos de nodo y arista propios por API (`/api/v2/custom-nodes`, `/api/v2/extensions-edges`) con carga JSON y `source_kind`. Las cadenas de delegación dejan de ser un apéndice del informe y pasan a ser navegables en el grafo del cliente. El detalle de la integración y sus límites está en [[23 - Verificador de rutas de Active Directory]], con el que `delegmap` comparte formato.

# Casos de uso y actores

- **Red teamer / pentester de AD** buscando el camino más corto a DA cuando las rutas obvias están mitigadas.
- **Consultor de hardening**: mostrar al cliente sus delegaciones peligrosas y qué cuenta las hace explotables.
- **Investigación de AD**: caracterizar la prevalencia de delegación mal configurada en dominios reales.

# Qué existe ya y dónde se queda corto

- **Impacket** (`findDelegation.py`, `getST.py`, `rbcd.py`) da las primitivas: enumerar, pedir tickets S4U, escribir RBCD. Son piezas sueltas; no construyen la cadena ni integran la coerción.
- **BloodHound** modela `AllowedToDelegate` y algo de RBCD, pero la cadena completa con **coerción** y con la primitiva de *escritura* del atributo queda incompleta o requiere queries Cypher manuales expertas. La superficie dMSA no está cubierta de serie.
- **Coercer / PetitPotam / etc.**: excelentes para coaccionar, pero no saben nada de qué delegación hay al otro lado.
- **Scripts de detección de BadSuccessor**: enumeran el permiso concreto, aisladamente; no lo encadenan con el resto del grafo de delegación.

El hueco: **unir enumeración de delegación + primitivas de escritura (RBCD y dMSA) + coerción en cadenas de abuso completas y priorizadas**.

# Lo que la defensa de 2026 te va a romper

- **Enumerar delegación por LDAP es recon detectado.** Es el mismo problema del proyecto vecino: Defender for Identity alerta sobre consultas amplias de reconocimiento, y leer atributos de delegación en todo el dominio lo es. La vía silenciosa hoy es **ADWS (puerto 9389)**: `SOAPHound` demostró que la recolección completa se puede hacer por ahí, `Soaphound.py` lo hace en Python, y la telemetría defensiva sobre ADWS es mucho más escasa porque todo RSAT lo usa. Para `delegmap` eso significa **el mismo adaptador de recolección que `pathcheck`**, compartido entre ambos proyectos.
- **Las mitigaciones por defecto han avanzado.** `Protected Users`, la marca `Account is sensitive and cannot be delegated` y el endurecimiento reciente de Kerberos invalidan rutas que los tutoriales siguen enseñando. Reportar una cadena mitigada es el error más caro ante un cliente competente.
- **La coerción es el eslabón vigilado.** PetitPotam, PrinterBug y familia llevan años en las reglas de detección; los DC parcheados rechazan varios de los métodos clásicos. El catálogo de coerción tiene que llevar **estado de parcheo y de detección por método**, no ser una lista plana. <mark style="background: #FFB8EBA6;">Una cadena cuyo único método de coerción está parcheado no es una cadena</mark>, y decirlo es parte del valor.
- **Unconstrained está desapareciendo.** Es la delegación que más alerta genera y la que más campañas de hardening han retirado. El proyecto no puede apoyar su demostración en ella: RBCD y dMSA son el territorio actual.

# Por qué Python

Impacket es la implementación de referencia de Kerberos y de los abusos de delegación (S4U, RBCD) fuera de .NET, y es Python; las herramientas de coerción (Coercer) también, y `Soaphound.py` da la recolección silenciosa. `ldap3` lee los atributos, `networkx` construye las cadenas. Reimplementar S4U2Self/S4U2Proxy y el parseo de tickets en otro lenguaje sería reescribir Impacket; aquí es orquestarlo.

# Arquitectura

El proyecto es un **constructor de cadenas sobre un grafo tipado**, donde los nodos son principales/recursos y las aristas son capacidades (control de cuenta, escritura RBCD, creación de dMSA, coerción disponible, delegación existente). Una "cadena de abuso" es un camino que combina aristas de tipos distintos. Modelar cada tipo de delegación con su **semántica exacta** —y no mezclarlas— es la decisión que evita cadenas falsas; separar *viabilidad teórica* de *ejecución* es la que mantiene la herramienta del lado seguro (mapea, no dispara).

```mermaid
flowchart TB
  COL{"Recolección<br/>(LDAP | ADWS | offline)"} --> ENUM["Enumerador de delegación<br/>(unconstrained/constrained/RBCD)"]
  COL --> WR["Detector de capacidades de escritura<br/>(AllowedToActOnBehalf · dMSA)"]
  ENUM --> G["Grafo tipado"]
  WR --> G
  COER["Catálogo de coerción<br/>(método + parcheo + detección)"] --> G
  MIT["Mitigaciones<br/>(Protected Users, sensitive)"] --> G
  G --> CH["Constructor de cadenas<br/>(networkx)"]
  CH --> PRIO["Priorización por impacto<br/>(DA / DC / servidor)"]
  PRIO --> OUT["Playbook + aristas OpenGraph"]
```

- **Enumerador**: lee UAC (`TRUSTED_FOR_DELEGATION`, `TRUSTED_TO_AUTH_FOR_DELEGATION`), `msDS-AllowedToDelegateTo`, `msDS-AllowedToActOnBehalfOfOtherIdentity`. Cada tipo, su modelo.
- **Detector de capacidades de escritura**: quién puede escribir el atributo RBCD y quién puede crear o modificar un dMSA. Una sola clase de arista, dos primitivas — y sitio para la siguiente.
- **Catálogo de coerción**: qué métodos existen, cuáles siguen vivos tras los parches, y qué cuentas son coaccionables.
- **Constructor de cadenas**: camino `control → capacidad de escritura | cuenta con delegación → coerción → S4U → acceso`, con el **eslabón que falta señalado** cuando la cadena está incompleta.

## La cadena RBCD, paso a paso

El valor del proyecto es precisamente que esta secuencia es larga y cada paso tiene su precondición. Verla completa explica por qué una arista suelta de BloodHound no basta:

```mermaid
sequenceDiagram
  participant A as Atacante<br/>(principal controlado)
  participant DC as Controlador de dominio
  participant V as Objetivo<br/>(servidor/cuenta víctima)
  participant M as Máquina controlada<br/>(o cuenta creada)

  Note over A,M: Precondición 1 — poder crear una cuenta de máquina<br/>(ms-DS-MachineAccountQuota > 0) o controlar una
  A->>DC: crear MAQUINA$ / usar cuenta con SPN
  Note over A,V: Precondición 2 — escritura sobre el atributo RBCD de V
  A->>DC: escribir msDS-AllowedToActOnBehalfOfOtherIdentity de V<br/>= SID de MAQUINA$
  Note over A,V: Precondición 3 — un método de coerción vivo,<br/>o un usuario interesante que ya autentique en V
  A->>V: coerción (PetitPotam / DFSCoerce / …)
  A->>DC: S4U2Self como MAQUINA$<br/>→ ticket a nombre de Administrator para MAQUINA$
  DC-->>A: ticket (reenviable si no hay protección)
  A->>DC: S4U2Proxy con ese ticket<br/>→ ticket de servicio para V
  DC-->>A: ST como Administrator sobre V
  A->>V: acceso privilegiado
  Note over DC: Si Administrator está en Protected Users<br/>o marcado como sensitive, el S4U2Self falla:<br/>la cadena entera muere aquí
```

<mark style="background: #FFB86CA6;">Tres precondiciones independientes, y la cadena se rompe si falla cualquiera.</mark> Esa es la razón de ser del proyecto: BloodHound dibuja la arista de delegación y deja las otras dos a la cabeza del operador. Y es también por qué la salida más útil no es «hay cadena / no hay cadena», sino **qué precondición falta** — porque dos de las tres se pueden conseguir.

Decisión de ingeniería: el grafo comparte formato con el [[23 - Verificador de rutas de Active Directory]] para que la verificación de mitigaciones (Protected Users, `sensitive`) pode cadenas muertas; y cada arista lleva su **comando de referencia y su ruido estimado**, de modo que la salida es un playbook, no una orden automática.

# Stack de implementación (Python)

| Capa | Librería | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Kerberos/RBCD | `impacket` | Implementación de referencia de S4U2Self/S4U2Proxy, escritura RBCD y parseo de tickets fuera de .NET | Reimplementar Kerberos — reescribir Impacket |
| LDAP | `ldap3` | Lectura de UAC, SPNs, atributos de delegación y permisos de escritura con API cómoda | Solo Impacket — más verboso |
| Recolección sigilosa | `Soaphound.py` (ADWS) | El mismo adaptador que `pathcheck`: enumerar delegación por LDAP es recon detectado | Solo LDAP — alerta en Defender for Identity |
| Grafo | `networkx` | Cadenas como caminos tipados; priorización y "eslabón que falta" como operaciones de grafo | Estructuras ad-hoc — la combinación de tipos se lía |
| Coerción | `Coercer` (referencia) | Catálogo de métodos y su aplicabilidad, sin reimplementarlos | Hardcodear un método — cobertura pobre |
| Test | `pytest` + lab de AD (GOAD/`samba`) | Validar enumeración y construcción de cadenas contra un dominio con las tres delegaciones configuradas | Solo teoría — no valida la semántica |

> **Transversal**: `uv`, `ruff`, `mypy --strict`, `rich`/`structlog`, `uv tool`/`pipx` — detalle en [[34 - Estándar de ingeniería del catálogo Python]].

# Plan de implementación por fases

1. **Enumerador de los tres tipos (semana 1)**: leer UAC y atributos de delegación por LDAP y clasificar cada cuenta (unconstrained/constrained/RBCD) con su semántica. La base factual del mapa.
2. **Capacidades de escritura + grafo tipado**: quién puede escribir `AllowedToActOnBehalf` y quién puede crear o modificar dMSA, como una sola clase de arista; volcar todo a un grafo tipado interoperable con el verificador de rutas.
3. **Catálogo de coerción + constructor de cadenas**: unir coerción disponible (con su estado de parcheo) con delegación para construir cadenas completas y señalar **qué precondición falta** en las incompletas.
4. **Priorización + mitigaciones + playbook + OpenGraph**: ordenar por impacto (DA/DC), podar cadenas rotas por Protected Users/`sensitive`, emitir el playbook con comando y ruido por paso, y exportar las aristas al grafo del cliente.

# Cosas a tener en cuenta

> [!warning]+ La coerción es ruidosa y con efectos
> Coaccionar a un DC genera tráfico y eventos, y algunos métodos pueden afectar a la estabilidad del objetivo. El mapa debe distinguir la *viabilidad teórica* de la *ejecución*, y dejar la coerción real como un paso deliberado del operador, no automático. Cruza con la doctrina de detección y evasión en AD.

- **Los tres tipos se confunden fácil.** Unconstrained (captura cualquier TGT que llegue), constrained (limitada a SPNs concretos), RBCD (el recurso decide quién delega en él): mezclarlos produce cadenas falsas. Modelar cada uno con su semántica exacta es el núcleo.
- **`TRUSTED_TO_AUTH_FOR_DELEGATION` es el matiz que más importa.** Con protocol transition, la constrained deja suplantar a *cualquier* usuario (incluido un admin) sin que este autentique. Sin él, necesitas un ticket reenviable. La flag cambia todo el impacto.
- **Las mitigaciones rompen cadenas.** `Protected Users`, `Account is sensitive`, y firmas/hardening recientes invalidan rutas. Verificarlas (como el proyecto vecino de rutas AD) evita reportar cadenas muertas.
- **`ms-DS-MachineAccountQuota` es la precondición silenciosa.** Muchas cadenas RBCD asumen que puedes crear una cuenta de máquina; cada vez más dominios lo tienen a cero. Leerlo y reflejarlo en la cadena es barato y evita el fantasma más común.
- **Requiere credenciales para enumerar.** La lectura de atributos y permisos exige acceso; con credenciales limitadas el mapa es parcial. Reportar cobertura.

# Dónde se tuerce

- **Tratar dMSA como un caso especial de RBCD.** Es tentador porque se parecen, y produce un acoplamiento que habrá que deshacer con la primitiva siguiente. «Capacidad de escritura que fabrica delegación» es la abstracción correcta desde la fase 2.
- **Un catálogo de coerción plano.** Sin estado de parcheo por método, la herramienta reporta cadenas que mueren en el primer intento contra un DC actualizado. El catálogo es datos versionados, con fecha.
- **Montar el lab solo con unconstrained.** Es la delegación más fácil de configurar en un laboratorio y la que menos se encuentra ya en producción. El lab tiene que tener las tres, y RBCD con la escritura plantada.
- **Dejar la ejecución a un flag `--exploit`.** La frontera entre mapear y disparar es lo que hace esta herramienta publicable. Una vez existe el flag, el proyecto es otra cosa y su OPSEC es responsabilidad de quien lo use a las tres de la mañana.
- **Subestimar la semántica.** Tres tipos de delegación, dos primitivas de escritura, un catálogo de coerción con estado, mitigaciones y construcción de cadenas: tres semanas eran optimistas, de ahí la subida a cuatro.

# Fuera de alcance

No ejecuta la coerción ni el abuso end-to-end automáticamente (da el mapa y los comandos; la ejecución es del operador, por OPSEC). No recolecta el grafo base de AD desde cero (se apoya en BloodHound.py/SharpHound/SOAPHound para el contexto). No cubre delegación en Azure/Entra.

# El entregable

**Criterio de terminado.** Sobre un laboratorio de AD con las tres delegaciones configuradas, `delegmap` enumera cada una, identifica dónde tienes escritura sobre el atributo RBCD y quién puede crear dMSA, construye al menos una cadena completa a DA (con coerción incluida) y una incompleta señalando **cuál de las tres precondiciones** falta; marca correctamente una cuenta `Protected Users` como no delegable y un dominio con `MachineAccountQuota = 0` como bloqueante; y exporta las cadenas como aristas OpenGraph.

**La métrica de impacto.** <mark style="background: #FF5582A6;">Cadenas completas que la herramienta encuentra y que BloodHound no muestra sin Cypher experto</mark>, medido sobre el mismo laboratorio y con las consultas de BloodHound documentadas al lado para que la comparación sea auditable. La cifra que se enseña: «sobre el lab, BloodHound muestra N aristas de delegación sueltas; `delegmap` las compone en M cadenas completas y descarta K por precondición ausente». La métrica de honestidad que la acompaña: **cero cadenas reportadas que fallen al ejecutarlas a mano** — porque el valor es la ausencia de fantasmas, igual que en `pathcheck`.

**El laboratorio.** Un dominio con las tres delegaciones plantadas, y específicamente: una constrained **con** protocol transition y otra sin él (la distinción que más impacto cambia), un objetivo con escritura RBCD concedida a un usuario de bajo privilegio, un `MachineAccountQuota` a cero en un segundo escenario, una cuenta admin en `Protected Users`, y —si se tiene un Windows Server 2025— una OU donde un usuario normal puede crear dMSA. Más el estado de parcheo de los métodos de coerción en el DC, documentado.

**La demo.** La cadena de cinco pasos impresa con su precondición por paso. Treinta segundos: la herramienta escribe `MAQUINA$ (creable, quota=10) → escritura RBCD sobre SRV01 (concedida a helpdesk) → coerción DFSCoerce (viva, DC sin parche KBxxxxx) → S4U2Self como Administrator (no protegido) → ST sobre SRV01`, y debajo, una cadena descartada con el motivo: `Administrator está en Protected Users — S4U2Self fallará`. El README abre con la tesis: *la delegación no es solo lo que está configurado, es lo que puedes configurar — y hace falta que tres precondiciones independientes se cumplan a la vez*.

# Conexiones en el vault

Profundiza en [[28 - Kerberoasting]] y en el [[48 - El problema Double Hop de Kerberos]] (la delegación es la otra cara de la moneda), y en las [[49 - Vulnerabilidades bleeding-edge]] y [[50 - Configuraciones erróneas varias]] donde vive RBCD. La suplantación por ticket enlaza con [[16 - Pass the Ticket (PtT)]] y [[07 - Autenticación de Windows - NTLM y Kerberos]]; el destino final, con [[33 - DCSync]] y [[45 - Acceso privilegiado]]. La coerción y su ruido, con [[21 - Envenenamiento LLMNR y NBT-NS]] (familia de coerción/relay) y [[66 - Detección y evasión en AD]]. Comparte recolección por ADWS, formato de grafo y export OpenGraph con el [[23 - Verificador de rutas de Active Directory]], que además poda sus cadenas mitigadas.

> [!info]+ Fuentes
> - The Hacker Recipes, [Kerberos delegations](https://www.thehacker.recipes/ad/movement/kerberos/delegations) — taxonomía de los tres tipos y sus abusos.
> - Elad Shamir, [*Wagging the Dog*](https://shenaniganslabs.io/2019/01/28/Wagging-the-Dog.html) — el paper fundacional de RBCD y S4U abuse.
> - Yuval Gordon (Akamai), [*BadSuccessor: Abusing dMSA to Escalate Privileges in Active Directory*](https://www.akamai.com/blog/security-research/abusing-dmsa-for-privilege-escalation-in-active-directory) (mayo de 2025) — la primitiva dMSA, el 91 % de entornos con permisos suficientes y CVE-2025-53779, parcheado en agosto de 2025 (consultado 2026-12-27).
> - SpecterOps, [*Make Sure to Use SOAP(y)*](https://specterops.io/blog/2025/07/25/make-sure-to-use-soapy-an-operators-guide-to-stealthy-ad-collection-using-adws/) — recolección sigilosa por ADWS, compartida con `pathcheck`.
> - Fortra / Impacket — `findDelegation.py`, `getST.py`, `rbcd.py` como primitivas de referencia.
