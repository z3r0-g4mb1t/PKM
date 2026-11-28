---
tags:
  - Active-Directory
  - Pentesting/Enumeracion
Descripción: "Explotar el grafo: marcar Owned/High Value, las aristas que importan (ACL, ADCS, delegación, coerción, trusts) y Cypher — con el puente a la técnica de cada arista"
Fecha de actualización: 2026-11-23
Nota previa: "[[01 - Recolección con SharpHound]]"
Nota siguiente: ""
Area: "[[BloodHound.base|BloodHound]]"
---
---

Con el `.zip` ingerido, el análisis es rápido: <mark style="background: #ADCCFFA6;">marca como *Owned* el principal que controlas y como *High Value* los objetivos, y pide la ruta</mark>. Las *queries* pre-hechas **"Shortest Path from Owned Principals"** y **"...to Domain Admins"** suelen dar la cadena entera. Lo que BloodHound no sabe hacer, lo cubres con Cypher.

# Las aristas que importan (y dónde se explotan)

Cada arista del grafo es una técnica de este vault. BloodHound te dice *qué* y *dónde*; la nota enlazada, *cómo*:

| Familia de arista | Ejemplos | Técnica |
| --- | --- | --- |
| ACL | `GenericAll`, `GenericWrite`, `WriteDacl`, `WriteOwner`, `ForceChangePassword`, `AddMember`, `AllExtendedRights` | [[30 - Tácticas de abuso de ACLs]] |
| Shadow credentials | `AddKeyCredentialLink` | [[30 - Tácticas de abuso de ACLs]] |
| Replicación | `DCSync`, `GetChanges`/`GetChangesAll` | [[31 - DCSync]] |
| Delegación | `AllowedToDelegate`, `AllowedToAct`, `AddAllowedToAct` | [[32 - Primer de delegación de Kerberos]] |
| ADCS | `ADCSESC1`…`ADCSESC10`, `GoldenCert`, `Enroll` | [[39 - Escalada por plantillas (ESC1-ESC4)]] / [[40 - Escalada por la CA y sus endpoints (ESC6, ESC7, ESC8, ESC11)]] |
| Coerción + relay | `CoerceAndRelayNTLMtoSMB` / `toLDAP` / `toADCS` | [[20 - Coerción de autenticación]] + [[21 - NTLM Relay]] |
| Credenciales en AD | `ReadLAPSPassword`, `SyncLAPSPassword`, `ReadGMSAPassword` | [[45 - LAPS y DPAPI de dominio]] |
| Ejecución | `CanRDP`, `CanPSRemote`, `SQLAdmin`, `ExecuteDCOM`, `AdminTo` | [[43 - Acceso privilegiado]] / [[44 - Movimiento lateral]] |
| Trusts | `SameForestTrust`, `CrossForestTrust`, `SpoofSIDHistory`, `AbuseTGTDelegation` | [[54 - Primer de trusts de dominio]] / [[55 - Ataque a trust hijo a padre]] |

<mark style="background: #FFB8EBA6;">Las aristas de trust cambiaron en la v7.4</mark>: la vieja `TrustedBy` se sustituyó por esas cuatro, que modelan el abuso concreto (SID history, delegación de TGT) en vez de "existe un trust". Y las plantillas de abuso de ADCS referencian ya **Certify 2.0** desde la v8.1.

# Cypher: cuando la query pre-hecha no llega

El panel *Cypher* permite consultas a medida sobre el grafo. Ejemplos útiles:

```cypher
// Usuarios kerberoasteables que llevan a DA
MATCH (u:User {hasspn:true}) MATCH p=shortestPath((u)-[*1..]->(g:Group {highvalue:true})) RETURN p

// Equipos donde un Domain Admin tiene sesión (objetivo de lateral)
MATCH (c:Computer)-[:HasSession]->(u:User)-[:MemberOf*1..]->(g:Group) WHERE g.objectid ENDS WITH '-512' RETURN c,u
```

> [!tip]+ El grafo marca el camino; el vault lo explota
> Cada arista tiene su pestaña *Help → Abuse* con el comando concreto. Úsala como índice: BloodHound encuentra `GenericWrite → shadow cred → DA`, y tú ejecutas con la nota de la técnica. También corre en modo defensivo (`Purple Knight`, BloodHound Enterprise), así que asume que el defensor ve las mismas rutas — razón para la colección sigilosa de [[01 - Recolección con SharpHound]] y la OPSEC de [[67 - Recon y enumeración sigilosa]].

> [!info]+ Fuentes
> [BloodHound CE — edges](https://bloodhound.specterops.io/resources/edges/overview), [SpecterOps — New AD trust attack paths (2025)](https://specterops.io/blog/2025/06/25/good-fences-make-good-neighbors-new-ad-trusts-attack-paths-in-bloodhound/), [SpecterOps — ADCS attack paths in BloodHound](https://specterops.io/blog/2024/01/24/adcs-attack-paths-in-bloodhound-part-1/).
