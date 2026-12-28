---
tags:
  - Web/Red-Team
  - LDAP
  - Pentesting/Enumeracion
Descripción: "Reconocer un backend de directorio y confirmar la inyección sin falsos positivos: señales, códigos de resultado y el oráculo diferencial"
Fecha de actualización: 2026-12-27
Nota previa: "[[00 - Introducción a LDAP Injection]]"
Nota siguiente: "[[02 - Bypass de autenticación con LDAP]]"
Area: "[[LDAP Injection.base|LDAP Injection]]"
---

El material de referencia salta directo a explotar. En un test real el trabajo es doble: <mark style="background: #ADCCFFA6;">reconocer que detrás hay un directorio</mark> —algo que ningún banner anuncia— y confirmar la inyección sin falsos positivos. Esta fase se sistematiza igual que la [[01 - Detección de XPath Injection|detección de XPath]], pero con un obstáculo propio: **LDAP casi nunca devuelve un error legible**, así que el oráculo hay que construirlo.

# Paso 1: reconocer un backend de directorio

LDAP aparece donde hay integración con identidad corporativa. Señales, de más a menos fiable:

- **Contexto funcional**: login que menciona *"domain account"*, *"corporate credentials"* o *"network login"*; SSO; buscadores de empleados; libretas de direcciones; selectores de "asignar a un usuario"; paneles de administración que listan usuarios y grupos pero no tienen tabla de usuarios propia.
- **Pista tecnológica**: la aplicación es Java (`javax.naming.directory`, Spring Security LDAP), PHP (`ldap_connect`), .NET (`System.DirectoryServices`), Python (`python-ldap`, `ldap3`) o Node (`ldapjs`). Un stack Java corporativo con login de dominio es casi siempre LDAP.
- **Pista de infraestructura**: 389/636 (o 3268/3269 para el *Global Catalog* de AD) abiertos hacia el backend; referencias a `dc=`, `ou=`, `cn=` en configuraciones, errores o parámetros.
- **Productos que lo delatan**: cualquier *appliance* de monitorización, ITSM, wiki o gestor de BBDD self-hosted trae login LDAP — y es justo la categoría donde cayeron las CVE de 2026 (LibreNMS, CloudBeaver, WeKan).

# Paso 2: mapear la superficie de inyección

Cualquier entrada que alimente un `search filter` **o** un DN. Lo que se pasa por alto:

| Superficie | Por qué se escapa |
| - | - |
| Usuario y contraseña del login | Es la obvia; suele estar cubierta |
| Campos de búsqueda y *lookup* | Buscar por nombre, email, teléfono, departamento |
| Filtros de listados y de paginación | El valor va al filtro, no al `WHERE` de una BBDD |
| <mark style="background: #FF5582A6;">La cabecera `Authorization`</mark> | **El caso LibreNMS**: en modo `ldap-authorization`, el usuario llega por HTTP Basic (`PHP_AUTH_USER`) y se concatena sin escapar. Ningún formulario que fuzzear |
| Cabeceras de SSO delegado | `REMOTE_USER`, `X-Forwarded-User`, `X-Remote-User`: cuando el proxy no las inyecta, el atacante sí |
| Atributos de SAML/OIDC | El `NameID` o un *claim* que la app usa para resolver la cuenta local contra el directorio |
| APIs de administración | `POST /api/users/search` con un JSON cuyo campo acaba en el filtro |

> [!important]+ La lección de `CVE-2026-109357` en una frase
> El bug de LibreNMS no estaba en el formulario de login: estaba en que, <mark style="background: #8000E1A6;">cuando `REMOTE_USER` no venía del proxy, el nombre de usuario se tomaba de la cabecera `Authorization` de HTTP Basic y se insertaba sin escapar</mark>, y la autenticación solo comprobaba que el usuario existiera. Un comodín en esa cabecera casaba todos los usuarios y grupos → admin sin autenticar. Si tu mapeo de superficie se detiene en los campos `<input>`, no lo encuentras.

# Paso 3: el sondeo, antes del payload

Igual que en [[01 - Detección de Command Injection|command injection]], primero se decide **qué observable** confirma la inyección. En LDAP hay una asimetría que define la metodología:

| Oráculo | Disponibilidad real | Qué prueba |
| - | - | - |
| Error de sintaxis visible | <mark style="background: #FF5582A6;">Raro</mark> — casi ningún framework lo propaga | Que participas en la estructura del filtro |
| **Diferencia de respuesta** | <mark style="background: #FFB86CA6;">El habitual</mark> | Que el resultado del filtro cambió |
| Número de resultados | Frecuente en buscadores | Ídem, cuantificado |
| Cambio de código HTTP / redirección | Frecuente en logins | Autenticación conseguida o no |
| Tiempo | <mark style="background: #FF5582A6;">No existe</mark>: LDAP no tiene `sleep` | — |

<mark style="background: #ADCCFFA6;">La ausencia de un oráculo temporal es la diferencia estructural con SQLi</mark>: no hay un comodín universal que funcione "a ciegas totales". Si la respuesta es idéntica haya o no resultados, no hay inyección explotable por este canal — hay que buscar otro observable (un contador, un log visible, un email que se dispara) o cambiar de superficie.

## El sondeo mínimo: desbalancear el paréntesis

El primer envío no debe ser un comando: debe ser **un metacarácter suelto**.

```text
admin)          → ¿cambia algo respecto a 'admin'?
admin(          → ídem
admin*          → ¿devuelve más resultados o autentica?
```

<mark style="background: #8000E1A6;">Si `admin)` se comporta distinto a `admin`, tu entrada participa en la estructura del filtro</mark>, sin necesidad de que se ejecute nada. Y si `admin*` amplía el resultado, el comodín llega sin filtrar: eso solo ya es media explotación.

# Paso 4: leer los errores, cuando los hay

Aquí hay un matiz que se malinterpreta constantemente y que cambia el diagnóstico.

| Código | Nombre | Origen | Qué significa para ti |
| - | - | - | - |
| **87** | `filterError` | <mark style="background: #FF5582A6;">**Cliente**</mark>, no servidor | La librería no pudo parsear la cadena de filtro: **la petición nunca salió**. Controlas el filtro, pero el DS no vio nada |
| **34** | `invalidDNSyntax` | Servidor | DN mal formado → <mark style="background: #FFB86CA6;">estás en una **DN injection**, no en una de filtro</mark> |
| **18** | `inappropriateMatching` | Servidor | Usaste una *matching rule* que el atributo no soporta (p. ej. igualdad sobre un atributo sin regla de igualdad). Error **semántico**, no de sintaxis |
| **2** | `protocolError` | Servidor | La petición no se pudo parsear a nivel de mensaje LDAP |
| **4** / **11** | `sizeLimitExceeded` / `adminLimitExceeded` | Servidor | Tu filtro devolvió **demasiadas entradas**: señal inequívoca de que lo ampliaste |
| **49** | `invalidCredentials` | Servidor | Bind fallido (usuario inexistente, contraseña mala, cuenta bloqueada o expirada) |
| **53** | `unwillingToPerform` | Servidor | Genérico; incluye el *simple bind* con DN pero **sin contraseña** que RFC 4513 §5.1.2 manda rechazar |

> [!warning]+ No existe un código de servidor para "filtro mal formado"
> Es el error de interpretación más común al leer un *stack trace*. <mark style="background: #FF5582A6;">No existe ningún código **de servidor** para un filtro sintácticamente inválido</mark> — comprobado contra el propio RFC 4511, cuya enumeración `resultCode` **termina en 80 (`other`)** y donde la cadena `filterError` no aparece ni una vez; el `87 filterError` pertenece al bloque de códigos **de cliente** (81-114), que vienen de los borradores de API de C y Java y que la librería genera localmente: *"This usually means that the client encountered a problem while trying to parse a string as a search filter"*. Consecuencias prácticas:
> - Ver un `filterError` **confirma** que tu entrada entra en la cadena del filtro —es un hallazgo— pero no dice nada sobre el servidor ni sobre las ACLs.
> - No lo uses como oráculo de extracción: no refleja el resultado de ninguna búsqueda.
> - Y si lo que ves es un **34**, cambia de guion entero: estás tocando un DN y te aplica RFC 4514, no 4515.
>
> *(Fuentes: [RFC 4511 §4.1.9](https://www.rfc-editor.org/rfc/rfc4511.txt) para la enumeración del protocolo, verificada el 2026-12-27 · [LDAP Result Code Reference — client-side codes](https://ldap.com/ldap-result-code-reference-client-side-result-codes/) y [core LDAPv3 codes](https://ldap.com/ldap-result-code-reference-core-ldapv3-result-codes/).)*

Los mensajes que sí suelen filtrarse al navegador, y que delatan el backend aunque no digan el código: `javax.naming.directory.InvalidSearchFilterException`, `ldap_search(): search failed`, `LDAPException`, `Bad search filter`, `System.DirectoryServices.Protocols`.

# Paso 5: confirmar con sintaxis propia de LDAP

| Prueba | SQLi | XPath | LDAP | NoSQL (Mongo) |
| - | - | - | - | - |
| `' or '1'='1` | ✅ | ✅ | <mark style="background: #FF5582A6;">❌</mark> | ❌ |
| `count(/*)`, `substring()` | ❌ | ✅ | ❌ | ❌ |
| `*)(uid=*` / `)(\|(&` | ❌ | ❌ | ✅ | ❌ |
| Comodín `*` amplía resultados | a veces | ❌ | ✅ | ❌ |
| `{"$ne": null}` / `[$ne]=` | ❌ | ❌ | ❌ | ✅ |

<mark style="background: #FFB86CA6;">La clave para distinguir LDAP: sus filtros **no usan comillas** ni la keyword `or` al estilo SQL</mark> — usan paréntesis y operadores prefijos. Por eso `' or '1'='1` **no** funciona en LDAP: la comilla se trata como un carácter más del valor y el filtro sigue siendo `(uid=' or '1'='1)`, que simplemente no casa con nadie. Mismo criterio en espejo que la [[01 - Detección de XPath Injection|detección de XPath]] y la [[02 - Detección de NoSQL injection|de NoSQL]].

Dos payloads de confirmación que no dependen de RFC 4526 (ver el aviso sobre `(&)` en la [[00 - Introducción a LDAP Injection|introducción]]) y por tanto funcionan también contra AD:

```ldap
# Entrada: admin)(objectClass=*
#   Filtro:  (&(uid=admin)(objectClass=*)(userPassword=loquesea))
#   El componente inyectado es siempre verdadero y la estructura queda válida.

# Entrada: *)(uid=*
#   Filtro:  (&(uid=*)(uid=*)(userPassword=loquesea))
#   Dos presencias encadenadas: amplía al máximo sin tocar la contraseña.
```

> [!info]+ WAF y realidad en 2026
> <mark style="background: #8000E1A6;">Los WAF rara vez traen firmas específicas de LDAP</mark>: el `OWASP Core Rule Set` tiene familias dedicadas a SQLi (`942*`), XSS (`941*`) y RCE (`932*`), pero no una familia de inyección LDAP equivalente. Lo que bloquea, cuando bloquea, es colateral: un `(` o un `*` que suman puntuación de anomalía por otra regla. Poco bloqueo, sí — pero también un bug infrecuente y con escasa concienciación entre desarrolladores, así que la detección es **manual** (proxy + sondeo de metacaracteres). Las herramientas confirman y automatizan; no descubren el punto → [[05 - Arsenal de herramientas LDAP]]. El detalle de lo que ve el defensor y cómo se le escapa está en [[07 - Detección y telemetría de LDAP Injection]].

> [!important]+ Caja blanca: ir al sink
> Con acceso al código la detección es determinista. Los sinks a buscar, por lenguaje:
> ```shell-session
> $ grep -rnE "ldap_search|ldap_list|ldap_read|ldap_bind" --include="*.php" .
> $ grep -rnE "new SearchRequest|InitialDirContext|\.search\(|setFilter" --include="*.java" .
> $ grep -rnE "search_s|search_ext|Connection\(.*\)\.search" --include="*.py" .
> $ grep -rnE "DirectorySearcher|SearchRequest\(" --include="*.cs" .
> ```
> Y después, la pregunta que de verdad decide: <mark style="background: #FF5582A6;">¿el valor pasa por `ldap_escape` / `escape_filter_chars` / `doRFC2254Encoding` **en todas** las rutas que llegan a ese sink?</mark> El fallo de Apache Karaf vivió años porque dos de cuatro rutas sí escapaban.

Confirmada la inyección, el primer objetivo suele ser el bypass de autenticación: [[02 - Bypass de autenticación con LDAP]].

> [!info]+ Fuentes
> [OWASP — LDAP Injection](https://owasp.org/www-community/attacks/LDAP_Injection) · [OWASP WSTG-INPV-06](https://owasp.org/www-project-web-security-testing-guide/latest/4-Web_Application_Security_Testing/07-Input_Validation_Testing/06-Testing_for_LDAP_Injection) · códigos de resultado: [ldap.com Result Code Reference](https://ldap.com/ldap-result-code-reference/) · [RFC 4513 §5.1.2](https://www.rfc-editor.org/rfc/rfc4513#section-5.1.2) (bind sin contraseña) · [HackTricks — LDAP Injection](https://book.hacktricks.wiki/en/pentesting-web/ldap-injection.html) · [PayloadsAllTheThings](https://swisskyrepo.github.io/PayloadsAllTheThings/LDAP%20Injection/).
