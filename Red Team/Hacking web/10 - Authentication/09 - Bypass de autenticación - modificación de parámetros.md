---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Authentication
Descripción: "La autenticación está rota cuando depende de la presencia o el valor de un parámetro HTTP que el cliente controla"
Fecha de actualización: 2026-12-17
Nota previa: "[[08 - Bypass de autenticación - acceso directo]]"
Nota siguiente: "[[10 - Ataques a tokens de sesión]]"
Area: "[[Authentication.base|Authentication]]"
---
La autenticación está rota cuando <mark style="background: #ADCCFFA6;">depende de la presencia o el valor de un parámetro HTTP que el cliente controla</mark>. Si el estado de "quién soy" o "qué privilegios tengo" viaja en un parámetro en vez de atarse a la sesión server-side, se manipula.

# El caso: un parámetro que decide el acceso

Tras loguearse como `htb-stdnt`, la app redirige a `/admin.php?user_id=183` y muestra datos limitados. Dos pruebas revelan el fallo:

1. **Quitar el parámetro** → te redirige al login, *aunque la cookie `PHPSESSID` siga siendo válida*. <mark style="background: #FF5582A6;">Eso delata que `user_id`, no la sesión, es lo que gobierna el acceso.</mark>
2. **Acceder directo** a `/admin.php?user_id=183` → `200 OK` con los datos.

```http
GET /admin.php?user_id=183 HTTP/1.1
Cookie: PHPSESSID=<válida>
```

Si `user_id` identifica al usuario y puedes <mark style="background: #FFB86CA6;">adivinar o forzar el ID del administrador</mark>, accedes con sus privilegios. El ID admin se obtiene con [[02 - Fuerza bruta de contraseñas en el login|fuerza bruta]] del parámetro. Es la frontera con [[06 - Introducción a IDOR|IDOR]]: el `user_id` controlable es un *Insecure Direct Object Reference* aplicado a la autenticación.

# La clase completa: confiar en el cliente

`user_id` es un caso; el patrón es "el servidor cree lo que dice el cliente". Parámetros que suelen gobernar acceso indebidamente:

| **Parámetro** | **Manipulación** |
| - | - |
| `role=user` / `isAdmin=false` | → `role=admin` / `isAdmin=true` |
| `admin=0` / `authenticated=false` | → `admin=1` / `authenticated=true` |
| `user_id=183` | → ID de otra cuenta (IDOR) |
| Respuesta `{"success":false}` | interceptar y → `true` (control en cliente) |

<mark style="background: #8000E1A6;">Estos parámetros aparecen en cookies, cuerpo POST, query string y JSON.</mark> Una variante en registro/edición de perfil es el **mass assignment**: interceptar el POST y **añadir** campos que el backend mapea ciegamente al modelo — `role=admin`, `is_admin=true`, `email_verified=true`, `account_balance=...`. Es endémico en frameworks que bindean el request entero al objeto (Rails `update_attributes`, Spring `@ModelAttribute`, Mongoose sin proyección). La clave es **añadir** el campo, no solo modificar uno existente.

> [!warning]+ Probar añadiendo, no solo modificando
> No basta con cambiar parámetros existentes: a veces hay que **inyectar** uno que el backend lee si está presente. Añadir `&admin=true`, `&debug=1` o `&role=admin` a una petición que no los traía es una prueba estándar. Herramientas como **Param Miner** (Burp) o **Arjun** descubren parámetros ocultos que disparan estos comportamientos.

# Type juggling: cuando la comparación es la vulnerabilidad

El caso anterior manipula **qué** parámetro envías. Este manipula **de qué tipo** es, y explota que PHP compara valores de distinto tipo convirtiéndolos antes. <mark style="background: #ADCCFFA6;">Con `==` (comparación laxa), PHP no compara lo que escribiste: compara lo que cree que significa</mark>.

## Los magic hashes

El caso explotable en caja negra. PHP trata como **numérica** cualquier cadena con forma de número, **notación científica incluida**: `"0e123"` se interpreta como `0 × 10^123`, es decir, **cero**. Y la [RFC *Saner numeric strings*](https://wiki.php.net/rfc/saner-numeric-strings) establece que dos cadenas se comparan numéricamente *si y solo si* **ambas** son numéricas.

Consecuencia: <mark style="background: #FF5582A6;">dos hashes que empiecen por `0e` y sigan solo con dígitos son `==` entre sí, porque ambos valen cero</mark>. Si la app compara `md5($password_enviada) == $hash_guardado` con `==`, y el hash guardado tiene esa forma, cualquier contraseña cuyo hash también la tenga entra.

Valores calculados y verificados:

```text
md5("240610708")   = 0e462097431906509019562988736854
md5("QNKCDZO")     = 0e830400451993494058024219903391
md5("aabg7XSs")    = 0e087386482136013740957780965295
sha1("10932435112")= 0e07766915004133176347055865026311692244
sha1("aaroZmOk")   = 0e66507019969427134894567494305185566735
```

```php
var_dump(md5("240610708") == md5("QNKCDZO"));   // bool(true)  — "0" == "0"
```

> [!warning]+ PHP 8 **no** arregló esto
> La creencia extendida es que la [RFC de PHP 8 sobre comparaciones](https://wiki.php.net/rfc/string_to_number_comparison) cerró el type juggling. Arregló **la mitad**: `0 == "foo"` pasó de `true` a `false`. Pero la propia tabla de la RFC lista <mark style="background: #FFB8EBA6;">`"0" == "0e214987142012"` como **`true` en ambas versiones**</mark>, porque ahí los dos operandos son cadenas numéricas y el cambio solo afecta a número-contra-cadena.
>
> <mark style="background: #8000E1A6;">El ataque de magic hash sigue funcionando en PHP 8.4 exactamente igual que en PHP 5</mark>. Lo único que cierra es `===` o `hash_equals()`, que además es de tiempo constante y es lo que debe exigir el informe.

## Las otras tres primitivas

| Primitiva | Qué pasa | Payload |
| - | - | - |
| **Array en vez de cadena** | `strcmp()` recibe un array, devuelve `NULL` y `NULL == 0` es cierto | `password[]=` en el query string, o `{"password":[]}` en JSON |
| **`in_array()` laxo** | Sin el tercer argumento `true`, `in_array("1abc", [1,2,3])` es cierto | Valor con prefijo numérico |
| **`switch` sobre cadena** | `switch` usa `==` internamente: `case 0:` casa con cualquier no-numérica en PHP 7 | Depende de versión |

<mark style="background: #FFB86CA6;">La primera es la más útil en caja negra y la que más veces se olvida probar</mark>, porque no requiere conocer ningún hash: basta con convertir el parámetro en array. En un login JSON es una sola modificación:

```json
{"username": "admin", "password": []}
```

Y la variante con operadores de MongoDB es la misma idea sobre otro motor — el parámetro deja de ser una cadena y pasa a ser una estructura que el código no esperaba. Ahí vive el [[03 - Bypass de autenticación|bypass de autenticación por NoSQLi]], que es type juggling con otro nombre.

## Cómo se prueba sin ver el código

1. Convertir cada parámetro de credencial en **array** (`password[]=`, `"password":[]`) y mirar si la respuesta cambia de "credenciales inválidas" a otra cosa — un `500`, un error de tipo o un acceso.
2. Enviar `0`, `"0"`, `0e1`, `true`, `null` y `[]` como valor del parámetro que decide el acceso.
3. Si hay un endpoint que compara un token o firma (API key, HMAC de webhook, token de reset), probar los `0e...` de arriba: <mark style="background: #FF5582A6;">la comparación laxa de un HMAC es el mismo bug con más impacto</mark>.
4. Un `500` o un *warning* de PHP en la respuesta es señal de que la comparación recibió algo inesperado — y eso ya indica por dónde seguir.

# Bypass por vías más avanzadas

La modificación de parámetros es el caso simple. La misma idea —saltarse la autenticación manipulando entrada— escala con técnicas que tienen su propio sub-tema:

- **Type juggling** → la sección anterior; es la vía que más veces se cita sin probar.
- **Inyección** que altera la consulta de login: `' OR 1=1 -- ` en [[02 - Subvertir la lógica de consulta|SQLi]].
- **Manipulación de tokens firmados** mal validados → [[01 - Introducción a JWT|JWT]] y la sesión, en [[10 - Ataques a tokens de sesión|la siguiente nota]].

> [!info]+ Fuentes
> - [OWASP WSTG — Bypassing Authentication Schema](https://owasp.org/www-project-web-security-testing-guide/stable/4-Web_Application_Security_Testing/04-Authentication_Testing/04-Testing_for_Bypassing_Authentication_Schema)
> - [RFC de PHP 8 *Saner string to number comparisons*](https://wiki.php.net/rfc/string_to_number_comparison) y [*Saner numeric strings*](https://wiki.php.net/rfc/saner-numeric-strings): de la primera sale la tabla donde `"0" == "0e214987142012"` sigue siendo `true` en PHP 8; de la segunda, la regla de que dos cadenas se comparan numéricamente solo si ambas son numéricas. Los valores de los *magic hashes* están calculados con `md5sum`/`sha1sum`, no copiados
> - [PortSwigger — Access control & IDOR](https://portswigger.net/web-security/access-control/idor) · [Arjun (param discovery)](https://github.com/s0md3v/Arjun)
