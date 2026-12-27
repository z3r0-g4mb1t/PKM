---
tags:
  - Active-Directory
  - Pentesting/Enumeracion
Descripción: "Cypher en CE no es el Cypher de Neo4j: corre sobre PostgreSQL vía CySQL, Tier Zero es una etiqueta y no una propiedad, y media docena de construcciones no existen"
Fecha de actualización: 2026-12-26
Nota previa: "[[02 - Las aristas de BloodHound y qué técnica es cada una]]"
Nota siguiente: "[[04 - Recetario de Cypher ofensivo]]"
Area: "[[BloodHound.base|BloodHound]]"
---

Las *queries* pre-hechas resuelven las preguntas frecuentes; Cypher resuelve la tuya. <mark style="background: #ADCCFFA6;">El problema es que el Cypher de BloodHound CE **no es** el Cypher de Neo4j</mark>, y casi todo lo que circula en blogs y repos de *custom queries* está escrito para el otro. Esta nota es lo que hay que saber antes de pegar una consulta de internet y no entender por qué no devuelve nada.

# El cambio de motor

La documentación de CE lo dice de forma explícita: «this reference applies to BloodHound v9.10 and later. PostgreSQL uses **CySQL** to translate Cypher into SQL». <mark style="background: #FF5582A6;">El grafo ya no vive en Neo4j: vive en PostgreSQL, y Cypher se traduce a SQL</mark>. Eso no es un detalle de infraestructura, es la causa de todos los límites de más abajo.

> [!warning]+ La documentación oficial se contradice a sí misma
> La página *Cypher supported features* describe PostgreSQL + CySQL, mientras que la página *Nodes overview* sigue diciendo que «BloodHound stores certain information about each node on the node itself in the **neo4j** database». Es una página sin actualizar. Si tu despliegue es anterior a la v9.10, comprueba cuál de los dos motores corre antes de dar por hecho el comportamiento.

# Tier Zero es una **etiqueta**, no una propiedad

Este es el error que invalida la mayoría de consultas copiadas, incluidas muchas que siguen circulando como "la query de BloodHound para llegar a DA":

```cypher
// ❌ Legacy. La propiedad `highvalue` no está documentada en CE
MATCH p = shortestPath((u:User)-[*1..]->(g:Group {highvalue:true})) RETURN p

// ✅ CE. Tier Zero se modela con una etiqueta
MATCH (n:Tag_Tier_Zero)
RETURN n
```

«BloodHound represents Tier Zero membership with the `Tag_Tier_Zero` label.» Las etiquetas se combinan con `:` para filtrar por tipo y pertenencia a la vez:

```cypher
MATCH (n:User:Tag_Tier_Zero)
RETURN n
```

> [!danger]+ Y no uses `system_tags`
> Es el "arreglo" que se encuentra buscando el problema anterior, y la documentación lo desaconseja de forma expresa: «do not search for Tier Zero objects by inspecting `system_tags` properties with patterns such as `coalesce(n.system_tags, [])`», añadiendo que el soporte de ese patrón «is temporary and will be deprecated in a future release». <mark style="background: #FFB86CA6;">Escribir hoy una consulta sobre `system_tags` es escribir una consulta con fecha de caducidad</mark>. La forma correcta y única es la etiqueta.

Las etiquetas de *zona* siguen la misma lógica y son **sensibles a mayúsculas**: «BloodHound represents each zone with its own case-sensitive label based on the zone name».

# Lo que CE **no** soporta

Aquí es donde mueren las consultas de internet. Construcciones de Cypher estándar que CE rechaza:

| No soportado | Consecuencia práctica |
| --- | --- |
| `CASE` | No hay lógica condicional en el `RETURN` |
| *List comprehensions* y *pattern comprehensions* | Nada de `[x IN ... \| ...]` |
| `MERGE`, `UNION`, `CALL` | No se combinan resultados de dos consultas |
| Subconsultas `COLLECT { ... }` / `COUNT { ... }` | No se cuentan relaciones en línea |
| *Slicing* de listas, `FOREACH`, `REDUCE` | Sin manipulación de listas |
| Procedimientos y parámetros de usuario | Los `apoc.*` de los repos antiguos no existen |

Y dos límites que vienen de PostgreSQL:

- **Los `shortestPath` genéricos sin dirección** no están soportados, ni los mínimos de longitud mayores que 1.
- <mark style="background: #8000E1A6;">Una búsqueda `*` sin cota puede agotar el presupuesto de ejecución y **devolver un error en vez de resultados parciales**</mark>. Acota siempre: `[*1..5]` antes que `[*1..]` en un dominio grande.

# Reglas de sintaxis que muerden

**`shortestPath` tiene que estar ligado en el `MATCH`.** Esta forma funciona:

```cypher
MATCH p = shortestPath((n:User)-[*1..]->(m:Group))
WHERE m.name = "DOMAIN ADMINS@INTERNAL.LOCAL"
RETURN p
```

Y esta no: `RETURN length(shortestPath(...))`. `length(p)` sobre un camino ya ligado sí vale.

**Todo el texto distingue mayúsculas.** `STARTS WITH`, `CONTAINS` y `ENDS WITH` son comparaciones literales y sensibles a mayúsculas — por eso `m.name` se escribe en mayúsculas en el ejemplo: así es como BloodHound guarda los nombres. Para buscar sin importar la caja, el operador `=~` usa **regex de PostgreSQL**, que es de subcadena por defecto:

```cypher
MATCH (n)
WHERE n.name =~ "(?i).*searchterm.*"
RETURN n
LIMIT 10
```

<mark style="background: #FFB8EBA6;">Si quieres una coincidencia exacta con `=~`, tienes que anclarla con `^` y `$`</mark>; sin anclas es un `CONTAINS` insensible a mayúsculas.

**Una etiqueta o relación que no existe no da error: no devuelve nada.** Escribir `:Users` en vez de `:User` produce cero resultados en silencio, y es el motivo más común de "la consulta no funciona".

# Propiedades: cuáles están confirmadas

La documentación de CE tabula los **nombres que muestra el panel de entidad**, no las claves de Cypher, y la mayoría no las declara. Verificadas porque aparecen en ejemplos oficiales:

`objectid` · `name` · `enabled` · `hasspn` · `lockedout` · `pwdlastset` · `serviceprincipalnames` · `description` · `logoncount` · `badpwdcount`

> [!important]+ El resto, compruébalo en tu instancia antes de fiarte
> Claves que se usan en todas partes —`admincount`, `unconstraineddelegation`, `dontreqpreauth`, `pwdneverexpires`, `owned`, `samaccountname`, `operatingsystem`— **no están documentadas** como claves de Cypher en los docs de CE a fecha de hoy. Probablemente funcionen, pero <mark style="background: #FF5582A6;">una propiedad mal escrita no da error: da cero resultados</mark>, que en una auditoría se lee como "no hay nada vulnerable". Compruébalas pidiendo un nodo y mirando sus propiedades antes de construir sobre ellas:
> 
> ```cypher
> MATCH (n:User) RETURN n LIMIT 1
> ```

Las fechas se guardan como **epoch en segundos**, de ahí el patrón oficial para antigüedad de contraseña:

```cypher
MATCH (u:User)
WHERE u.pwdlastset < datetime().epochseconds - (180 * 86400)
RETURN u
```

# Etiquetas de nodo

Las de Active Directory: `User`, `Computer`, `Group`, `Domain`, `GPO`, `OU`, `Container`, `ADLocalGroup`, `Site`, `SiteServer`, `SiteSubnet`, y las de ADCS `CertTemplate`, `EnterpriseCA`, `RootCA`, `AIACA`, `NTAuthStore`, `IssuancePolicy`. Más `Base` (cualquier nodo) y `Meta`. Entra ID usa el prefijo `AZ`.

> [!info]+ Fuentes
> Motor, construcciones no soportadas, reglas de `shortestPath` y de comparación de cadenas citadas de [Cypher supported features](https://bloodhound.specterops.io/analyze-data/explore/cypher-supported); `Tag_Tier_Zero` y el aviso sobre `system_tags`, de [Search with Cypher](https://bloodhound.specterops.io/analyze-data/explore/cypher-search); etiquetas de nodo y propiedades, de [Nodes](https://bloodhound.specterops.io/resources/nodes/overview) y las páginas de `User` y `Computer`. Consultado el 2026-12-26.
