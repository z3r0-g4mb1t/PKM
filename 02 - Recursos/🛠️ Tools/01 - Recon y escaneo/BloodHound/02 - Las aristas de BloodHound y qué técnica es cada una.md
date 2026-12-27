---
tags:
  - Active-Directory
  - Pentesting/Enumeracion
Descripción: "El catálogo de aristas del grafo traducido a técnicas del vault, qué coste de detección tiene cada familia y las que cambiaron de nombre en las últimas versiones"
Fecha de actualización: 2026-12-26
Nota previa: "[[01 - Recolección con SharpHound]]"
Nota siguiente: "[[03 - Cypher en BloodHound CE - el lenguaje y sus límites]]"
Area: "[[BloodHound.base|BloodHound]]"
---

Con el `.zip` ingerido, el análisis es rápido: <mark style="background: #ADCCFFA6;">marca como *Owned* el principal que controlas, comprueba qué hay en Tier Zero, y pide la ruta</mark>. Las *queries* pre-hechas suelen dar la cadena entera. Lo que no te da ninguna herramienta es el criterio para elegir **qué arista de esa cadena ejecutar**, y de eso va esta nota.

# Cada arista es una técnica de este vault

BloodHound te dice *qué* y *dónde*; la nota enlazada, *cómo*:

| Familia de arista | Ejemplos | Técnica |
| --- | --- | --- |
| ACL | `GenericAll`, `GenericWrite`, `WriteDacl`, `WriteOwner`, `ForceChangePassword`, `AddMember`, `AllExtendedRights` | [[32 - Tácticas de abuso de ACLs]] |
| Shadow credentials | `AddKeyCredentialLink` | [[32 - Tácticas de abuso de ACLs]] |
| Replicación | `DCSync`, `GetChanges`/`GetChangesAll` | [[33 - DCSync]] |
| Delegación | `AllowedToDelegate`, `AllowedToAct`, `AddAllowedToAct` | [[34 - Primer de delegación de Kerberos]] |
| ADCS | `ADCSESC1`…`ADCSESC10`, `GoldenCert`, `Enroll` | [[41 - Escalada por plantillas (ESC1-ESC4)]] / [[42 - Escalada por la CA y sus endpoints (ESC6, ESC7, ESC8, ESC11)]] |
| Coerción + relay | `CoerceAndRelayNTLMtoSMB` / `toLDAP` / `toADCS` | [[22 - Coerción de autenticación]] + [[23 - NTLM Relay]] |
| Credenciales en AD | `ReadLAPSPassword`, `SyncLAPSPassword`, `ReadGMSAPassword` | [[47 - LAPS y DPAPI de dominio]] |
| Ejecución | `CanRDP`, `CanPSRemote`, `SQLAdmin`, `ExecuteDCOM`, `AdminTo` | [[45 - Acceso privilegiado]] / [[46 - Movimiento lateral]] |
| Sesiones | `HasSession` | [[46 - Movimiento lateral]] |
| Trusts | `SameForestTrust`, `CrossForestTrust`, `SpoofSIDHistory`, `AbuseTGTDelegation` | [[56 - Primer de trusts de dominio]] / [[57 - Ataque a trust hijo a padre]] |

# El coste de detección no es igual en todas

Esta tabla no está en la documentación de nadie y es la que decide qué ruta tomar cuando hay varias ([[04 - Recetario de Cypher ofensivo]]):

| Familia | Dónde se ejecuta | Qué deja |
| --- | --- | --- |
| **ACL** (escritura en el directorio) | Contra el DC, por LDAP | `5136` sobre el objeto modificado. <mark style="background: #8000E1A6;">No toca ningún endpoint</mark> |
| **Shadow credentials** | Contra el DC, por LDAP | `5136` sobre `msDS-KeyCredentialLink` |
| **Delegación / RBCD** | Contra el DC, por LDAP | `5136` + tickets S4U anómalos |
| **ADCS** | Contra la CA | Emisión de certificado — queda en el log de la CA |
| **Replicación** (`DCSync`) | Contra el DC, por RPC | <mark style="background: #FFB86CA6;">Detección de red de alta fiabilidad</mark> ([[33 - DCSync]]) |
| **Ejecución / sesiones** | **En un host** | Creación de proceso, acceso a LSASS, todo lo que el EDR instrumenta |

<mark style="background: #FF5582A6;">La regla: una cadena larga hecha de aristas de ACL suele ser más segura que una corta que pase por `HasSession`</mark>. Las primeras son escrituras en el directorio que se mezclan con la administración legítima; la segunda exige tocar memoria en una máquina con EDR encima.

# Aristas que cambiaron, y por qué importa

> [!warning]+ Material de hace dos años ya no describe el grafo actual
> - **Los trusts se remodelaron en la v7.4**: la vieja `TrustedBy` —que solo decía "existe una relación"— se sustituyó por `SameForestTrust`, `CrossForestTrust`, `SpoofSIDHistory` y `AbuseTGTDelegation`, que modelan el **abuso concreto**. <mark style="background: #FFB8EBA6;">Una *custom query* que busque `TrustedBy` hoy no devuelve nada</mark>, y el silencio se interpreta como "no hay trusts".
> - **Las plantillas de abuso de ADCS** referencian **Certify 2.0** desde la v8.1; los comandos de la pestaña *Abuse* de versiones anteriores usan la sintaxis vieja.
> - **`SPNTargets`** como método de colección es **ignorado por BloodHound v9.11.0 y posteriores** para las aristas `SQLAdmin`, según la propia documentación. Si esperas esa arista y no aparece, no es un fallo de colección.

# Cómo se usa de verdad la pestaña *Abuse*

Cada arista trae su pestaña *Help → Abuse* con el comando concreto. Dos advertencias sobre fiarse de ella:

1. **Da el comando, no el contexto.** Te dice cómo escribir un `msDS-KeyCredentialLink`; no te dice que ese atributo lo rellena legítimamente Windows Hello for Business y que el defensor puede estar vigilando precisamente ese cambio.
2. **Asume que la arista sigue ahí.** El grafo es una foto del momento de la colección ([[01 - Recolección con SharpHound]]). Verifica el permiso contra el DC antes de ejecutar.

> [!tip]+ El defensor ve el mismo grafo
> BloodHound corre también en modo defensivo (BloodHound Enterprise), y `PingCastle` o `Purple Knight` evalúan con la misma lógica. <mark style="background: #FFB86CA6;">Asume que las rutas evidentes de un dominio maduro ya están vistas</mark> — razón para la colección sigilosa de [[01 - Recolección con SharpHound]] y la OPSEC de [[69 - Recon y enumeración sigilosa]].

> [!info]+ Fuentes
> [BloodHound CE — edges](https://bloodhound.specterops.io/resources/edges/overview) y [SharpHound flags](https://bloodhound.specterops.io/collect-data/ce-collection/sharphound-flags) (nota sobre `SPNTargets` y v9.11.0), consultado el 2026-12-26. Remodelado de trusts: [SpecterOps — New AD trust attack paths (2025)](https://specterops.io/blog/2025/06/25/good-fences-make-good-neighbors-new-ad-trusts-attack-paths-in-bloodhound/). ADCS: [SpecterOps — ADCS attack paths in BloodHound](https://specterops.io/blog/2024/01/24/adcs-attack-paths-in-bloodhound-part-1/). La tabla de coste de detección es elaboración propia a partir de la telemetría de [[66 - Detección y evasión en AD]].
