---
tags:
  - Proyectos
  - Python
  - Active-Directory
  - Tipo/Proyecto
Descripción: "Reevalúa cada arista de un grafo de BloodHound con el acceso efectivo real (deny ACE en orden canónico, herencia deshabilitada) para podar falsos positivos"
Fecha de actualización: 2026-12-27
Nota previa: "[[23 - Envenenador de caché por confusión de clave]]"
Nota siguiente: "[[25 - Banco de pruebas de inyección indirecta]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 4
Esfuerzo: 4-5 semanas
Lenguaje: Python
---

**Nombre propuesto**: `pathcheck`

BloodHound es la herramienta que define el pentest de AD moderno, pero tiene un fallo de diseño conocido y documentado por SpecterOps: <mark style="background: #FF5582A6;">solo ingiere ACEs de tipo *Allow*</mark>. No calcula el acceso efectivo como lo hace el *security reference monitor* de Windows —que lee las ACEs en orden canónico y una *Deny* gana a una *Allow* posterior—, y trata la herencia de ACLs de forma que un objeto con la herencia deshabilitada genera un falso positivo. Resultado: rutas de ataque que BloodHound pinta como válidas y que en el dominio real **no funcionan**. `pathcheck` toma el grafo de BloodHound y reevalúa cada arista contra las reglas reales de acceso, marcando cuáles son rutas fantasma.

Estándar de ingeniería y stack común: [[34 - Estándar de ingeniería del catálogo Python]].

# El problema que resuelve

Perseguir una ruta de BloodHound que resulta ser un falso positivo cuesta tiempo y, peor, ruido: intentas un abuso de ACL que el sistema deniega, generas eventos, y a veces disparas una detección por un ataque que ni siquiera iba a funcionar. El operador experto lo sabe y verifica a mano las aristas críticas (`GenericAll`, `WriteDacl`, `GenericWrite`) leyendo el descriptor de seguridad real — pero eso no escala en un dominio con miles de objetos. `pathcheck` automatiza esa verificación: <mark style="background: #FFB86CA6;">recalcula el acceso efectivo de cada arista</mark> a partir del descriptor de seguridad crudo, teniendo en cuenta lo que BloodHound ignora.

# Alcance del proyecto

Tres piezas:

1. **Recolector de descriptores crudos.** Lee el `nTSecurityDescriptor` completo de los objetos del grafo — no solo las Allow que BloodHound conserva, sino las Deny, las flags de herencia (`SE_DACL_PROTECTED`), y el `ObjectType`/`InheritedObjectType` de cada ACE (que condiciona si el derecho aplica al objeto o a una clase hija concreta). Por LDAP, o **por ADWS**, que es la vía silenciosa (ver más abajo).
2. **Motor de acceso efectivo.** Reimplementa la evaluación canónica del DACL: ordena las ACEs, aplica precedencia Deny→Allow, resuelve herencia y `ObjectType`, y expande los grupos anidados del *principal* atacante. Para cada arista (origen, derecho, destino) responde: ¿el origen tiene *realmente* ese derecho efectivo sobre el destino?
3. **Reconciliador con el grafo.** Cruza el veredicto contra las aristas de BloodHound: confirma, **poda** (falso positivo por Deny/herencia) o **añade** (aristas que BloodHound se pierde, como ciertos Self ACEs o rutas por OU/GPO que ignora).

# Funcionalidades principales

| **Funcionalidad**                               | **Por qué importa**                                                                                                                            |
| ------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------ |
| Evaluación de Deny ACE en orden canónico    | Es exactamente lo que BloodHound no hace; una Deny bien colocada invalida la ruta, y saberlo evita perseguir fantasmas                     |
| Resolución de herencia deshabilitada        | Un objeto con `SE_DACL_PROTECTED` no hereda: la arista que BloodHound asume por herencia no existe                                         |
| Manejo de `ObjectType` en la ACE            | Un `GenericWrite` acotado a una clase concreta no es el `GenericWrite` total que BloodHound pinta — precisión que cambia la explotabilidad |
| Expansión real de grupos anidados           | El acceso efectivo depende de la membresía transitiva del principal; resolverla bien evita falsos negativos                                |
| Grafo reconciliado (podar/confirmar/añadir) | Devuelve un grafo *fiable*: menos rutas, pero las que quedan funcionan — el valor operativo entero                                         |
| Recolección por ADWS                        | Verificar miles de descriptores por LDAP es ruidoso y detectado; por ADWS la telemetría defensiva es mucho más escasa                      |

# Funcionalidades secundarias

- **Cobertura de OU y GPO**: BloodHound tiene huecos conocidos en ataques por OU (`Manage Group Policy Links`) y GPO; modelar esas rutas es net-new de alto valor.
- **Priorización por explotabilidad real**: entre las aristas confirmadas, ordenar por facilidad y sigilo del abuso concreto.
- **Modo offline**: trabajar sobre un export de descriptores ya recogido, sin volver a tocar el DC — menos ruido, repetible, y lo que hace el proyecto demostrable sin laboratorio vivo.
- **Diff temporal**: comparar dos recogidas y ver qué rutas aparecen o desaparecen tras un cambio de permisos (útil en purple/hardening).

# Qué existe ya y dónde se queda corto

- **BloodHound / BloodHound CE**: la limitación de las Deny ACE y la herencia está reconocida en sus propios issues; no la resuelve por diseño (prioriza cobertura sobre precisión).
- **NoiseHound / GoodHound**: pesan las aristas por ruido o por dificultad, pero **asumen que las aristas de BloodHound son correctas**. `pathcheck` ataca justo esa premisa: primero verifica que la arista existe, luego ya se pondera.
- **Impacket / `dacledit` / `bloodyAD`**: dan las primitivas para leer y editar descriptores, pero no evalúan acceso efectivo sobre un grafo entero.
- **BloodHound Operator** (SpecterOps, 2025) automatiza consultas Cypher sobre el grafo. Opera sobre el grafo tal cual está; no cuestiona sus aristas.

El hueco: **nadie recalcula el acceso efectivo real sobre el grafo completo para podar los falsos positivos de BloodHound**.

# OpenGraph cambia la forma de devolver el resultado

BloodHound **v8.0** (agosto de 2025) introdujo **OpenGraph**: un modelo de grafo extensible con nodos, aristas y propiedades propios, gestionados por API (`/api/v2/custom-nodes` para tipos de nodo, `/api/v2/extensions-edges` para tipos de arista), con carga por JSON y un `source_kind` para etiquetar los datos. MSSQLHound, de los propios SpecterOps, añade así 7 nodos y 37 aristas de ataque sobre MSSQL.

Para `pathcheck` eso convierte la integración de hack en camino soportado, **pero con una asimetría que hay que diseñar bien**:

| Operación | Vía |
| - | - |
| **Añadir** aristas (rutas por OU/GPO que BloodHound omite) | OpenGraph directo: tipo de arista propio + carga JSON con `source_kind` |
| **Confirmar** aristas existentes | Arista propia paralela (`VerifiedAllow`) con el `source_kind` de `pathcheck` |
| **Podar** aristas de BloodHound | <mark style="background: #FFB8EBA6;">OpenGraph **no borra** lo que ya ingirió SharpHound</mark>. Hay dos salidas: reescribir el export antes de ingerirlo, o emitir una arista `VerifiedDeny` y filtrar por Cypher en las consultas |

El matiz adicional, y conviene comprobarlo contra la documentación vigente antes de prometerlo: la documentación de OpenGraph indica que **Search y Pathfinding** funcionan sobre grafos *estructurados*, mientras que para los *genéricos* solo hay Search. Material de SpecterOps de mediados de 2025 afirmaba lo contrario para la 8.0. Es justo el tipo de detalle que decide si la salida es navegable en la UI o solo consultable, así que se verifica antes de construir sobre ello. Y el backend recomendado para soporte completo es **PostgreSQL**.

> [!important]+ La doble salida no es indecisión, es el diseño correcto
> `pathcheck` debe emitir **las dos cosas**: un export reescrito (para quien quiera un grafo limpio donde el pathfinding nativo ya no miente) y un conjunto de aristas OpenGraph (para quien quiera superponer la verificación sobre su instancia viva sin reingerir). Son dos públicos distintos —el operador en medio de un engagement y el consultor que entrega— y cuestan poco una vez el motor funciona.

# Lo que la defensa de 2026 te va a romper

Este proyecto tiene un problema de OPSEC que es intrínseco: **para verificar que una ruta es falsa hay que leer miles de descriptores de seguridad**, y leerlos es, en sí, la actividad que el defensor vigila.

- **Defender for Identity detecta el reconocimiento LDAP.** Las consultas amplias del estilo `(objectClass=*)` disparan detecciones de reconocimiento. Hay observaciones de campo de que filtros como `(objectGuid=*)` pasaban desapercibidos, pero son observaciones puntuales y con fecha de caducidad, no una garantía: tratarlas como tal es el error de confiar en un detalle que Microsoft puede cerrar en una actualización.
- **La vía silenciosa hoy es ADWS.** `SOAPHound` (FalconForce) demostró que se puede recoger todo lo que BloodHound necesita hablando **ADWS en el puerto 9389** en vez de LDAP, y la cobertura defensiva sobre ADWS es notablemente más escasa — en parte porque **todo RSAT usa ADWS**, así que aislar la actividad maliciosa del trabajo legítimo de un administrador es difícil. <mark style="background: #8000E1A6;">Y existe `Soaphound.py`, que es un ingestor en Python sobre ADWS</mark>: encaja en el stack del proyecto sin fricción y es la decisión de recolección por defecto. La guía de operador de SpecterOps sobre recolección sigilosa por ADWS (julio de 2025) es la referencia.
- **El defensor también corre BloodHound.** La recomendación azul actual es hacer barridos periódicos —**ADWS incluido**— y alertar cuando un principal fuera de Tier-0 gana una arista de control hacia un objeto Tier-0. Es decir: el propio grafo es un control defensivo, y las aristas que `pathcheck` confirma son las que el SOC también está mirando.
- **El rastro de la lectura no es gratis en ningún caso.** `Event ID 1644` registra búsquedas LDAP costosas, con la salvedad de que en la recolección por ADWS el host que aparece en los logs es **el propio DC** que ejecuta la consulta, lo que complica la atribución. Para el proyecto eso se traduce en una obligación: el **modo selectivo** —verificar solo las aristas de las rutas que de verdad importan en vez de el grafo entero— no es una optimización, es el modo de uso por defecto en un engagement evasivo.

# Por qué Python

Impacket es Python y es *la* librería que sabe hablar los protocolos de AD y parsear descriptores de seguridad (`impacket.ldap`, las estructuras de ACL/ACE). `ldap3` complementa la lectura, `Soaphound.py` da la recolección por ADWS, y `networkx` maneja el grafo y la expansión transitiva de grupos. Reimplementar el parseo de `nTSecurityDescriptor` fuera de Python sería reescribir medio Impacket; aquí es reutilizarlo.

# Arquitectura

El componente crítico es un **motor de evaluación de acceso efectivo** que reimplementa la lógica canónica de DACL de Windows. Ese motor debe estar **totalmente aislado y exhaustivamente testeado** con vectores conocidos, porque un error ahí produce exactamente los falsos veredictos que el proyecto existe para eliminar. Todo lo demás es I/O alrededor de ese núcleo puro.

```mermaid
flowchart TB
  BH["Export BloodHound<br/>(grafo base)"] --> REC["Reconciliador"]
  COL{"Recolector"} --> SD["Descriptores crudos<br/>(nTSecurityDescriptor)"]
  COL --> LDAP["LDAP<br/>(ruidoso, detectado)"]
  COL --> ADWS["ADWS :9389<br/>(Soaphound.py, silencioso)"]
  COL --> OFF["Export offline<br/>(cero ruido)"]
  SD --> EAM["Motor de acceso efectivo<br/>(orden canónico, Deny, herencia)"]
  GRP["Expansión de grupos<br/>anidados"] --> EAM
  EAM --> REC
  REC --> OUT1["Export reescrito<br/>(grafo limpio)"]
  REC --> OUT2["Aristas OpenGraph<br/>(VerifiedAllow/Deny, OU/GPO)"]
```

- **Motor de acceso efectivo** (`EffectiveAccess`): función pura `(descriptor, principal, derecho) → Veredicto`. Ordena ACEs, aplica Deny→Allow, resuelve herencia (`SE_DACL_PROTECTED`), `ObjectType`/`InheritedObjectType` y grupos anidados. **El corazón, y lo más test-driven del proyecto.**
- **Recolector**: tres adaptadores tras el mismo puerto (LDAP, ADWS, offline). Que el offline exista desde el principio es lo que hace el motor demostrable sin un DC.
- **Reconciliador**: cruza el veredicto con el grafo → confirma / poda / añade, y emite las dos salidas.

## El orden canónico, que es donde está todo el riesgo

Reimplementar la evaluación del DACL es la parte del proyecto que puede fallar en silencio. El algoritmo que hay que reproducir, y que BloodHound no reproduce:

```mermaid
flowchart TB
  START["(descriptor, principal, derecho)"] --> OWNER{"¿El principal es<br/>el propietario?"}
  OWNER -->|sí| IMPLICIT["Tiene WRITE_DAC y READ_CONTROL<br/>implícitos → puede reescribir el DACL"]
  OWNER -->|no| SIDS["Expandir SIDs:<br/>el principal + grupos transitivos<br/>+ SIDs well-known"]
  SIDS --> PROT{"¿SE_DACL_PROTECTED?"}
  PROT -->|sí| NOINH["Descartar las ACE heredadas:<br/>aquí vive el falso positivo<br/>de BloodHound"]
  PROT -->|no| INH["Conservar heredadas"]
  NOINH --> ORDER["Ordenar: Deny explícitas →<br/>Allow explícitas → Deny heredadas →<br/>Allow heredadas"]
  INH --> ORDER
  ORDER --> SCAN["Recorrer en orden; la PRIMERA ACE<br/>que casa SID + máscara decide"]
  SCAN --> OT{"¿La ACE tiene<br/>ObjectType?"}
  OT -->|sí| SCOPED["El derecho aplica solo a esa clase<br/>o atributo, no al objeto entero"]
  OT -->|no| FULL["El derecho aplica al objeto"]
  SCOPED --> V["Veredicto + la ACE responsable"]
  FULL --> V
  IMPLICIT --> V
```

<mark style="background: #FFB86CA6;">El veredicto nunca es un booleano: es `(decisión, ACE responsable)`.</mark> Sin la ACE que la justifica, la poda no es defendible ante un cliente que pregunta por qué su ruta crítica desapareció del informe — y tampoco es depurable cuando el motor se equivoca.

Decisión de ingeniería: el motor se valida con una **suite de vectores canónicos** (objeto con Deny explícita, herencia protegida, ACE con `ObjectType` acotado, propietario sin ACE, grupo anidado a tres niveles) *antes* de confiar en él sobre datos reales. TDD estricto en el núcleo, porque es el único sitio del catálogo donde un bug produce justo el error que el proyecto vende como resuelto.

# Stack de implementación (Python)

| **Capa**                 | **Librería**                      | **Por qué (fundamento senior)**                                                                                                                 | **Alternativa descartada**                                |
| -------------------- | ----------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------- |
| LDAP + descriptores  | `impacket`                    | *La* implementación que parsea `nTSecurityDescriptor` y estructuras de ACE fuera de .NET; reescribir eso sería reimplementar medio Impacket | Parsear el binario a mano — enorme y propenso a error |
| Recolección sigilosa | `Soaphound.py` (ADWS)         | Recoge por el puerto 9389 en vez de LDAP, donde la telemetría defensiva es escasa — y es Python, así que entra sin fricción | Solo LDAP — detectado por Defender for Identity |
| Lectura de atributos | `ldap3`                       | Complementa la lectura de UAC, SPNs y membresías con una API cómoda                                                                         | Solo Impacket — más verboso para consultas simples    |
| Grafo                | `networkx`                    | Reconciliación, expansión transitiva de grupos y diff temporal como operaciones de grafo                                                    | Estructuras ad-hoc — la transitividad se complica     |
| Interop              | JSON de BloodHound CE + OpenGraph API | Dos salidas: export reescrito y aristas propias; se integra con el flujo existente sin acoplarse al motor de BloodHound | Formato propio — aísla la herramienta                 |
| Test                 | `pytest` (vectores canónicos) | El motor de acceso efectivo se construye por TDD contra casos conocidos; es la garantía de corrección                                       | Probar solo en un lab — no cubre las esquinas         |

> **Transversal**: `uv`, `ruff`, `mypy --strict`, `rich`/`structlog`, `uv tool`/`pipx` — detalle en [[34 - Estándar de ingeniería del catálogo Python]].

# Plan de implementación por fases

1. **Motor de acceso efectivo aislado (semanas 1-2)**: `EffectiveAccess` con orden canónico, precedencia Deny→Allow y veredicto con ACE responsable, probado con vectores sintéticos. Sin red — se valida la corrección primero, que es todo el punto. **Es la fase larga, y acortarla es el error.**
2. **Herencia + ObjectType + grupos anidados + propietario**: completar la semántica (`SE_DACL_PROTECTED`, ACE acotadas por clase, expansión transitiva, derechos implícitos del propietario) con más vectores.
3. **Recolección + reconciliación**: adaptador offline primero, luego ADWS, luego LDAP; cruzar con el grafo de BloodHound, podar falsos positivos y confirmar reales. Las dos salidas.
4. **Cobertura OU/GPO + diff temporal + modo selectivo**: aristas que BloodHound omite, comparación entre recogidas, el modo que verifica solo las rutas críticas, y el reporte honesto de qué se pudo verificar según permisos.

# Cosas a tener en cuenta

> [!warning]+ Reimplementar la evaluación canónica de DACL es sutil
> El orden de las ACEs, la precedencia Deny→Allow, las ACEs con `ObjectType`, la herencia, los derechos implícitos del propietario y las flags son un conjunto de reglas con esquinas. Un error aquí produce lo mismo que quieres evitar: falsos veredictos, pero ahora con la autoridad de una herramienta que dice haberlos verificado. Validar contra casos conocidos antes de confiar en él.

- **Leer el `nTSecurityDescriptor` requiere permisos.** No todo principal puede leer todos los descriptores; con credenciales limitadas, parte del grafo queda sin verificar. Reportar la cobertura, no fingir que se verificó todo.
- **La foto envejece.** Los permisos cambian; una ruta verificada hoy puede alterarse. Marcar la fecha de recogida y ofrecer el diff temporal.
- **El acceso efectivo no es solo el DACL.** Privilegios de Windows (`SeBackupPrivilege`, `SeDebugPrivilege`) y la pertenencia a grupos protegidos pueden conceder acceso al margen del descriptor. El motor debe declarar que evalúa el DACL, no «el acceso» en abstracto.
- **No sustituye a BloodHound, lo corrige.** Depende de su recogida como entrada; el valor es la capa de verificación encima.

# Dónde se tuerce

- **Subestimar el motor.** Tres semanas para reimplementar la evaluación canónica de DACL con herencia, `ObjectType`, propietario y grupos anidados es optimista; por eso la estimación de esta nota subió a 4-5. El motor es el proyecto, y hacerlo deprisa lo convierte en lo contrario de lo que promete.
- **Recolectar antes de que el motor funcione.** Es el orden tentador (la recolección da resultados visibles rápido) y el equivocado: sin motor validado, los descriptores recogidos no se pueden interpretar, y encima se ha hecho ruido en el DC para nada. Offline primero, siempre.
- **Prometer poda en la instancia viva.** OpenGraph añade, no borra. Vender «limpia tu BloodHound» y descubrir en la semana 3 que hay que reingerir el export entero es una corrección de arquitectura cara. Las dos salidas, desde el diseño.
- **Verificar el grafo entero por defecto.** Miles de descriptores por LDAP contra un cliente con Defender for Identity es una detección casi garantizada por un trabajo que casi nunca hace falta completo. El modo selectivo es el defecto.

# Fuera de alcance

No recolecta el grafo desde cero (usa la salida de SharpHound/BloodHound.py/SOAPHound). No ejecuta los abusos de ACL — verifica que son posibles, no los realiza. No hace pathfinding nuevo: reconcilia el existente. No evalúa privilegios de Windows ni GPO aplicadas, solo el DACL del objeto. Ampliar a Entra ID es trabajo posterior.

# El entregable

**Criterio de terminado.** Dado un export de BloodHound de un laboratorio de AD con una Deny ACE colocada a propósito y un objeto con herencia protegida, `pathcheck` poda las rutas fantasma correspondientes **citando la ACE responsable de cada poda** y confirma las reales; detecta al menos una ruta por OU/GPO que BloodHound omite; emite las dos salidas (export reescrito y aristas OpenGraph); y reporta la cobertura de verificación según los permisos disponibles.

**La métrica de impacto.** <mark style="background: #FF5582A6;">El porcentaje de aristas de control que BloodHound reporta y que no existen</mark>, medido sobre un dominio de laboratorio deliberadamente realista (varios cientos de objetos, ACLs heredadas, algunas Deny, algún objeto protegido). La cifra que se enseña es de la forma «de las N rutas a Domain Admin que BloodHound pinta, M son fantasmas». Y la métrica que la respalda, que es la que un revisor técnico va a pedir: **cero falsos veredictos sobre la suite de vectores canónicos**, cada uno contrastado a mano contra lo que Windows decide de verdad.

**El laboratorio.** Un dominio con GOAD o `samba` como base, más un script que **planta a propósito los casos difíciles**: una Deny explícita que invalida una ruta a DA, un objeto con `SE_DACL_PROTECTED`, una ACE con `ObjectType` acotado a una clase, un grupo anidado a tres niveles, y un objeto cuyo propietario no tiene ninguna ACE. Esos cinco casos son el ground truth y van versionados con el repo. Añadir un segundo perfil con Defender for Identity si se puede, para medir qué detecta la recolección por LDAP y qué no detecta por ADWS.

**La demo.** La ruta que desaparece, con su razón. Treinta segundos: BloodHound muestra un camino de tres saltos a Domain Admin; `pathcheck` lo marca en rojo y escribe *«arista 2 inválida: ACE Deny explícita para `Domain Users` sobre `GenericWrite`, precede a la Allow heredada en orden canónico»*. El README abre con el dato, no con la herramienta: *BloodHound solo ingiere ACEs Allow, así que una parte de las rutas que te pinta no funcionan — y descubrirlo ejecutándolas hace ruido*.

# Conexiones en el vault

Es la capa de precisión sobre todo el sub-tema de ACLs: [[30 - Primer de abuso de ACLs]], [[31 - Enumeración de ACLs]], [[32 - Tácticas de abuso de ACLs]] y [[33 - DCSync]] (la ruta estrella que más duele verificar mal). Se apoya en la enumeración con credenciales de [[11 - Enumeración con credenciales]] y en el arsenal de [[67 - Arsenal de herramientas AD]]. El ruido de la recolección y la vía ADWS conectan con [[66 - Detección y evasión en AD]]. Complementa —no repite— al [[06 - Cartógrafo de pivoting y alcanzabilidad]] del tramo de Go (aquel mapea red; este, permisos), al [[05 - Detector de señuelos defensivos en Active Directory]] (aquel detecta honeytokens; este, falsos positivos de ruta) y al [[28 - Cartógrafo de abuso de delegación Kerberos]], con el que comparte formato de grafo.

> [!info]+ Fuentes
> - SpecterOps / BloodHound, [issue #392 — BHCE does not honor on-premise AD deny ACLs](https://github.com/SpecterOps/BloodHound/issues/392) — la limitación, reconocida por los propios autores (consultado 2026-12-27).
> - SpecterOps, [documentación de OpenGraph](https://bloodhound.specterops.io/opengraph/overview) y [Adding MSSQL to BloodHound with OpenGraph](https://specterops.io/blog/2025/08/04/adding-mssql-to-bloodhound-with-opengraph/) — nodos y aristas propios por API, `source_kind`, y los límites de Pathfinding sobre grafos genéricos.
> - SpecterOps, [*Make Sure to Use SOAP(y): An Operator's Guide to Stealthy AD Collection Using ADWS*](https://specterops.io/blog/2025/07/25/make-sure-to-use-soapy-an-operators-guide-to-stealthy-ad-collection-using-adws/) (julio 2025) — por qué ADWS es la vía silenciosa y qué ve el defensor.
> - [Soaphound.py](https://github.com/SolomonSklash/Soaphound.py) — ingestor de BloodHound sobre ADWS en Python.
> - simondotsh, [Beware of BloodHound's Contains Edge](https://simondotsh.com/infosec/2022/06/14/bloodhound-contains-edge.html) — falsos positivos por herencia deshabilitada.
> - Fortra / Impacket — parseo de `nTSecurityDescriptor` y estructuras de ACE como base del motor.
