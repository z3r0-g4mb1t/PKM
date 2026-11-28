---
tags:
  - Active-Directory
  - Pentesting/Enumeracion
  - Tipo/Introduccion
Descripción: "Qué es BloodHound Community Edition, en qué se diferencia del legacy, y la arquitectura colector → grafo que convierte AD en un mapa de rutas de ataque"
Fecha de actualización: 2026-11-23
Nota previa: ""
Nota siguiente: "[[01 - Recolección con SharpHound]]"
Area: "[[BloodHound.base|BloodHound]]"
---
---

<mark style="background: #ADCCFFA6;">BloodHound modela Active Directory (y Entra ID) como un **grafo**: los principales —usuarios, grupos, equipos, GPOs, CAs— son nodos, y los derechos y relaciones entre ellos son aristas</mark>. Su valor es encontrar lo que a mano es invisible: la **ruta más corta** desde el usuario que controlas hasta Domain Admin, encadenando permisos que ningún humano ve de un vistazo. Es el mapa central de casi cualquier operación en AD, y la herramienta sobre la que CRTO apoya la fase de *domain reconnaissance*.

# Community Edition, no el legacy

<mark style="background: #FF5582A6;">Usa **BloodHound Community Edition (CE)**, no el BloodHound "legacy"</mark> (la vieja app de Electron, en fin de vida). CE (SpecterOps, GA 2023) es una aplicación web con API, desplegada en Docker, que usa **PostgreSQL** para los datos de la app y **Neo4j** para el grafo. La versión actual es la **v8.x** (2025-2026): la v8 introdujo **OpenGraph**, que extiende el modelo más allá de AD y Entra a cualquier sistema de identidad.

| | Legacy (hasta 2023) | Community Edition (actual) |
| --- | --- | --- |
| UI | app de escritorio Electron | web + API, Docker |
| BBDD | Neo4j | PostgreSQL (app) + Neo4j (grafo) |
| Estado | EOL | activo (v8.x, 2026) |
| Formato de datos | JSON legacy | JSON CE (incompatibles entre sí) |

> [!warning]+ El formato importa
> Los colectores y los JSON de legacy y CE **no son intercambiables**. Un `SharpHound` viejo no ingiere en CE y al revés; empareja siempre la versión del colector con la de la plataforma.

# Arquitectura: colector → grafo

El flujo tiene dos mitades, y conviene no confundirlas:

1. **Colección** (toca el dominio): un *collector* consulta AD y vuelca todo a un `.zip` de JSON. Es la parte ruidosa y la que deja telemetría ([[01 - Recolección con SharpHound]]).
2. **Análisis** (offline): ingieres el zip en CE y trabajas el grafo —marcar *Owned*, rutas, Cypher— sin volver a tocar el dominio ([[02 - Análisis, aristas y Cypher]]).

Los colectores:

- **`SharpHound`** — el principal, en C# (`.exe` y `.ps1`), para hosts Windows. Desde un Beacon se lanza con `execute-assembly`.
- **`bloodhound-ce-python`** / `nxc ldap --bloodhound` — desde Linux, sin .NET, solo LDAP (no recoge sesiones de host locales igual que SharpHound).
- **`AzureHound`** — recoge Entra ID / Azure para el grafo cloud.

> [!info]+ Fuentes
> [BloodHound CE docs](https://bloodhound.specterops.io/), [SpecterOps — BloodHound CE v8 / OpenGraph (2025)](https://specterops.io/blog/2025/07/29/bloodhound-community-edition-v8-launches-with-opengraph/). El uso de cada arista enlaza a su técnica en el área de [[Active Directory.base|Active Directory]].
