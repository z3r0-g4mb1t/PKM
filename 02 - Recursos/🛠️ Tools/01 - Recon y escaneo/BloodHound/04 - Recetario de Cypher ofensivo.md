---
tags:
  - Active-Directory
  - Pentesting/Enumeracion
  - Tipo/Arsenal
Descripción: "Las consultas Cypher que de verdad se lanzan en un engagement, con qué pregunta responde cada una y por qué la ruta más corta no siempre es la mejor"
Fecha de actualización: 2026-12-26
Nota previa: "[[03 - Cypher en BloodHound CE - el lenguaje y sus límites]]"
Nota siguiente: ""
Area: "[[BloodHound.base|BloodHound]]"
---

Consultas listas para pegar en el panel *Cypher*, escritas para **CE** (etiqueta `Tag_Tier_Zero`, nada de `highvalue`) y usando solo claves de propiedad que aparecen en los ejemplos oficiales. Los límites del lenguaje y el porqué de esas decisiones están en [[03 - Cypher en BloodHound CE - el lenguaje y sus límites]].

# El inventario de partida

```cypher
// Qué hay exactamente en Tier Zero en este dominio
MATCH (n:Tag_Tier_Zero)
RETURN n
```

<mark style="background: #ADCCFFA6;">Es la primera consulta de cualquier análisis</mark>, y no por rutina: BloodHound marca Tier Zero por defecto, pero un dominio real tiene objetos críticos que su heurística no conoce —la cuenta de servicio del backup, el grupo que controla el hipervisor, el `MSOL_` de Entra Connect ([[33 - DCSync|DCSync]])—. <mark style="background: #FFB86CA6;">Lo que no está en Tier Zero no sale en las rutas pre-hechas</mark>: añádelo a mano antes de concluir que el dominio está sano.

# Rutas

```cypher
// La pregunta central: desde lo que controlo, hasta Tier Zero
MATCH p = shortestPath((n)-[*1..]->(m:Tag_Tier_Zero))
WHERE n.owned = true
RETURN p
```

```cypher
// Acotada, para un dominio grande donde la anterior agota el presupuesto
MATCH p = shortestPath((u:User)-[*1..5]->(m:Group))
WHERE u.name = "FOREND@INLANEFREIGHT.LOCAL" AND m.name = "DOMAIN ADMINS@INLANEFREIGHT.LOCAL"
RETURN p
```

Dos cosas que ahorran desconcierto: los nombres van en **mayúsculas** porque así los guarda BloodHound y la comparación distingue la caja; y en un dominio con decenas de miles de objetos, `[*1..]` puede devolver un **error** de presupuesto en vez de resultados parciales — acota a `[*1..5]`.

> [!important]+ La ruta más corta no es la mejor ruta
> Es el sesgo que introduce la herramienta y nadie lo advierte. <mark style="background: #FF5582A6;">`shortestPath` optimiza saltos, no riesgo</mark>. Una ruta de dos saltos que pasa por `HasSession` exige volcar LSASS en un servidor con EDR; una de cinco saltos hecha solo de `GenericWrite`, `AddKeyCredentialLink` y `AddMember` son cinco escrituras en el directorio que no tocan ni un endpoint.
> 
> Pide todas las rutas y elige tú:
> 
> ```cypher
> MATCH p = allShortestPaths((u:User)-[*1..6]->(m:Tag_Tier_Zero))
> WHERE u.owned = true
> RETURN p
> ```
> 
> El criterio: prefiere aristas que se ejecuten **contra el DC por LDAP** antes que las que exigen ejecución en un host. El coste en telemetría de cada familia está en [[66 - Detección y evasión en AD]].

# Objetivos de credenciales

```cypher
// Cuentas de usuario con SPN y habilitadas: los candidatos reales a Kerberoasting
MATCH (u:User)
WHERE u.hasspn = true AND u.enabled = true AND NOT u.lockedout
RETURN u.name, u.serviceprincipalnames, u.pwdlastset
```

```cypher
// Las mismas, pero solo las de contraseña vieja — el criterio que decide qué crackear
MATCH (u:User)
WHERE u.hasspn = true AND u.enabled = true
  AND u.pwdlastset < datetime().epochseconds - (730 * 86400)
RETURN u.name, u.pwdlastset
ORDER BY u.pwdlastset
```

<mark style="background: #8000E1A6;">Esta segunda es la consulta que convierte una lista de 40 cuentas roasteables en las 6 que valen la pena</mark>: dos años sin rotar casi siempre significa que la contraseña es anterior a la política de complejidad actual ([[28 - Kerberoasting]]).

```cypher
// Contraseñas escritas en el campo de descripción
MATCH (u:User)
WHERE u.description =~ "(?i).*(pass|pwd|contrase).*"
RETURN u.name, u.description
```

El `(?i)` es obligatorio: sin él la comparación distingue mayúsculas y se te escapa la mitad.

# Movimiento lateral

```cypher
// Dónde tiene sesión un Domain Admin (RID 512, válido en cualquier dominio)
MATCH (c:Computer)-[:HasSession]->(u:User)-[:MemberOf*1..]->(g:Group)
WHERE g.objectid ENDS WITH "-512"
RETURN c.name, u.name
```

```cypher
// En qué equipos soy admin local, directa o indirectamente
MATCH p = (n)-[:MemberOf*0..]->(:Group)-[:AdminTo]->(c:Computer)
WHERE n.owned = true
RETURN p
```

El `*0..` del segundo es el detalle que lo hace correcto: con `*1..` solo encuentras lo que te llega **por grupo**, y te pierdes los `AdminTo` concedidos directamente a tu usuario.

```cypher
// Equipos donde hay sesión Y soy admin: la intersección es la jugada
MATCH (c:Computer)-[:HasSession]->(u:User)
MATCH (n)-[:AdminTo]->(c)
WHERE n.owned = true AND u.enabled = true
RETURN c.name, u.name
```

<mark style="background: #FFB8EBA6;">Esa intersección es, en la práctica, la lista de "sitios donde puedo robar credenciales ahora mismo"</mark> ([[46 - Movimiento lateral]]).

# Higiene del dominio (y hallazgos para el report)

```cypher
// Cuentas habilitadas que nunca se han usado: candidatas a spraying sin que nadie lo note
MATCH (u:User)
WHERE u.enabled = true AND u.logoncount = 0
RETURN u.name, u.pwdlastset
```

```cypher
// Qué controla un principal concreto (el "outbound object control" a mano)
MATCH p = (n)-[r]->(m)
WHERE n.name = "DAMUNDSEN@INLANEFREIGHT.LOCAL"
RETURN p
```

La segunda es la que más se usa en el día a día y la que menos aparece en los recetarios: cuando comprometes una cuenta nueva, la pregunta no es "¿llego a DA?" sino "¿qué me acaba de caer en las manos?". Ejecutada sobre cada principal que vas obteniendo, encuentra las rutas que `shortestPath` no ve porque no terminan en Tier Zero.

# Cómo se lee un resultado

Un camino devuelto no es un plan de ataque todavía. Antes de ejecutar:

1. **Mira cada arista, no el conjunto.** Pulsa cada relación y abre su pestaña *Abuse*: te da el comando, y de ahí saltas a la nota de la técnica ([[02 - Las aristas de BloodHound y qué técnica es cada una]]).
2. **Comprueba la frescura.** `HasSession` refleja el momento de la colección. Una sesión de hace seis horas puede no existir ya; las aristas de ACL, en cambio, no caducan.
3. **Verifica fuera del grafo.** BloodHound dice lo que *había*; confirma el permiso contra el DC antes de actuar — un `GenericAll` que ya no existe es media hora perdida y un intento fallido registrado.

> [!warning]+ El defensor corre las mismas consultas
> BloodHound Enterprise y herramientas como `PingCastle` o `Purple Knight` evalúan el dominio con esta misma lógica de grafo. <mark style="background: #FFB86CA6;">Asume que las rutas obvias ya están vistas y cerradas, y que algunas están instrumentadas a propósito</mark>: una cuenta con un `GenericAll` demasiado conveniente sobre un objeto Tier Zero puede ser un señuelo. Las rutas que siguen abiertas en un dominio maduro suelen ser las largas y feas, no las de dos saltos. OPSEC en [[69 - Recon y enumeración sigilosa]].

> [!info]+ Fuentes
> Sintaxis y claves de propiedad conforme a [Cypher supported features](https://bloodhound.specterops.io/analyze-data/explore/cypher-supported) y [Search with Cypher](https://bloodhound.specterops.io/analyze-data/explore/cypher-search) (consultado 2026-12-26). Las consultas usan solo propiedades que aparecen en ejemplos oficiales, salvo `owned`, cuya clave de Cypher no está documentada y conviene comprobar en la propia instancia — ver el aviso de [[03 - Cypher en BloodHound CE - el lenguaje y sus límites]]. Selección y criterio operativo propios.
