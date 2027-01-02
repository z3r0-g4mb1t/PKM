---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Authentication
  - OIDC
  - OAuth
Descripción: "Validación floja del id_token, mix-up, PKCE downgrade y parsing de redirect_uri: los fallos de OIDC/OAuth, y OAuth 2.1 como el endurecimiento que los cierra"
Fecha de actualización: 2026-12-03
Nota previa: "[[15 - OpenID Connect (OIDC) - de OAuth a la identidad federada]]"
Nota siguiente: "[[17 - JWT avanzado - inyección de jwk, JWE y psychic signatures]]"
Area: "[[Authentication Avanzado.base|Authentication Avanzado]]"
---

Casi todos los ataques a OIDC son **validaciones que el relying party no hace** sobre el `id_token`, o **confianzas excesivas** en valores que el atacante controla (el `redirect_uri`, el IdP de destino). Esta nota recorre los vectores que separan a un pentester que "sabe que hay login con Google" de uno que lo rompe, y cierra con OAuth 2.1 como la línea base que los anula.

# Validación floja del id_token

El RP recibe el [[15 - OpenID Connect (OIDC) - de OAuth a la identidad federada|id_token]] y debe verificar firma, `iss`, `aud`, `exp` y `nonce`. Cada omisión es un ataque:

- **Firma no verificada / `alg:none`** — si acepta un token sin firma o con [[02 - Ataques a la verificación de firma JWT|alg:none]], forjas cualquier identidad cambiando `sub`/`email`.
- **`aud` no comprobado** — aceptas un id_token emitido para **otro** `client_id`. Si registras tu propia app en el mismo IdP, obtienes tokens válidos que el RP vulnerable acepta → suplantas a cualquier usuario (*cross-client confusion*).
- **`iss` no comprobado** — base del mix-up (abajo).
- **`nonce` ausente o no comprobado** — <mark style="background: #FFB86CA6;">replay de un id_token capturado</mark>; sin nonce ligado a la sesión, un token viejo vuelve a valer.
- **`email`/`sub` confundidos** — usar `email` (mutable, no siempre verificado) como clave de identidad en vez de `sub`: registras una cuenta en el IdP con el email de la víctima (si el IdP no exige verificación) y entras como ella. Comprueba siempre el claim `email_verified`.

# Mix-up attack

Cuando el RP soporta **varios IdPs**, el atacante inicia un flujo eligiendo un IdP honesto pero manipula la respuesta para que <mark style="background: #FFB86CA6;">el RP envíe el `code` al `token_endpoint` del IdP equivocado (controlado por el atacante)</mark>, filtrando el code o el token. La mitigación estándar es **devolver el `iss` en la respuesta de autorización** (RFC 9207, *Authorization Server Issuer Identification*) y que el RP lo verifique. Si el RP no lo hace y acepta varios IdPs, pruébalo.

# PKCE downgrade / omisión

Si el `token_endpoint` acepta canjear un `code` **sin** `code_verifier` (o con `code_challenge_method=plain`), el PKCE no protege: un code interceptado ([[Open Redirect.base|open redirect]], `Referer`, logs) se canjea. <mark style="background: #FF5582A6;">Prueba a quitar el `code_verifier` del canje</mark> — si el IdP devuelve tokens igual, está roto.

# Parsing del redirect_uri — el agujero clásico

El `redirect_uri` es a dónde el IdP manda el `code`. Si el IdP hace *matching* laxo, rediriges el code a tu dominio:

| Laxitud | Payload |
| - | - |
| Prefijo | `https://app.htb.attacker.com`, `https://app.htb@attacker.com` |
| Subcadena / path abierto | `https://app.htb/callback/../redirect?url=//attacker.com` |
| Comodín de subdominio | `https://evil.app.htb` si confía en `*.app.htb` |
| Open redirect encadenado | un `redirect_uri` válido que a su vez redirige a ti (→ [[Open Redirect.base\|open redirect]]) |

El robo del `code`/token vía `redirect_uri` + open redirect es una de las cadenas de **account takeover** más pagadas. Enlaza con la [[09 - Protección CSRF deficiente en OAuth|protección CSRF de OAuth]] (parámetro `state`).

# OAuth 2.1 — la línea base moderna

OAuth 2.1 (`draft-ietf-oauth-v2-1`, **revisión 18** a 11 de diciembre de 2026, con revisión temprana del HTTP directorate ese mismo mes y <mark style="background: #FFB8EBA6;">todavía sin número de RFC</mark>) **consolida las *best practices*** y convierte en obligatorio lo que antes era recomendación:

- <mark style="background: #ADCCFFA6;">PKCE **obligatorio para todos** los clientes</mark>, públicos y confidenciales.
- **Exact string matching** del `redirect_uri` (se acabó el matching laxo).
- **Eliminados** el grant *implicit* y el *resource owner password credentials*.
- **Rotación** de refresh tokens para clientes públicos.

Lo que de verdad lo respalda es la **Security BCP (RFC 9700, 2025)**, que es la referencia citable para un reporte. <mark style="background: #8000E1A6;">Un objetivo que siga permitiendo implicit, matching laxo de redirect_uri o PKCE opcional está, por definición, por debajo de la línea base de 2026.</mark>

> [!warning]+ Metodología rápida
> Saca el `/.well-known/openid-configuration`; comprueba `response_types_supported` (¿implicit?), prueba a (1) quitar/alterar la firma del id_token, (2) reusar un id_token de otra app/cliente, (3) canjear el code sin `code_verifier`, (4) manipular `redirect_uri` con las variantes de arriba, (5) omitir/reusar `state` y `nonce`. Cada "pasa" es severidad alta. La secuencia completa, con las dos mitades de PKCE por separado y el criterio de abandono, en [[20 - Playbook de autenticación avanzada]].

> [!info]+ Fuentes
> - [OAuth 2.0 Security Best Current Practice — RFC 9700 (2025)](https://www.rfc-editor.org/rfc/rfc9700.html)
> - [RFC 9207 — OAuth 2.0 Authorization Server Issuer Identification](https://www.rfc-editor.org/rfc/rfc9207.html)
> - [OAuth 2.1 draft (oauth.net/2.1)](https://oauth.net/2.1/) · [PortSwigger — OAuth 2.0 authentication vulnerabilities](https://portswigger.net/web-security/oauth)
