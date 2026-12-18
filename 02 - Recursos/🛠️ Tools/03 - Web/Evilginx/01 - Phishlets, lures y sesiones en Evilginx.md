---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Authentication
Descripción: "La anatomía de un phishlet campo a campo, los comandos de configuración y qué hace cada opción de un lure, leído del código y del ejemplo oficial"
Fecha de actualización: 2026-12-17
Nota previa: "[[00 - Introducción a Evilginx y el modelo adversary-in-the-middle]]"
Nota siguiente: "[[02 - Detectar y frenar un ataque AiTM]]"
Area: "[[Evilginx.base|Evilginx]]"
---

Evilginx tiene tres conceptos propios y todo lo demás deriva de ellos. <mark style="background: #ADCCFFA6;">El **phishlet** describe cómo proxyear un sitio; el **lure** es una URL concreta generada a partir de un phishlet; la **session** es lo capturado</mark>.

| Concepto | Qué es |
| - | - |
| **Phishlet** | Fichero YAML: qué hosts proxyear, qué cookies constituyen la sesión, qué cadenas reescribir, dónde está el login |
| **Lure** | Una URL de cebo. Varias por phishlet, cada una con su propio filtrado y sus propias sesiones |
| **Session** | Usuario, contraseña y —lo que importa— los `tokens` de sesión, exportables para importar en un navegador |

# Anatomía de un phishlet

El repositorio público solo trae `phishlets/example.yaml`, que es el documento de referencia del formato. Reproducido íntegro, porque cada línea significa algo:

```yaml
min_ver: '3.0.0'
proxy_hosts:
  - {phish_sub: 'academy', orig_sub: 'academy', domain: 'breakdev.org', session: true, is_landing: true, auto_filter: true}
sub_filters:
  - {triggers_on: 'breakdev.org', orig_sub: 'academy', domain: 'breakdev.org', search: 'something_to_look_for', replace: 'replace_it_with_this', mimes: ['text/html']}
auth_tokens:
  - domain: '.academy.breakdev.org'
    keys: ['cookie_name']
credentials:
  username:
    key: 'email'
    search: '(.*)'
    type: 'post'
  password:
    key: 'password'
    search: '(.*)'
    type: 'post'
login:
  domain: 'academy.breakdev.org'
  path: '/evilginx-mastery'
```

## `proxy_hosts`: qué dominios se retransmiten

Cada entrada mapea un subdominio del sitio real a uno de tu dominio de phishing.

| Campo | Qué hace |
| - | - |
| `orig_sub` / `domain` | El host **real** que se proxyea |
| `phish_sub` | El subdominio equivalente bajo **tu** dominio |
| `session` | <mark style="background: #FFB86CA6;">Si las cookies de este host cuentan como parte de la sesión a capturar</mark> |
| `is_landing` | Si este host es el punto de entrada del lure |
| `auto_filter` | Reescribe automáticamente las apariciones del dominio original en las respuestas |

<mark style="background: #FF5582A6;">Aquí está la mayor parte del trabajo real de escribir un phishlet</mark>: un login corporativo moderno reparte el flujo entre varios hosts —el portal, el IdP, un CDN que sirve el JavaScript, un endpoint de telemetría—, y **cada** host que participe en la autenticación tiene que estar listado. Si falta uno, el navegador de la víctima lo pide al dominio real, la sesión se parte y el flujo se rompe de una forma difícil de diagnosticar.

El método para averiguarlos es mecánico: completar el login con el proxy del navegador abierto y anotar todos los dominios distintos que intervienen entre la primera petición y la cookie final.

## `sub_filters`: reescritura de contenido

`auto_filter` sustituye el dominio original por el tuyo en las respuestas. `sub_filters` cubre lo que ese automatismo no alcanza: cadenas embebidas en JavaScript, dominios escritos con otra codificación, `Content-Security-Policy` que haya que relajar, comprobaciones de `window.location` en el cliente.

El campo `mimes` acota a qué tipos de respuesta se aplica el reemplazo, y es importante para no corromper binarios. <mark style="background: #FFB8EBA6;">Un filtro mal acotado que toque `application/javascript` puede romper el bundle y con él todo el login</mark>.

## `auth_tokens`: qué constituye la sesión

La lista de cookies que, juntas, **son** el acceso autenticado. El `domain` admite el prefijo con punto (`.academy.breakdev.org`) para abarcar subdominios.

Determinarlo bien es lo que distingue una captura útil de una inservible: <mark style="background: #8000E1A6;">si falta una de las cookies que el sitio exige, los tokens exportados no autentican y parece que el ataque ha fallado cuando en realidad el phishlet está incompleto</mark>. El modo de verificarlo es el inverso: tomar una sesión propia legítima, ir borrando cookies una a una y ver cuáles son imprescindibles.

## `credentials` y `login`

`credentials` localiza usuario y contraseña en la petición: `key` es el nombre del parámetro, `type` dónde buscarlo (`post`, `json`, `query`), y `search` una expresión regular para extraer el valor. `login` indica el dominio y la ruta del formulario, que es a donde apunta el lure por defecto.

# Configuración y comandos

Los comandos de primer nivel son siete: `config`, `phishlets`, `lures`, `sessions`, `blacklist`, `proxy` y `clear`.

```shell-session
$ sudo ./evilginx -p ./phishlets
```

```text
: config domain midominio.htb          # el dominio bajo el que se sirven los subdominios de phishing
: config ipv4 203.0.113.10             # la IP externa del servidor
: config autocert on                   # certificados vía Let's Encrypt

: phishlets hostname <nombre> login.midominio.htb
: phishlets enable <nombre>

: lures create <nombre>
: lures get-url 0
: lures edit 0 redirect_url https://sitio-legitimo.htb/
```

Tres valores de `config` que importan más de lo que parece:

- **`unauth_url`** — a dónde se manda a quien llega a tu infraestructura sin un lure válido. Por defecto Evilginx devuelve un error; apuntarlo a un sitio inocuo evita que un escaneo casual identifique el servidor.
- **`redirect_url`** (por lure) — a dónde va la víctima **después** de que la sesión se capture. <mark style="background: #FFB86CA6;">Es el detalle que cierra el engaño</mark>: si se la deja en el sitio proxyeado, puede notar el dominio; si se la redirige al sitio real ya autenticada o al portal normal, la experiencia es indistinguible.
- **`gophish`** — integración con GoPhish para el envío, de modo que el seguimiento de la campaña y la captura queden en un mismo flujo.

## Las opciones de un lure

Leídas del código, un lure admite: `phishlet`, `hostname`, `path`, `redirector`, `ua_filter`, `redirect_url`, `paused`, `info` y los cuatro de Open Graph (`og_title`, `og_desc`, `og_image`, `og_url`).

| Opción | Para qué |
| - | - |
| `ua_filter` | Una **expresión regular** contra el `User-Agent`: solo se sirve el phishing a quien casa |
| `redirector` | Una página HTML propia que se sirve antes de redirigir al proxy |
| `og_*` | Los metadatos Open Graph de la previsualización del enlace en Teams, Slack o WhatsApp |
| `pause` / `unpause` | Desactiva temporalmente el lure sin borrarlo |

<mark style="background: #FF5582A6;">`ua_filter` y `redirector` son, en la práctica, controles anti-análisis</mark>, y conviene llamarlos por su nombre: filtrar por `User-Agent` sirve para que los *crawlers* de seguridad que inspeccionan enlaces en correo reciban algo inocuo mientras el objetivo recibe el proxy. Lo mismo el `redirector`, que interpone una página intermedia. Son también la razón de que una URL reportada por un usuario "no haga nada" cuando el analista la abre — un detalle que importa en el lado defensivo y que está en [[02 - Detectar y frenar un ataque AiTM|la nota siguiente]].

El `blacklist` cumple la misma función desde el otro extremo, con cuatro modos: `all` (bloquea toda IP nueva), `unauth` (solo las que llegan sin lure válido), `noadd` (no añade más) y `off`.

# Las sesiones

```text
: sessions          # lista las capturadas
: sessions 1        # el detalle de una, con los tokens
```

El detalle de una sesión incluye los `tokens` en formato JSON, listos para importar en un navegador con una extensión de edición de cookies. <mark style="background: #8000E1A6;">Ese es el artefacto del ataque: no la contraseña, sino el bloque de cookies que presenta ante el sitio real como la víctima ya autenticada</mark>.

> [!warning]+ Lo que no resuelve Evilginx
> - **Acceso condicional por dispositivo o ubicación.** Si la política exige un dispositivo conforme o una IP corporativa, la sesión capturada puede no servir desde tu infraestructura. Es una de las mitigaciones más efectivas y conviene comprobar si el objetivo la tiene antes de montar nada.
> - **Vinculación de la sesión al cliente.** [[18 - Gestión de sesión y cookies modernas#Cómo funciona DPoP, y cómo se prueba\|DPoP]] o los tokens atados a mTLS hacen inútil la cookie robada por la misma razón que WebAuthn hace inútil el proxy.
> - **La parte humana.** Sigue haciendo falta que alguien abra la URL, y eso es ingeniería social, no configuración.

> [!info]+ Fuentes
> - [Evilginx (kgretzky)](https://github.com/kgretzky/evilginx2) · el contenido de `phishlets/example.yaml` está reproducido literalmente del repositorio.
> - Comandos de primer nivel, opciones de lure (`ua_filter` como regex compilada, `redirector`, los cuatro `og_*`) y los cuatro modos de `blacklist` leídos de `core/terminal.go` en `master`.
