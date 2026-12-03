---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Authentication
  - OIDC
  - Tipo/Introduccion
Descripción: "OIDC es la capa de identidad sobre OAuth 2.0: qué añade el id_token, qué validaciones obligatorias tiene el relying party y dónde se abren los ataques"
Fecha de actualización: 2026-12-03
Nota previa: "[[14 - Vulnerabilidades adicionales y herramientas SAML]]"
Nota siguiente: "[[16 - Ataques a OpenID Connect y OAuth moderno]]"
Area: "[[Authentication Avanzado.base|Authentication Avanzado]]"
---
---

[[07 - Introducción a OAuth 2.0|OAuth 2.0]] resuelve **autorización** (dar a una app acceso a un recurso), no **autenticación** (saber quién es el usuario). Durante años las apps abusaron de OAuth para "login con…" interpretando mal el `access_token`, lo que generó una familia de bugs. <mark style="background: #ADCCFFA6;">**OpenID Connect (OIDC)** es la capa de identidad estandarizada encima de OAuth 2.0</mark>: define cómo un *Identity Provider* (IdP) prueba la identidad del usuario a un *Relying Party* (RP, la app) de forma verificable. Entenderlo es requisito para atacar el SSO moderno, que es casi todo OIDC (Google, Microsoft Entra, Okta, Auth0).

# Lo que OIDC añade a OAuth: el id_token

La pieza central es el **`id_token`**, un [[01 - Introducción a JWT|JWT]] firmado por el IdP que **afirma la identidad** del usuario. Mientras el `access_token` es opaco y va dirigido al *resource server*, el `id_token` va dirigido al RP y lleva *claims* estándar que el RP **debe validar**:

| Claim | Significado | Validación obligatoria del RP |
| - | - | - |
| `iss` | emisor (el IdP) | debe coincidir **exactamente** con el IdP esperado |
| `sub` | identificador único del usuario | es la identidad; estable por IdP |
| `aud` | audiencia | debe **contener el `client_id`** del RP |
| `exp` / `iat` | expiración / emisión | no caducado |
| `nonce` | valor aleatorio que el RP generó | debe coincidir con el enviado → anti-replay |
| `at_hash` | hash del `access_token` | liga el id_token a su access_token |

<mark style="background: #FFB86CA6;">Cada una de esas validaciones que el RP omite es un ataque</mark> — y los omiten con una frecuencia sorprendente. Ese es el mapa de la [[16 - Ataques a OpenID Connect y OAuth moderno|siguiente nota]].

# Endpoints y descubrimiento

OIDC es autodescriptivo. El documento de discovery expone toda la configuración del IdP:

```shell-session
$ curl https://idp.htb/.well-known/openid-configuration
```

De ahí salen las piezas que te interesan como atacante:

- `jwks_uri` — las claves públicas con las que verificar la firma del `id_token` (clave para la [[04 - Confusión de algoritmos JWT|confusión de algoritmos]] y la [[17 - JWT avanzado - inyección de jwk, JWE y psychic signatures|inyección de jwk]]).
- `authorization_endpoint`, `token_endpoint` — el flujo.
- `userinfo_endpoint` — más claims con el access_token.
- `response_types_supported`, `grant_types_supported` — si admite flujos débiles (implicit).

# Los flujos (y cuál es seguro hoy)

- **Authorization Code + PKCE** — el flujo correcto en 2026. El navegador recibe un `code` de un solo uso que el RP canjea por tokens en el back-channel; <mark style="background: #ADCCFFA6;">PKCE (`code_challenge`/`code_verifier`) ata el code a quien lo inició</mark>, evitando su robo.
- **Implicit** — devolvía los tokens directamente en la URL (fragment). <mark style="background: #FFB86CA6;">Deprecado</mark>: los tokens quedan en historial, logs y `Referer`. OAuth 2.1 lo elimina.
- **Hybrid** — mezcla; útil pero con más superficie.

```mermaid
sequenceDiagram
    participant U as Usuario/Navegador
    participant RP as Relying Party (app)
    participant IdP as Identity Provider
    U->>RP: "Login con IdP"
    RP->>U: redirect a authorization_endpoint<br/>(client_id, redirect_uri, nonce, code_challenge)
    U->>IdP: autentica
    IdP->>U: redirect a redirect_uri con ?code=...
    U->>RP: entrega el code
    RP->>IdP: code + code_verifier (back-channel)
    IdP->>RP: id_token (JWT) + access_token
    Note over RP: valida iss, aud, exp, nonce, firma
```

> [!important]+ El error histórico que OIDC vino a corregir
> Muchas apps hacían "login" leyendo el `access_token` y llamando a un endpoint tipo `/me`. El problema: <mark style="background: #FFB86CA6;">un access_token emitido para **otra** app podía colarse</mark> (confused deputy). El `id_token` con `aud` lo arregla **sólo si el RP valida el `aud`**. Si ves una integración que autentica con el access_token y no con un id_token validado, ya tienes un candidato fuerte.

> [!info]+ Fuentes
> - [OpenID Connect Core 1.0 (spec oficial)](https://openid.net/specs/openid-connect-core-1_0.html)
> - [OpenID Connect Discovery 1.0](https://openid.net/specs/openid-connect-discovery-1_0.html)
> - [PortSwigger — OAuth / OpenID](https://portswigger.net/web-security/oauth)
