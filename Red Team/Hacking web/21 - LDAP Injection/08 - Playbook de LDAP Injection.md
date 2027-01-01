---
tags:
  - Web/Red-Team
  - LDAP
  - Pentesting/Explotacion
  - Tipo/Playbook
Descripción: "El procedimiento de principio a fin ante un login corporativo: qué probar siempre, qué rama tomar según la respuesta y cuándo abandonar"
Fecha de actualización: 2026-12-27
Nota previa: "[[07 - Detección y telemetría de LDAP Injection]]"
Nota siguiente: ""
Area: "[[LDAP Injection.base|LDAP Injection]]"
---

Las notas anteriores explican cada técnica. Esta es la capa que falta: <mark style="background: #ADCCFFA6;">qué hacer, en qué orden, y qué rama tomar según lo que responde el objetivo</mark>. Para tenerla abierta durante un engagement, no para estudiar.

La regla que la gobierna: en LDAP, **el diagnóstico vale más que el payload**. Cuatro peticiones bien elegidas te dicen qué arquitectura tienes delante; sin ellas, cien payloads del catálogo son tiro al aire.

# El flujo

```mermaid
flowchart TD
    A["Login o buscador<br>con pinta de directorio"] --> B["1 · Sondeo de metacarácter<br>admin) · admin( · admin*"]
    B --> C{"¿Cambia algo<br>respecto a 'admin'?"}
    C -->|"No cambia nada"| Z1["Probablemente no hay<br>inyección por este campo"]
    C -->|"Error 34 invalidDNSyntax"| D["Rama DN<br>RFC 4514, no 4515"]
    C -->|"filterError / 87"| E["Confirmado: controlas<br>la cadena del filtro"]
    C -->|"admin* amplía resultados"| E
    E --> F["2 · Identificar arquitectura<br>probar '*' en la contraseña"]
    F --> G{"¿Autentica?"}
    G -->|"Sí"| H["Arquitectura A<br>filter-based → bypass total"]
    G -->|"No, pero '*' en usuario<br>sí amplía"| I["Arquitectura B o D<br>o ACL sobre userPassword"]
    G -->|"Entra sin validar clave"| J["Arquitectura D<br>solo comprueba existencia"]
    H --> K["3 · Fijar identidad<br>¿con quién entraste?"]
    J --> K
    I --> L["4 · Montar el oráculo<br>control positivo + negativo"]
    L --> M{"¿Oráculo válido?"}
    M -->|"No"| N["Cambiar de canal:<br>contador, 302, longitud"]
    M -->|"Sí"| O["5 · Enumerar atributos<br>(attr=*) por candidato"]
    O --> P["6 · Extraer<br>binaria con >= si hay ORDERING"]
    N --> Z2["Sin oráculo no hay<br>extracción ciega: reportar<br>lo confirmado y parar"]
    D --> Q["Probar contraseña vacía<br>+ inyección de RDN / comas"]
    K --> R["7 · Impacto y reporte"]
    P --> R
    Q --> R
```

# 1 · Sondeo: un metacarácter, no un payload

Nunca empieces con `*)(uid=*`. Empieza con **un carácter**, porque la respuesta te clasifica el objetivo:

```text
admin      ← línea base. Guarda código, longitud y tiempo.
admin)     ← desbalancea
admin(     ← desbalancea al otro lado
admin*     ← comodín
admin\     ← escape
```

| Lo que observas | Lo que significa | A dónde vas |
| - | - | - |
| Nada cambia con ninguno | La entrada no participa en la estructura, o hay allowlist | Otro parámetro / otra cabecera |
| `admin)` cambia la respuesta | <mark style="background: #FF5582A6;">Controlas la cadena del filtro</mark> | Paso 2 |
| `admin*` devuelve **más** resultados | El comodín llega sin filtrar | Paso 2, directo |
| Error con **34** `invalidDNSyntax` | Estás en un **DN** | Rama DN (§5) |
| Error con **87** `filterError` | La librería no parseó tu filtro: **la petición no salió** | Paso 2 (hallazgo confirmado) |
| **4** / **11** `sizeLimitExceeded` | Ampliaste el conjunto de resultados | Paso 2, ya tienes impacto |
| Error genérico `403` en página distinta | WAF, no filtro de app | [[04 - Evasión de filtros en LDAP Injection\|Evasión]] |

> [!important]+ La superficie no son solo los `<input>`
> Antes de abandonar un objetivo, prueba el mismo sondeo en: la cabecera `Authorization` de HTTP Basic (**el caso LibreNMS**), `X-Remote-User` / `REMOTE_USER`, el `NameID` de SAML, y los endpoints de API de administración. [[01 - Detección de LDAP Injection|Detección]] tiene el mapa completo.

# 2 · Identificar la arquitectura — el paso que ahorra horas

Una sola prueba discrimina: **comodín en el campo de contraseña**.

## Señales

| Resultado | Arquitectura | Qué hacer |
| - | - | - |
| Autentica | **A** · filter-based | Bypass directo: ya está |
| No autentica, pero `*` en el usuario amplía resultados | **B** · search-then-bind, **o** ACL que protege `userPassword` | Oráculo y extracción; el impacto es enumeración, no ATO |
| Entra sin validar contraseña alguna | **D** · solo existencia | <mark style="background: #FF5582A6;">Crítico</mark>: comodín → admin |
| Error 34, nada funciona | **C** · direct bind | Rama DN |

El detalle de cada una, con sus `payloads`, en [[02 - Bypass de autenticación con LDAP]].

# 3 · Si entraste: fijar identidad e impacto

<mark style="background: #FFB86CA6;">No reportes "bypass de autenticación" sin decir **con qué cuenta**</mark>. El `payload` `*`/`*` entra como la primera entrada del directorio, que suele ser una cuenta de servicio o de prueba sin privilegios — un impacto muy distinto al de entrar como `admin`.

```text
1. Mira el perfil / el token / el "conectado como" de la app.
2. Repite con admin*, administrator*, svc*, root* para alcanzar la cuenta que importa.
3. Documenta: payload exacto + identidad obtenida + qué se puede hacer con ella.
```

# 4 · Si no entraste: montar el oráculo

Antes de un solo bucle, **valida el canal** (es el fallo número uno del sub-tema):

```text
Control positivo:  inyecta una condición que sabes CIERTA  → debe dar positivo
Control negativo:  inyecta una condición que sabes FALSA   → debe dar negativo
```

Si el positivo no da positivo, no hay oráculo: por la [[03 - Exfiltración de datos y explotación ciega|lógica de tres valores de RFC 4511]] un `Undefined` y un `FALSE` son indistinguibles y el servidor tiene **prohibido** avisarte. Canales candidatos, por orden: texto de la respuesta → código HTTP / redirección → longitud → contador de resultados → un efecto lateral (email enviado, entrada en un listado).

<mark style="background: #FF5582A6;">No existe oráculo temporal: LDAP no tiene `sleep`</mark>. Si ningún canal discrimina, la inyección es real pero no explotable por este camino: repórtala como tal y pasa a otra superficie.

# 5 · Ramas especiales

## Rama DN (arquitectura C)

```text
1. Contraseña vacía con un usuario válido  ← una petición, impacto potencialmente total
2. Inyección de RDN:  admin,ou=admins,dc=x  /  admin+uid=otro
3. Si nada: el DN se construye por plantilla y está saneado. Abandona esta rama.
```

## Rama "WAF delante"

```text
1. wafw00f para identificar el producto
2. Mover el parámetro de sitio (query ↔ body ↔ cabecera ↔ JSON)
3. Bajar la puntuación de anomalía: payload más corto, menos metacaracteres
4. Sustituir construcciones:  ~= por =  ·  rangos por comodín  ·  extensible match
```

## Rama "el comodín está filtrado"

```text
1. Tautología portable:  admin)(|(objectClass=*     ← funciona también contra AD
2. (&) solo si el rootDSE publica 1.3.6.1.4.1.4203.1.5.3
3. ~= como sustituto de =   (RFC 4511: degrada a igualdad)
4. Extensible match sin 'type':  (:caseIgnoreMatch:=admin)
5. Rangos >= / <= para extraer sin subcadena
```

# 6 · Extracción, con presupuesto

| Decisión | Criterio |
| - | - |
| ¿Carácter a carácter o binaria? | Binaria (`>=`) siempre que el atributo tenga regla `ORDERING`. 70 peticiones → 7 |
| ¿Qué atributo primero? | <mark style="background: #FFB86CA6;">`description`, `info`, `comment`</mark> — no `userPassword`, que casi nunca es la contraseña |
| ¿Cuántas peticiones me puedo gastar? | Cuéntalo **antes**. 20 caracteres × 70 = 1.400 por atributo |
| ¿Cuándo parar? | Cuando tengas una PoC reproducible. El volcado completo rara vez añade impacto y sí riesgo |

> [!danger]+ Los dos límites que no se negocian
> - <mark style="background: #FF5582A6;">**No fuerza-brutees cuentas reales**</mark>. Contra AD, la política de bloqueo convierte tu prueba en una denegación de servicio sobre personas. Un usuario de prueba, o la cuenta que el cliente te haya dado.
> - **En bug bounty, extraer datos del directorio suele estar fuera de alcance.** Demostrar el bypass con una cuenta y parar es lo que pide la mayoría de programas; volcar el directorio es lo que cierra el programa.

# 7 · Reporte

| Pieza | Por qué el triaje la pide |
| - | - |
| Petición HTTP completa (cruda) | Reproducibilidad; incluye la cabecera si la inyección va por ahí |
| Línea base vs payload, lado a lado | Demuestra la diferencia de comportamiento |
| La identidad obtenida | Fija la severidad real |
| La arquitectura identificada | Dirige la corrección: escape, `bind`, o `Compare` para autorizar |
| Ventana temporal de la actividad | <mark style="background: #8000E1A6;">Ahorra al SOC del cliente investigar tu propio ruido</mark> ([[07 - Detección y telemetría de LDAP Injection\|telemetría]]) |
| Corrección concreta, no "sanitizar" | `ldap_escape($v,'',LDAP_ESCAPE_FILTER)` + exigir `count === 1` + rechazar contraseña vacía |

> [!important]+ Severidad: sé honesto con la arquitectura
> Los avisos de 2026 lo hacen bien y conviene copiarles el tono. Zitadel dice explícitamente *"does not allow for a full authentication bypass"* y lo reporta como inyección ciega con enumeración; CloudBeaver aclara que saltarse la restricción *"does not necessarily bypass password verification"*. <mark style="background: #FFB8EBA6;">Un hallazgo bien acotado se acepta; uno inflado se cierra como *informative* y quema tu reputación en el programa</mark>.

# Criterio de abandono

Para cuando se cumpla cualquiera de estas:

- Ningún metacarácter produce diferencia **en ningún** parámetro ni cabecera → allowlist o entrada parametrizada.
- Hay inyección pero **ningún canal discrimina** → sin oráculo no hay extracción; reporta lo confirmado.
- El filtro escapa `(` **y** `)` correctamente → la inyección estructural está muerta; solo queda el valor, y ahí no hay nada que hacer.
- El coste en peticiones supera el *rate limit* o la ventana del engagement → documenta el vector como demostrado y la extracción como "viable pero no ejecutada".

> [!info]+ Notas que sostienen cada paso
> [[00 - Introducción a LDAP Injection|00 · gramática y modelo]] · [[01 - Detección de LDAP Injection|01 · detección y códigos]] · [[02 - Bypass de autenticación con LDAP|02 · las cuatro arquitecturas]] · [[03 - Exfiltración de datos y explotación ciega|03 · oráculo y extracción]] · [[04 - Evasión de filtros en LDAP Injection|04 · evasión]] · [[05 - Arsenal de herramientas LDAP|05 · arsenal y scripts]] · [[06 - Prevención de LDAP Injection|06 · corrección]] · [[07 - Detección y telemetría de LDAP Injection|07 · telemetría]].
