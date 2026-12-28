---
tags:
  - Web/Red-Team
  - LDAP
  - Tipo/Defensa
Descripción: "Por qué escapar no basta: las dos gramáticas, la autenticación por bind, y el patrón de autorización que dejó a LibreNMS abierto pese a tener escape"
Fecha de actualización: 2026-12-27
Nota previa: "[[05 - Arsenal de herramientas LDAP]]"
Nota siguiente: "[[07 - Detección y telemetría de LDAP Injection]]"
Area: "[[LDAP Injection.base|LDAP Injection]]"
---

La LDAP injection es más rara que la SQLi, así que <mark style="background: #FFB8EBA6;">hay mucha menos concienciación</mark>: potencialmente existe en cualquier aplicación con integración LDAP/AD. Las contramedidas son conocidas y simples, pero las CVE de 2026 demuestran que se aplican mal con una regularidad notable — y siempre de las mismas cuatro formas.

# Los cuatro modos de fallo, vistos en CVE reales

| Modo de fallo | Caso de 2026 | La corrección |
| - | - | - |
| **No escapar nada** | Zitadel, WeKan, CloudBeaver | Escapar con la función de la librería |
| <mark style="background: #FF5582A6;">**Escapar a medias**</mark> | Apache Karaf: solo duplicaba `\` | Escapar los **cinco** caracteres de RFC 4515 |
| **Escapar en unas rutas y no en otras** | Karaf: 2 de 4 rutas de llamada | Escapar en el punto que construye el filtro, no en cada llamador |
| **Escapar bien pero autorizar mal** | LibreNMS: *"authentication only checks user existence"* | Evaluar la autorización contra el **DN resuelto** |

<mark style="background: #8000E1A6;">El cuarto es el más interesante porque sobrevive al escape</mark>: aunque el nombre de usuario vaya perfectamente escapado, si la lógica es "si la búsqueda devuelve ≥1 entrada, adentro", la aplicación sigue siendo insegura por diseño. Escapar es necesario y no es suficiente.

# 1 · Escapar, con la gramática correcta

Dos contextos, dos gramáticas, **dos funciones distintas**. Confundirlas es un bug por sí solo:

| Contexto | Caracteres a escapar | PHP | Python | Java | .NET |
| - | - | - | - | - | - |
| **Filtro** (RFC 4515) | `*` `(` `)` `\` NUL | `ldap_escape($v, "", LDAP_ESCAPE_FILTER)` | `ldap.filter.escape_filter_chars()` | ESAPI `encodeForLDAP()` | escape manual / `LdapFilterEncode` |
| **DN** (RFC 4514) | `"` `+` `,` `;` `<` `>` `\`, espacio inicial/final, `#` inicial | `ldap_escape($v, "", LDAP_ESCAPE_DN)` | `ldap.dn.escape_dn_chars()` | ESAPI `encodeForDN()` | ídem |

```php
// Vulnerable: concatena la entrada directamente
$filter = '(&(cn=' . $_POST['username'] . ')(userPassword=' . $_POST['password'] . '))';

// Corregido: escapa cada valor con la gramática de FILTRO
$filter = sprintf('(&(cn=%s)(userPassword=%s))',
    ldap_escape($_POST['username'], '', LDAP_ESCAPE_FILTER),
    ldap_escape($_POST['password'], '', LDAP_ESCAPE_FILTER));
```

> [!danger]+ `ldap_escape()` sin el tercer argumento no escapa nada útil
> Es el error silencioso de PHP. Si se llama <mark style="background: #FF5582A6;">`ldap_escape($v)` sin especificar `LDAP_ESCAPE_FILTER` o `LDAP_ESCAPE_DN`, el parámetro `$flags` vale `0`</mark> y la función escapa *todos* los caracteres de ambos conjuntos — lo que "funciona" pero rompe valores legítimos (una coma en un `cn`) y empuja al desarrollador a quitarla. Peor aún es el patrón que se ve en revisiones: un `str_replace(['(' ,')'], '', $v)` casero que olvida el `*` y el NUL. <mark style="background: #FFB86CA6;">Usa siempre la función de la librería, con su flag, en el punto donde se construye la cadena</mark>.

# 2 · Autenticar con `bind`, no con un filtro

La defensa estructural: en lugar de meter la contraseña en un filtro, se resuelve el DN y se delega la verificación en el Directory Server. <mark style="background: #8000E1A6;">Sin filtro que contenga la contraseña, no hay bypass por comodín</mark>.

```php
// 1. Bind con la cuenta de servicio (mínimo privilegio)
ldap_bind($conn, $svcDn, $svcPass);

// 2. Buscar el DN del usuario — la entrada va ESCAPADA
$filter = sprintf('(uid=%s)', ldap_escape($user, '', LDAP_ESCAPE_FILTER));
$res    = ldap_search($conn, 'ou=people,dc=example,dc=htb', $filter, ['dn']);

// 3. Exigir exactamente UNA entrada. Dos o cero = rechazar.
if (ldap_count_entries($conn, $res) !== 1) { return false; }
$userDn = ldap_get_dn($conn, ldap_first_entry($conn, $res));

// 4. Rechazar contraseña vacía ANTES del bind (RFC 4513 §5.1.2: sería un bind anónimo)
if ($_POST['password'] === '') { return false; }

// 5. El DS valida la credencial
return @ldap_bind($conn, $userDn, $_POST['password']);
```

Los pasos 3 y 4 son los que la mayoría de implementaciones omiten:

> [!warning]+ Los dos pasos que casi nadie escribe
> - <mark style="background: #FF5582A6;">**Exigir exactamente una entrada**</mark>. Si la búsqueda devuelve varias y el código coge la primera, una inyección (o simplemente un directorio con `uid` duplicado entre ramas) permite elegir con qué identidad continúa el flujo. `count !== 1` → rechazar y registrar.
> - <mark style="background: #FF5582A6;">**Rechazar la contraseña vacía explícitamente**</mark>. [RFC 4513 §5.1.2](https://www.rfc-editor.org/rfc/rfc4513#section-5.1.2) establece que un *simple bind* con DN y contraseña vacía es una **petición de bind anónimo**, no un intento de autenticación. Un servidor conforme la rechaza con `unwillingToPerform` (53), pero no todos lo hacen, y una app que interprete "bind sin excepción" como "credenciales válidas" autentica a cualquiera. La comprobación va **antes** de llamar a `bind`, nunca después.

# 3 · Autorizar contra el DN resuelto, no contra el patrón

El fallo que el escape no arregla. Si la app decide los permisos a partir de la **búsqueda**, una inyección que amplíe el conjunto de resultados amplía los permisos:

```php
// MAL: "si la búsqueda de grupos devuelve algo, es admin"
$g = ldap_search($conn, $groupBase, "(&(cn=admins)(member=$userPattern))");
if (ldap_count_entries($conn, $g) > 0) { $isAdmin = true; }

// BIEN: la pertenencia se comprueba contra el DN ya autenticado, con Compare
$isAdmin = ldap_compare($conn, 'cn=admins,ou=groups,dc=example,dc=htb', 'member', $userDn);
```

<mark style="background: #ADCCFFA6;">La operación `Compare` es la herramienta correcta para "¿este DN pertenece a este grupo?"</mark>: responde sí/no sobre un DN concreto, no devuelve un conjunto que se pueda ensanchar. Y, a diferencia de un `Search`, no exige acceso `read` al atributo.

# 4 · Mínimo privilegio en el directorio

Lo que limita el daño cuando el escape falla:

- **La cuenta de bind de la aplicación** debe tener solo lo que necesita: `search`/`read` sobre la rama de usuarios y los atributos concretos que consume. Nada más. <mark style="background: #FFB86CA6;">Acota cuántos datos puede sacar un atacante con una inyección</mark>.
- **ACL por atributo.** El manual de OpenLDAP recomienda, para `userPassword`, `by self =xw / by anonymous auth / by * none`: escritura sin lectura para el propio usuario, `auth` para el anónimo, nada para el resto. Como `search` es *"needed to apply search filters"* y `auth` queda por debajo, <mark style="background: #8000E1A6;">esa ACL también bloquea la extracción ciega carácter a carácter</mark>, no solo la lectura. Es la mitigación que de verdad mata la nota 03.
- **No dejar `slapd` en su política por defecto**: el propio manual advierte que *"The default access control policy is allow read by all clients"*.
- **Deshabilitar los *anonymous binds*** si la aplicación no los necesita.
- **No guardar secretos en atributos consultables**: `description`, `info` y `comment` son los primeros sitios donde mira un atacante con acceso de lectura.

# 5 · Limitar lo que una inyección puede amplificar

| Control | Efecto |
| - | - |
| `sizelimit` / `timelimit` en el DS | Un `(objectClass=*)` inyectado devuelve `sizeLimitExceeded` (4) en vez de volcar el directorio |
| *Rate limiting* en el login | La extracción ciega necesita miles de peticiones: es el control que la hace inviable |
| Bloqueo de cuenta **con registro** | Detecta el barrido, pero ojo: también lo convierte en una DoS contra usuarios reales |
| Respuesta de error **uniforme** | <mark style="background: #FF5582A6;">Mata el oráculo</mark>: si "usuario inexistente" y "contraseña incorrecta" responden igual, la inyección ciega se queda sin canal |

> [!important]+ La respuesta uniforme es la contramedida más infravalorada
> Toda la [[03 - Exfiltración de datos y explotación ciega|explotación ciega]] depende de que la aplicación responda distinto según la búsqueda devuelva algo o nada. <mark style="background: #8000E1A6;">Una respuesta genérica e indistinguible —mismo texto, mismo código, misma longitud, mismo tiempo— elimina el oráculo aunque el filtro siga siendo inyectable</mark>. No arregla el bug, pero cierra el canal de explotación; y es barato. Misma filosofía que en la [[01 - Introducción a Blind SQL Injection|blind SQLi]].

> [!warning]+ El error clásico, que sigue vivo
> Como en la [[08 - Prevención de XPath Injection|prevención de XPath]], sanitizar **un solo** campo no basta: si el login escapa la contraseña pero no el usuario (o al revés), sigue siendo explotable — y con la contraseña hasheada antes de concatenar, el campo vulnerable es justamente el que queda. Escapar **toda** entrada, en **todas** las rutas, o mejor: migrar a autenticación por `bind`. La misma defensa en profundidad que en la [[10 - Prevención de SQL Injection|prevención de SQLi]].

Lo que el defensor ve cuando todo esto falla —y cómo se le escapa a un atacante cuidadoso— está en [[07 - Detección y telemetría de LDAP Injection]].

> [!info]+ Fuentes
> Escape de filtros: [RFC 4515 §3](https://www.rfc-editor.org/rfc/rfc4515#section-3) · de DN: [RFC 4514](https://www.rfc-editor.org/rfc/rfc4514) · bind anónimo: [RFC 4513 §5.1.2](https://www.rfc-editor.org/rfc/rfc4513#section-5.1.2) · ACLs y política por defecto: [OpenLDAP Admin Guide §8](https://www.openldap.org/doc/admin26/access-control.html) · [`ldap_escape` — PHP Manual](https://www.php.net/manual/en/function.ldap-escape.php) · [OWASP LDAP Injection Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/LDAP_Injection_Prevention_Cheat_Sheet.html) · avisos verificados en NVD (Karaf, LibreNMS, Zitadel, WeKan, CloudBeaver).
