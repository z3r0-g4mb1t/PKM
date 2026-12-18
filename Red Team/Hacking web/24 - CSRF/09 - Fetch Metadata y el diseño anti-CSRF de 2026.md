---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - CSRF
  - Tipo/Defensa
Descripción: "Las cabeceras Sec-Fetch-* que el navegador pone y el atacante no puede tocar: cómo se construye una defensa sin tokens ni estado, y dónde sigue teniendo huecos"
Fecha de actualización: 2026-12-17
Nota previa: "[[08 - Clickjacking]]"
Nota siguiente: "[[10 - Detección y telemetría de CSRF]]"
Area: "[[CSRF.base|CSRF]]"
---

Los tokens CSRF llevan veinte años siendo la defensa primaria, y arrastran todos sus problemas: hay que generarlos, atarlos a la sesión, inyectarlos en cada formulario, rotarlos, y basta un endpoint que se olvide de validarlos para abrir el agujero. <mark style="background: #ADCCFFA6;">**Fetch Metadata** es la alternativa que recomiendan hoy Google y OWASP para aplicaciones nuevas: el navegador declara en cada petición de dónde viene, y el servidor decide con una regla de tres líneas, sin tokens, sin cookies y sin estado</mark>.

Es la defensa que falta en casi todo el material formativo de CSRF, y es la que te vas a encontrar al auditar un backend moderno.

# Las cabeceras

El navegador añade estas cabeceras a cada petición. <mark style="background: #FF5582A6;">Son `forbidden header names`: JavaScript **no puede** fijarlas ni modificarlas</mark>, ni desde `fetch`, ni desde `XMLHttpRequest`, ni con un formulario. Esa es toda la base de la defensa.

| Cabecera | Qué declara | Valores |
| - | - | - |
| `Sec-Fetch-Site` | **Relación entre el origen que pide y el que recibe** | `same-origin`, `same-site`, `cross-site`, `none` |
| `Sec-Fetch-Mode` | Cómo se hizo la petición | `navigate`, `cors`, `no-cors`, `same-origin`, `websocket` |
| `Sec-Fetch-Dest` | Para qué se va a usar la respuesta | `document`, `iframe`, `image`, `script`, `style`, `empty`… |
| `Sec-Fetch-User` | Si la navegación la activó el usuario | `?1` solo cuando hubo gesto; ausente si no |

Las cuatro son relevantes, pero <mark style="background: #FFB86CA6;">`Sec-Fetch-Site` es la que resuelve el CSRF</mark>, porque responde exactamente a la pregunta que todas las demás defensas intentan responder por vías indirectas: *¿esta petición viene de mi propio sitio?*

El valor `none` merece una nota aparte: significa que **no hay origen iniciador** — la víctima tecleó la URL, usó un marcador o abrió la página desde un cliente de correo. No es cross-site, pero tampoco es la propia aplicación.

# La regla

```python
# Pseudocódigo del middleware — el orden importa
def permitir(req):
    # 1. Sin la cabecera: navegador antiguo o cliente no-navegador
    if "Sec-Fetch-Site" not in req.headers:
        return True                      # ← ver la advertencia de más abajo

    # 2. Mi propio sitio: siempre
    if req.headers["Sec-Fetch-Site"] in ("same-origin", "same-site"):
        return True

    # 3. Métodos seguros: nunca cambian estado (y si lo hacen, ese es el bug)
    if req.method in ("GET", "HEAD", "OPTIONS"):
        return True

    # 4. Navegación top-level por gesto del usuario hacia un GET
    if (req.headers.get("Sec-Fetch-Mode") == "navigate"
            and req.method == "GET"
            and req.headers.get("Sec-Fetch-Dest") != "object"):
        return True

    return False                         # cross-site + método no seguro → 403
```

Google llama a este patrón *Resource Isolation Policy* y lo despliega con dos cabeceras de acompañamiento: `Cross-Origin-Opener-Policy` y `Cross-Origin-Resource-Policy`. Para CSRF, la pieza imprescindible es la de arriba.

## En frameworks reales

<mark style="background: #8000E1A6;">Desde **Go 1.25**, la biblioteca estándar lo trae implementado</mark>, lo que convierte esto en el estado del arte y no en una propuesta:

```go
srv := http.Server{
    Addr: ":8080",
    // Bloquea toda petición cross-origin no-segura de navegador
    Handler: http.NewCrossOriginProtection().Handler(mux),
}
```

La documentación de Go describe la semántica exacta, y vale la pena leerla porque es la especificación operativa del patrón:

> *"Cross-origin requests are currently detected with the `Sec-Fetch-Site` header, available in all browsers since 2023, or by comparing the hostname of the `Origin` header with the `Host` header. The `GET`, `HEAD`, and `OPTIONS` methods are safe methods and are always allowed."*
>
> *"Requests without `Sec-Fetch-Site` or `Origin` headers are currently assumed to be either same-origin or non-browser requests, and are allowed."*

Con dos escapes explícitos para los casos legítimos: `AddTrustedOrigin("https://partner.example")` y `AddInsecureBypassPattern("/webhooks/")`.

En otros stacks hay que escribirlo a mano, lo cual es media docena de líneas en cualquier middleware (`before_request` en Flask, un `app.use()` en Express, un middleware de Django).

# Los huecos — qué mirar al auditar

Fetch Metadata es sólida, pero no es magia. Estos son los puntos por los que se rompe un despliegue real:

| Hueco | Por qué | Cómo se prueba |
| - | - | - |
| <mark style="background: #FF5582A6;">**Ausencia de la cabecera = permitido**</mark> | Es el fallback que Go documenta y que todos los middlewares implementan, para no romper clientes no-navegador | Quitar `Sec-Fetch-Site` **y** `Origin` en Repeater. Desde un navegador no se puede, pero sí desde `curl`, una app móvil o un SSRF |
| `same-site` aceptado | Un subdominio es *same-site*. Si hay XSS o un *takeover* en cualquier subdominio, pasa el filtro | Comprobar si el middleware acepta `same-site` además de `same-origin`; lo seguro es solo `same-origin` |
| Endpoints `GET` state-changing | La regla 3 los deja pasar por diseño | El mismo test de siempre: `GET /api/account/delete` |
| Rutas con bypass configurado | `AddInsecureBypassPattern` y equivalentes | Enumerar `/webhooks/`, `/api/public/`, `/callback/` y probarlos cross-site |
| Middleware no registrado globalmente | Se aplica a un router y no a otro | Comparar el comportamiento entre endpoints: uno devuelve `403` cross-site y otro `200` |
| Capa de proxy que normaliza | Un gateway que reescribe o elimina las cabeceras `Sec-Fetch-*` | Mirar si llegan al backend (un endpoint de echo o una cabecera de debug) |

> [!important]+ La fila 1 no es una vulnerabilidad del navegador
> Un atacante **no puede** quitar `Sec-Fetch-Site` desde la página de la víctima: el navegador la pone siempre y JavaScript no la toca. <mark style="background: #FFB8EBA6;">El hueco solo se abre cuando la petición no sale de un navegador</mark>: un [[02 - Identificación de SSRF|SSRF]] que alcance el endpoint interno, un cliente móvil, o un atacante con posición de red. Por eso Fetch Metadata **no sustituye** a la autenticación ni a la autorización: sustituye al token CSRF, y solo frente a ataques desde un navegador.

Y la limitación que arrastra la familia entera: <mark style="background: #8000E1A6;">ninguna de estas cabeceras detiene el [[07 - Variantes de CSRF - login CSRF, method override y CSPT2CSRF#CSPT2CSRF: la petición la emite la propia aplicación|CSPT2CSRF]] ni el [[08 - Clickjacking#DoubleClickjacking: el ataque que no usa iframe|DoubleClickjacking]]</mark>, porque en ambos la petición la emite de verdad el sitio legítimo: su `Sec-Fetch-Site` es `same-origin` y su `Origin` es el correcto. Son ataques a la lógica del front-end y a la interfaz, no al aislamiento de orígenes.

# El diseño completo de 2026

Puesto en orden, lo que debería tener una aplicación nueva:

| Capa | Medida | Qué cubre |
| - | - | - |
| 1 | **Fetch Metadata** en middleware global, solo `same-origin` | El CSRF clásico, sin tokens |
| 2 | Cookies `__Host-` + `Secure` + `HttpOnly` + `SameSite=Lax` | *Cookie tossing* desde subdominio, downgrade a HTTP |
| 3 | Ningún `GET` que cambie estado; ningún `_method` por query string | El bypass de `Lax` y el [[07 - Variantes de CSRF - login CSRF, method override y CSPT2CSRF#Method override: revivir el `POST` desde un `GET`\|method override]] |
| 4 | `CSP frame-ancestors 'none'` + `COOP`/`CORP` | Enmarcado y aislamiento de ventana |
| 5 | `Vary: Origin` en toda respuesta con `ACAO` dinámico | [[03 - CORS Misconfigurations#5. Envenenamiento de caché por falta de `Vary: Origin`\|Envenenamiento de caché]] |
| 6 | Validar los identificadores **antes** de meterlos en una URL del front-end | CSPT2CSRF |
| 7 | Reautenticación o 2FA en las acciones críticas | DoubleClickjacking y todo ataque de un gesto |
| 8 | Token CSRF *pre-sesión* en el login | [[07 - Variantes de CSRF - login CSRF, method override y CSPT2CSRF#Login CSRF: el ataque al revés\|Login CSRF]] |

<mark style="background: #FF5582A6;">Las capas 6, 7 y 8 son las que faltan en prácticamente todas las aplicaciones auditadas</mark>, incluso en las que tienen las cinco primeras impecables. Son, por tanto, donde está el hallazgo.

Qué rastro deja cada uno de estos ataques, en qué log concreto aparece, y cómo se reduce esa huella: [[10 - Detección y telemetría de CSRF]].

> [!info]+ Fuentes
> - [MDN — `Sec-Fetch-Site`](https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Sec-Fetch-Site) · [`Sec-Fetch-Mode`](https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Sec-Fetch-Mode) · [`Sec-Fetch-Dest`](https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Sec-Fetch-Dest) · [`Sec-Fetch-User`](https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Sec-Fetch-User) · [Forbidden header names](https://developer.mozilla.org/en-US/docs/Glossary/Forbidden_request_header)
> - [web.dev — *Protect your resources from web attacks with Fetch Metadata*](https://web.dev/articles/fetch-metadata) (la *Resource Isolation Policy* y el pseudocódigo del que deriva el de esta nota)
> - [Go — `net/http.CrossOriginProtection`](https://pkg.go.dev/net/http#CrossOriginProtection) y las [notas de la versión 1.25](https://go.dev/doc/go1.25) (`NewCrossOriginProtection` añadida en go1.25.0); citas verbatim de su documentación, consultadas el 2026-12-17
> - [OWASP — CSRF Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Cross-Site_Request_Forgery_Prevention_Cheat_Sheet.html)
