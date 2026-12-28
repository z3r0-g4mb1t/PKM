---
tags:
  - Web/Red-Team
  - LDAP
  - Tipo/Introduccion
Descripción: "Cómo una aplicación que consulta un directorio LDAP o AD deja al atacante alterar el filtro de búsqueda, y qué se consigue con ello"
Fecha de actualización: 2026-12-27
Nota previa: ""
Nota siguiente: "[[01 - Detección de LDAP Injection]]"
Area: "[[LDAP Injection.base|LDAP Injection]]"
---

<mark style="background: #ADCCFFA6;">LDAP (Lightweight Directory Access Protocol) es el protocolo para consultar servidores de directorio</mark> como Active Directory u OpenLDAP. Muchas aplicaciones —sobre todo corporativas— lo usan para autenticar usuarios o buscar datos contra el directorio. Si la entrada del usuario se concatena en un *search filter* LDAP sin sanitizar, surge la **LDAP injection**: <mark style="background: #FFB86CA6;">bypass de autenticación, enumeración de cuentas y exfiltración de atributos del directorio</mark>.

<mark style="background: #FFB8EBA6;">A diferencia de XPath, la LDAP injection es muy relevante en entornos empresariales</mark>: intranets, SSO, portales de RRHH y libretas de direcciones tiran de AD constantemente. Y no es un bug de museo — en 2026 se publicaron CVE de inyección de filtro en Zitadel, WeKan, LibreNMS, CloudBeaver y Apache Karaf (§ *Dónde sobrevive*).

> [!info]+ Las dos caras de LDAP en el vault
> Esta área cubre **atacar una aplicación** que construye mal un filtro LDAP. La otra cara —usar LDAP como **herramienta de enumeración de Active Directory** desde una cuenta de dominio— vive en [[13 - LDAP en Active Directory]] (sub-tema del área AD), y el ataque al servicio LDAP expuesto, en [[06 - Ataque a LDAP]]. La sintaxis de filtros de RFC 4515 es la misma en los tres; aquí se abusa de ella por inyección, allí se usa para inventariar el directorio.

# El modelo del directorio

Un directorio no es una base de datos relacional, y la diferencia importa para explotarlo: no hay tablas, ni `JOIN`, ni un `information_schema` donde mirar el esquema. Hay un **árbol** de entradas.

- **Directory Server (DS)**: el servidor que almacena el árbol (OpenLDAP, Active Directory, 389-DS, ApacheDS).
- **Entry (entrada)**: una entidad del árbol —un usuario, un grupo, una unidad organizativa—. Se compone de:
  - **DN (Distinguished Name)**: su identificador único y su **ruta** en el árbol, formada por **RDN** (pares clave-valor) separados por comas, del más específico al más general: `uid=admin,ou=people,dc=hackthebox,dc=com`.
  - **Atributos**: pares tipo-valor. Un atributo puede ser multivaluado (`member` suele tener decenas).
  - **Object Classes**: definen qué atributos puede y debe tener la entrada (`person`, `inetOrgPerson`, `group`).
- **Operaciones** (RFC 4511): `Bind` (autenticar), `Search` (consultar), `Compare` (preguntar si un atributo tiene cierto valor, sin leerlo), `Add`, `Modify`, `Delete`, `Unbind`.

<mark style="background: #FF5582A6;">Las dos operaciones que deciden todo el ataque son `Bind` y `Search`</mark>: según cómo las combine el login de la aplicación, el mismo `payload` funciona o no funciona. Esa distinción es el núcleo del [[02 - Bypass de autenticación con LDAP|bypass de autenticación]].

# Dos superficies de inyección, no una

El material habitual solo cubre la primera, y por eso se escapan bugs reales:

| Superficie | Dónde se concatena la entrada | Gramática que la rige |
| - | - | - |
| **Filter injection** | Dentro del *search filter*: `(&(uid=INPUT)(…))` | [RFC 4515](https://www.rfc-editor.org/rfc/rfc4515) |
| <mark style="background: #FFB8EBA6;">**DN injection**</mark> | Dentro de un DN que se construye para `Bind` o `Search`: `uid=INPUT,ou=people,dc=…` | [RFC 4514](https://www.rfc-editor.org/rfc/rfc4514) |

<mark style="background: #8000E1A6;">Son gramáticas distintas y se escapan con funciones distintas</mark>: una `,` o un `+` inyectados en un DN cambian la rama del árbol a la que apunta la operación, y el escape de filtros (que solo trata `*()\` y NUL) ni los toca. El aviso de WeKan (`CVE-2026-25560`) nombra las dos a la vez: *"incorporated into LDAP search filters and DN-related values without adequate escaping"*. En la [[06 - Prevención de LDAP Injection|prevención]] esto se traduce en dos funciones separadas, no una.

# La sintaxis de los search filters

<mark style="background: #8000E1A6;">El detalle clave de LDAP: los filtros usan notación **prefija**</mark> — el operador va delante y cada componente entre paréntesis `()`. Así, `(&(name=Kaylie)(title=Manager))` significa "name=Kaylie **AND** title=Manager". Cada componente base es `(atributo operando valor)`.

| Tipo de match | Operando | Ejemplo | Qué evalúa |
| - | - | - | - |
| Igualdad | `=` | `(name=Kaylie)` | valor exactamente igual |
| Presencia | `=*` | `(name=*)` | <mark style="background: #FFB8EBA6;">el atributo **existe** en la entrada</mark> |
| Subcadena | `=a*b` | `(name=K*)` | prefijo / infijo / sufijo |
| Mayor-o-igual | `>=` | `(uid>=10)` | ordenación según la *matching rule* del atributo |
| Menor-o-igual | `<=` | `(uid<=10)` | ídem |
| Aproximado | `~=` | `(name~=Kaylie)` | definido por el servidor |

> [!important]+ Presencia ≠ subcadena: por qué `(uid=*)` devuelve todo
> `(uid=*)` **no** es "subcadena vacía": es un **filtro de presencia**, y devuelve toda entrada que tenga el atributo `uid`. Como cualquier cuenta lo tiene, equivale a listar todas las cuentas. En cambio `(uid=a*)` sí es un filtro de subcadena. <mark style="background: #FF5582A6;">La consecuencia operativa: para enumerar atributos basta `(atributo=*)` por atributo candidato</mark> — positivo significa "existe en esta entrada", y así se reconstruye el esquema de la entrada sin leer un solo valor. Es el sustituto LDAP del `information_schema`.

Operadores de combinación, y los dos literales booleanos:

| Nombre | Sintaxis | Ejemplo |
| - | - | - |
| And | `(&()())` | `(&(name=Kaylie)(title=Manager))` |
| Or | `(\|()())` | `(\|(name=Kaylie)(title=Manager))` |
| Not | `(!())` | `(!(name=Kaylie))` |
| True / False absolutos | `(&)` / `(\|)` | filtro universalmente verdadero / falso |

`&` y `|` admiten más de dos argumentos: `(&(a=1)(b=2)(c=3))` es válido, y eso es lo que permite inyectar componentes extra sin romper la estructura.

> [!warning]+ `(&)` **no** es el `or 1=1` de LDAP: depende de una extensión opcional
> Esto se repite mal en todos los cheatsheets, y cuesta horas contra un objetivo real. Los filtros `(&)` y `(|)` no están en la gramática base: los añade [RFC 4526](https://datatracker.ietf.org/doc/html/rfc4526) (*Proposed Standard*, 2006, Zeilenga/OpenLDAP), que define que un `and` con conjunto vacío **SHALL** evaluar a `True` y un `or` con conjunto vacío a `False`. Dos consecuencias:
> - <mark style="background: #FF5582A6;">Es una **feature opcional**</mark>. El servidor que la soporta publica el OID `1.3.6.1.4.1.4203.1.5.3` en el atributo `supportedFeatures` del **rootDSE**, y la propia RFC dice que los clientes no deberían usarla sin saber que está soportada. <mark style="background: #8000E1A6;">Si tienes acceso al puerto 389, consultar el rootDSE te dice de antemano si `(&)` va a funcionar</mark>.
> - **La documentación de Microsoft no la contempla**: la página de *Search Filter Syntax* de ADSI documenta la gramática de RFC 2254, donde `<filterlist> ::= <filter> | <filter> <filterlist>` exige **al menos un** elemento, y ni `(&)` ni `(|)` aparecen en ella. Contra Active Directory, no asumas que el `true` absoluto está disponible: usa una tautología explícita (`(objectClass=*)`, `(uid=*)`) como equivalente portable.
>
> ```shell-session
> $ ldapsearch -x -H ldap://target:389 -s base -b "" supportedFeatures supportedLDAPVersion
> ```

# El comodín y los operadores de rango

Dos piezas que son la base de casi toda la explotación:

- **El comodín `*`** convierte una igualdad en una subcadena. En un `(userPassword=*)` convierte la comprobación de contraseña en "que exista el atributo" — el bypass de autenticación de la nota 02.
- **Los rangos `>=` y `<=`** permiten **búsqueda binaria** sobre un valor sin usar el comodín, que es la vía cuando el `*` está filtrado ([[04 - Evasión de filtros en LDAP Injection|evasión]]).

> [!info]+ Extensible match: la sintaxis que abre AD
> RFC 4515 define además el *extensible match* `(atributo:OID:=valor)`, que delega la comparación en una *matching rule* identificada por OID. En Active Directory es lo que hace posible comparar **bits** de un atributo entero: `(userAccountControl:1.2.840.113556.1.4.803:=2)` devuelve las cuentas deshabilitadas. Inyectado, es un oráculo booleano potentísimo contra AD, porque permite preguntar por propiedades que no son cadenas. El catálogo de OIDs de matching rule está en [[13 - LDAP en Active Directory]].

# Atributos que importan

| Atributo | Significado | Atributo | Significado |
| - | - | - | - |
| `cn` | Nombre completo | `uid` / `sAMAccountName` | identificador de login (LDAP / AD) |
| `givenName` | Nombre | `sn` | Apellido |
| `mail` | Email | `memberOf` | grupos a los que pertenece |
| `objectClass` | Tipo de objeto | `userPassword` | contraseña (ver aviso) |
| `ou` | Unidad organizativa | `description` | descripción — <mark style="background: #FF5582A6;">nido habitual de credenciales</mark> |

> [!warning]+ `userPassword` no siempre es extraíble, y casi nunca es la contraseña
> La promesa de "extraer `userPassword` carácter a carácter" necesita dos condiciones que en 2026 rara vez se cumplen a la vez, y conviene saberlo antes de gastar miles de peticiones:
> - **Permiso.** En OpenLDAP la tabla de niveles de acceso separa `search` —*"needed to apply search filters"*— de `read` —*"needed to read search results"*—. La ACL básica que recomienda el propio manual (`by self =xw / by anonymous auth / by * none`) da a un anónimo solo `auth`, que **no alcanza para aplicar un filtro** sobre el atributo. Ahora bien: *"The default access control policy is allow read by all clients"*, así que un `slapd` sin ACLs configuradas sí es extraíble. <mark style="background: #FFB86CA6;">El factor determinante es la ACL, no el producto</mark>.
> - **Formato.** RFC 4519 no exige hash —el manual de OpenLDAP lo dice literalmente: *"RFC4519 specifies that passwords are not stored in encrypted (or hashed) form"*— pero OpenLDAP ofrece `{SSHA}`, `{CRYPT}` y compañía. Si el valor está hasheado, <mark style="background: #8000E1A6;">el filtro de subcadena casa contra la cadena `{SSHA}…`, no contra la contraseña</mark>: extraerás el prefijo del esquema de hash y luego base64, no credenciales usables. Sigue siendo útil (revela el esquema), pero no es lo que vendía el `payload`.
> - **Active Directory no expone nada parecido**: la contraseña vive en `unicodePwd`, que es de solo escritura y nunca se devuelve en una búsqueda.
>
> Fuente de los dos primeros puntos: [OpenLDAP Admin Guide §8.2.3 (Access Levels) y §14.4 (Password Storage)](https://www.openldap.org/doc/admin26/access-control.html).

# Dónde sobrevive la clase en 2026

La LDAP injection se da por extinta y no lo está. Cinco CVE de 2026, todas verificadas en NVD, con el mismo origen —concatenar el nombre de usuario en un filtro— y cinco lecciones distintas:

| CVE | Producto | Lección |
| - | - | - |
| [`CVE-2026-109357`](https://nvd.nist.gov/vuln/detail/CVE-2026-109357) | LibreNMS < 26.9.0 | <mark style="background: #FF5582A6;">El punto de inyección es la **cabecera `Authorization`**</mark> (`PHP_AUTH_USER`), no un formulario. Comodín → admin sin autenticar. CVSS 4.0 9.2 |
| [`CVE-2026-90979`](https://nvd.nist.gov/vuln/detail/CVE-2026-90979) | Apache Karaf | El escape existía pero solo duplicaba `\`, sin tocar `*()` ni NUL. **Escape parcial = sin escape** |
| [`CVE-2026-25560`](https://nvd.nist.gov/vuln/detail/CVE-2026-25560) | WeKan < 8.19 | Inyección en el filtro **y** en el DN. CVSS 3.1 9.8 |
| [`CVE-2026-44671`](https://nvd.nist.gov/vuln/detail/CVE-2026-44671) | Zitadel 2.71.11 → <3.4.10 / 4.15.0 | Inyección **ciega** en una plataforma de identidad: no da bypass completo, sí enumeración de usuarios y extracción de atributos |
| [`CVE-2026-142653`](https://nvd.nist.gov/vuln/detail/CVE-2026-142653) | CloudBeaver < 26.1.3 | Salta las restricciones de login del administrador, pero **sigue haciendo falta la contraseña**: impacto parcial, honestamente descrito |

> [!important]+ La lección de Karaf, que es la más transferible
> El código de Karaf sustituía `%u` en una plantilla de filtro y aplicaba una única "sanitización": duplicar las barras invertidas. <mark style="background: #FFB86CA6;">Dos de las cuatro rutas de llamada estaban a salvo por accidente</mark> —`LDAPLoginModule` y `LDAPPubkeyLoginModule` llamaban antes a `Util.doRFC2254Encoding()`, que sí escapa bien—, lo que **enmascaró el fallo durante años**. Las otras dos (`GSSAPILdapLoginModule` y `LDAPBackingEngine.listRoles`) pasaban el nombre sin escapar. Para el pentester: <mark style="background: #FF5582A6;">que un endpoint esté protegido no dice nada del resto</mark>; prueba cada ruta de autenticación por separado (formulario, Basic, SSO, API, SPNEGO).

Con la sintaxis y el modelo claros, el siguiente paso es reconocer el backend y confirmar el punto de inyección: [[01 - Detección de LDAP Injection]].

> [!info]+ Fuentes
> Gramática de filtros: [RFC 4515](https://www.rfc-editor.org/rfc/rfc4515) · DN: [RFC 4514](https://www.rfc-editor.org/rfc/rfc4514) · modelo y operaciones: [RFC 4511](https://www.rfc-editor.org/rfc/rfc4511) · filtros absolutos: [RFC 4526](https://datatracker.ietf.org/doc/html/rfc4526) · almacenamiento de contraseñas y ACLs: [OpenLDAP Admin Guide](https://www.openldap.org/doc/admin26/) · gramática documentada por Microsoft: [Search Filter Syntax (ADSI)](https://learn.microsoft.com/en-us/windows/win32/adsi/search-filter-syntax). CVE verificadas contra la API de NVD el 2026-12-27.
