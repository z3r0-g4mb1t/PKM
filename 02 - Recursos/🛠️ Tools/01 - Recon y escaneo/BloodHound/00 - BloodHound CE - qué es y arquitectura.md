---
tags:
  - Active-Directory
  - Pentesting/Enumeracion
  - Tipo/Introduccion
Descripción: "Qué es BloodHound Community Edition, el salto de Neo4j a PostgreSQL que cambió Cypher, y la arquitectura colector → grafo que convierte AD en un mapa de rutas"
Fecha de actualización: 2026-12-26
Nota previa: ""
Nota siguiente: "[[01 - Recolección con SharpHound]]"
Area: "[[BloodHound.base|BloodHound]]"
---

<mark style="background: #ADCCFFA6;">BloodHound modela Active Directory (y Entra ID) como un **grafo**: los principales —usuarios, grupos, equipos, GPO, CA— son nodos, y los derechos y relaciones entre ellos son aristas</mark>. Su valor es encontrar lo que a mano es invisible: la ruta desde el usuario que controlas hasta Domain Admin, encadenando permisos que ningún humano ve de un vistazo. Es el mapa central de casi cualquier operación en AD.

# Por qué el grafo encuentra lo que una consulta no

La diferencia no es de interfaz, es de modelo. Una consulta LDAP responde «¿quién es miembro de Domain Admins?». <mark style="background: #FFB86CA6;">El grafo responde «¿quién **acaba siendo** Domain Admin encadenando permisos?»</mark>, que casi nunca es la misma lista.

El ejemplo canónico: `jsmith` tiene `GenericWrite` sobre `svc_backup`; `svc_backup` es miembro de `Server Operators`; `Server Operators` puede modificar servicios en el DC. Ninguna de las tres cosas es una vulnerabilidad y las tres juntas son el dominio. <mark style="background: #8000E1A6;">Ningún administrador revisa transitivamente permisos a tres saltos; el grafo lo hace en milisegundos</mark>, y por eso un dominio puede estar "bien configurado" objeto a objeto y comprometido en conjunto.

# Community Edition, no el legacy

<mark style="background: #FF5582A6;">Usa **BloodHound Community Edition (CE)**, no el BloodHound "legacy"</mark> (la vieja app de Electron, en fin de vida). CE (SpecterOps, GA 2023) es una aplicación web con API desplegada en contenedores. La versión actual es la **v9.x**; la v8 introdujo **OpenGraph**, que extiende el modelo más allá de AD y Entra a cualquier sistema de identidad.

| | Legacy (hasta 2023) | Community Edition (actual) |
| --- | --- | --- |
| UI | app de escritorio Electron | web + API REST, en contenedores |
| Estado | EOL | activo (v9.x) |
| Formato de datos | JSON legacy | JSON CE (**incompatibles entre sí**) |
| Tier Zero | propiedad `highvalue` | etiqueta `Tag_Tier_Zero` |

> [!danger]+ El cambio que rompe el material antiguo: el motor del grafo
> CE ha migrado el grafo de **Neo4j a PostgreSQL**. La documentación de Cypher lo declara así: «this reference applies to BloodHound v9.10 and later. PostgreSQL uses **CySQL** to translate Cypher into SQL». <mark style="background: #FFB8EBA6;">Eso invalida buena parte de las *custom queries* que circulan</mark>: construcciones de Cypher estándar como `CASE`, `UNION`, `CALL` o las *list comprehensions* no existen, y los procedimientos `apoc.*` tampoco. El detalle completo está en [[03 - Cypher en BloodHound CE - el lenguaje y sus límites]].
> 
> Si tu despliegue es anterior a la v9.10, comprueba qué motor corre: la propia página *Nodes overview* de los docs **sigue diciendo Neo4j**, sin actualizar, así que la documentación se contradice a sí misma.

> [!warning]+ El formato de datos también importa
> Los colectores y los JSON de legacy y CE **no son intercambiables**. Un `SharpHound` viejo no ingiere en CE y al revés. Empareja siempre la versión del colector con la de la plataforma; mezclar es el fallo de arranque más común.

# Arquitectura: colector → grafo

El flujo tiene dos mitades y conviene no confundirlas, porque solo una toca al cliente:

```mermaid
flowchart LR
    AD[Dominio] -->|LDAP + SMB/RPC| C[Colector]
    C -->|.zip de JSON| I[Ingesta en CE]
    I --> G[(Grafo)]
    G --> A[Análisis offline]
```

1. **Colección** — toca el dominio. Es la parte ruidosa y la que deja telemetría ([[01 - Recolección con SharpHound]]).
2. **Análisis** — offline. Marcar *Owned*, pedir rutas, escribir Cypher: nada de esto vuelve a tocar el dominio.

<mark style="background: #FFB8EBA6;">Esa separación es una ventaja de OPSEC que se desaprovecha</mark>: puedes recolectar una vez, con cuidado, y luego trabajar el grafo durante horas sin generar un solo paquete contra el objetivo. El error típico es volver a recolectar cada vez que surge una pregunta, cuando la respuesta ya estaba en los datos.

Los colectores:

- **`SharpHound`** — el principal, en C# (`.exe` y `.ps1`), para hosts Windows. Desde un Beacon, en memoria con `execute-assembly`.
- **`bloodhound-ce-python`** / `nxc ldap --bloodhound` — desde Linux, sin .NET, solo LDAP.
- **`SOAPy`** — recolección vía **ADWS**, de menor atribución ([[20 - Arsenal de enumeración LDAP]]).
- **`AzureHound`** — Entra ID / Azure para el grafo cloud ([[74 - Identidad híbrida - el puente on-prem y la nube]]).

# El recorrido de estas notas

| Nota | Para qué |
| --- | --- |
| [[01 - Recolección con SharpHound]] | Qué método elegir y cómo acotar para no barrer el dominio |
| [[02 - Las aristas de BloodHound y qué técnica es cada una]] | Traducir cada arista a una técnica, y su coste de detección |
| [[03 - Cypher en BloodHound CE - el lenguaje y sus límites]] | Qué soporta CE y qué no, antes de pegar una consulta de internet |
| [[04 - Recetario de Cypher ofensivo]] | Las consultas que se lanzan de verdad en un engagement |

> [!info]+ Fuentes
> Motor y versión citados de [Cypher supported features](https://bloodhound.specterops.io/analyze-data/explore/cypher-supported) y la etiqueta Tier Zero de [Search with Cypher](https://bloodhound.specterops.io/analyze-data/explore/cypher-search), consultado el 2026-12-26. OpenGraph: [SpecterOps — BloodHound CE v8 launches with OpenGraph (2025)](https://specterops.io/blog/2025/07/29/bloodhound-community-edition-v8-launches-with-opengraph/). La contradicción entre las páginas *Cypher supported features* y *Nodes overview* sobre el motor está comprobada a esa fecha.
