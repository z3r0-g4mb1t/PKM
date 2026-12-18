---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Authentication
Descripción: "Los atributos de cookie como control de seguridad real: prefijos __Host-, bypasses de SameSite, session fixation moderna y tokens sender-constrained (DPoP)"
Fecha de actualización: 2026-12-17
Nota previa: "[[17 - JWT avanzado - inyección de jwk, JWE y psychic signatures]]"
Nota siguiente: "[[19 - WebAuthn, passkeys y MFA moderno]]"
Area: "[[Authentication Avanzado.base|Authentication Avanzado]]"
---

La sesión es donde desemboca toda la autenticación: da igual lo fuerte que sea el login si el token de sesión se puede robar, fijar o reutilizar. Esta nota cubre la **higiene moderna de cookies y sesión** —la parte que los atacantes explotan y los devs configuran mal— y los mecanismos de 2026 que atan el token a su dueño.

# Los atributos de cookie son controles, no adornos

| Atributo | Qué garantiza | Qué pasa si falta |
| - | - | - |
| `HttpOnly` | JS no lee la cookie | [[11 - Robo de sesión\|XSS roba la sesión]] directamente |
| `Secure` | sólo por HTTPS | viaja en claro, interceptable |
| `SameSite` | limita envío cross-site | [[CSRF.base\|CSRF]] trivial |
| `Domain`/`Path` | ámbito de la cookie | fuga a subdominios/paths ajenos |

# Prefijos de cookie: `__Host-` y `__Secure-`

Un problema sutil: una cookie puede fijarse desde un **subdominio** o por HTTP y "subir" al dominio padre (cookie tossing). Los prefijos lo blindan en el nombre:

- **`__Secure-`** — el navegador **rechaza** la cookie si no lleva `Secure`.
- **`__Host-`** — además exige **sin `Domain`** (no se comparte con subdominios), `Path=/` y `Secure`. <mark style="background: #ADCCFFA6;">Es el ámbito más estrecho posible y el estándar de oro para una cookie de sesión</mark>. Si una app crítica usa `session=...` a secas en vez de `__Host-session=...`, es una señal de madurez baja y un vector de **cookie tossing** desde un subdominio comprometido.

# Bypasses de SameSite

`SameSite=Lax` (el **default** de Chrome desde 2020) no es una barrera absoluta:

- **Ventana de 2 minutos de Lax+POST** (comportamiento de Chrome): una cookie recién puesta se envía cross-site en POST durante ~120 s.
- **Métodos GET**: `Lax` permite navegación top-level con GET → acciones sensibles por GET siguen siendo CSRF-ables.
- **Gadget same-site**: un [[Open Redirect.base|open redirect]] o un endpoint en el **mismo sitio** convierte una petición cross-site en same-site, saltándose SameSite.
- **Subdominios hermanos**: `SameSite` es *same-site*, no *same-origin* → un subdominio comprometido cuenta como same-site.

Esto redefine el [[CSRF.base|CSRF]] moderno: ya no es "¿hay token CSRF?" sino "¿hay token CSRF **y** la cookie es `SameSite=Strict`/`__Host-` **y** no hay gadget same-site?".

# Session fixation moderna

El servidor debe <mark style="background: #FFB86CA6;">**rotar** el identificador de sesión al autenticar</mark>. Si no lo hace, el atacante fija un id conocido en el navegador de la víctima (vía cookie tossing, parámetro, o un subdominio) **antes** del login; tras autenticarse la víctima, el atacante usa ese mismo id ya autenticado. Pruébalo: captura tu id pre-login, autentícate, comprueba si cambió. Si no cambia, hay fixation.

# El problema del JWT como sesión

Usar un JWT autofirmado como **cookie de sesión** parece elegante pero <mark style="background: #FFB86CA6;">no se puede **revocar**</mark>: hasta que expira, un token robado sigue valiendo (no hay estado en servidor que invalidar). Logout "borra la cookie" pero el token sigue siendo válido si el atacante lo copió. Para sesiones, el estado en servidor (o una lista de revocación / `jti` corto) sigue siendo superior; el JWT brilla para autorización efímera, no para sesión persistente.

# Tokens atados a su dueño: DPoP y mTLS

La defensa de fondo contra el robo de token es hacerlo **sender-constrained** (ligado a quien lo posee):

- **DPoP (RFC 9449)** — el cliente firma cada petición con una clave propia y adjunta una prueba (`DPoP` header) ligada al access_token; <mark style="background: #8000E1A6;">un token robado sin la clave privada es inútil</mark>. Cada vez más común en OAuth moderno.
- **mTLS-bound tokens (RFC 8705)** — el token se ata al certificado de cliente TLS.

Que un objetivo de alto valor **no** use token binding para tokens sensibles es un hallazgo de hardening legítimo, aunque de severidad menor que un robo activo.

## Cómo funciona DPoP, y cómo se prueba

Merece el detalle porque es el mecanismo que está sustituyendo al *bearer token* en OAuth moderno, y porque "firma cada petición" no dice gran cosa por sí solo.

<mark style="background: #ADCCFFA6;">La idea es que el token deje de ser una contraseña portadora y pase a ser una credencial que solo sirve a quien tiene una clave privada concreta</mark>. El flujo:

1. El cliente genera un par de claves **local y efímero**, que nunca sale de él.
2. Al pedir el token, envía una cabecera `DPoP` con un JWT firmado por esa clave, cuyo header incluye la clave **pública** en el campo `jwk`.
3. El servidor de autorización emite un access token que lleva, en su claim `cnf` (*confirmation*), el **thumbprint** de esa clave pública: `{"cnf":{"jkt":"<SHA-256 de la JWK>"}}`.
4. En cada petición al recurso, el cliente adjunta el access token **y** una nueva prueba `DPoP` firmada, que incluye el método HTTP (`htm`), la URL (`htu`), un identificador único (`jti`) y la hora (`iat`).
5. El servidor de recursos comprueba que el thumbprint del `cnf` del token coincide con la clave que firmó la prueba.

```http
GET /api/me HTTP/1.1
Authorization: DPoP eyJhbGciOiJSUzI1NiIsInR5cCI6ImF0K2p3dCJ9...
DPoP: eyJ0eXAiOiJkcG9wK2p3dCIsImFsZyI6IkVTMjU2IiwiandrIjp7Imt0eSI6IkVDIi...
```

<mark style="background: #8000E1A6;">El esquema del `Authorization` cambia de `Bearer` a `DPoP`: ese es el indicador de que la aplicación lo usa</mark>, y la primera cosa que mirar en el tráfico.

Qué se prueba contra una implementación de DPoP:

| Prueba | Qué fallo busca |
| - | - |
| Cambiar el esquema a `Bearer` y quitar la cabecera `DPoP` | <mark style="background: #FF5582A6;">Si el recurso lo acepta, DPoP es decorativo y el token vuelve a ser robable</mark> |
| Reenviar la misma prueba `DPoP` dos veces | Falta de control del `jti`: la prueba es reutilizable, lo que reabre el *replay* |
| Modificar `htu` o `htm` de la prueba hacia otro endpoint | El servidor no valida a qué petición está atada la prueba |
| Usar un token válido con una prueba firmada por **otra** clave | No se compara el `cnf.jkt` con la clave de la prueba: el vínculo no existe |
| Enviar un `iat` muy antiguo | Sin ventana temporal, una prueba capturada sirve indefinidamente |

La primera fila es la que más veces da positivo, y la razón es predecible: <mark style="background: #FFB8EBA6;">DPoP suele añadirse sobre una API que ya existía, y el soporte de `Bearer` se conserva "por compatibilidad"</mark>. Mientras ese camino siga abierto, la defensa no reduce la superficie en absoluto — es exactamente el mismo patrón que un PKCE que el servidor no exige.

> [!warning]+ Qué comprobar siempre
> Decodifica las cookies: ¿`HttpOnly`+`Secure`+`SameSite`? ¿prefijo `__Host-`? ¿rota el id al login y lo invalida al logout? ¿la sesión caduca de verdad en servidor? ¿es un JWT no revocable? Cada "no" es un escalón que, combinado con [[11 - Robo de sesión|XSS]] o un subdominio, lleva a secuestro de sesión.

> [!info]+ Fuentes
> - [OWASP — Session Management Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Session_Management_Cheat_Sheet.html)
> - [RFC 9449 — OAuth 2.0 Demonstrating Proof of Possession (DPoP)](https://www.rfc-editor.org/rfc/rfc9449.html)
> - [RFC 6265bis — Cookies: prefijos y SameSite](https://datatracker.ietf.org/doc/html/draft-ietf-httpbis-rfc6265bis)
