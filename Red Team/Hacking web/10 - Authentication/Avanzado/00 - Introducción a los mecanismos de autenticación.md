---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Authentication
  - Tipo/Introduccion
Descripción: "Broken Authentication cubrió los ataques 'básicos' a un login: fuerza bruta, bypass, sesión"
Fecha de actualización: 2026-12-17
Nota previa:
Nota siguiente: "[[01 - Introducción a JWT]]"
Area: "[[Authentication Avanzado.base|Authentication Avanzado]]"
---

[[00 - Introducción a la autenticación|Broken Authentication]] cubrió los ataques "básicos" a un login: fuerza bruta, bypass, sesión. Este sub-tema sube de nivel a los **frameworks y estándares** que las organizaciones usan para centralizar la identidad — `JWT`, `OAuth` y `SAML` — y que, mal implementados, abren account takeovers de alto impacto. Son la materia del módulo CWEE *Attacking Authentication Mechanisms*.

# Por qué existen estos estándares

Las organizaciones quieren que el usuario entre **una vez** y acceda a todo (SSO), y reducir los silos de autenticación dispersos. <mark style="background: #ADCCFFA6;">JWT, OAuth y SAML son las tres piezas con las que se construye esa identidad federada y sin estado.</mark> Cada una resuelve un problema distinto, y conviene no confundirlas.

# Autenticación vs. autorización (otra vez, pero con matices)

La distinción importa más aquí que en ningún sitio, porque estos frameworks mezclan ambas:

- **Autenticación**: confirmar *quién* eres.
- **Autorización**: qué *puedes hacer*. Se gobierna con una política de control de acceso. Cuatro modelos clásicos:

| Modelo | Base de la decisión |
| - | - |
| `DAC` | El dueño del recurso decide quién accede |
| `MAC` | Etiquetas/clearances impuestas por el sistema |
| `RBAC` | **Roles** (admin, editor, lector) — el más común en web |
| `ABAC` | Atributos (departamento, hora, ubicación...) |

![Autenticación verifica la identidad del usuario con credenciales; autorización verifica su nivel de acceso a los recursos mediante políticas como DAC, MAC, RBAC y ABAC.](03 - Archivos/Images/Web-Pentesting/Authentication/IMG_7460.png)

<mark style="background: #8000E1A6;">Cuando comprometes la capacidad de la app de identificar al usuario que pide algo, comprometes toda su seguridad.</mark> Y eso es exactamente lo que permiten los fallos en estos tres estándares.

# El mapa: JWT, OAuth y SAML

| Estándar | Qué es | Para qué se usa |
| - | - | - |
| [[01 - Introducción a JWT\|JWT]] | Formato de token con datos firmados (JSON) | Token de sesión **stateless** |
| [[07 - Introducción a OAuth 2.0\|OAuth 2.0]] | Protocolo de **autorización** delegada | "Entrar con Google", acceso de apps a APIs sin compartir contraseña |
| [[11 - Introducción a SAML\|SAML]] | Estándar XML de SSO entre IdP y SP | SSO empresarial (federación) |

La confusión más extendida es tratar OAuth como un protocolo de autenticación. <mark style="background: #FFB8EBA6;">No lo es: OAuth 2.0 autoriza el acceso de una aplicación a un recurso, y no define cómo averiguar **quién** es el usuario</mark>. Esa pieza la añade OIDC encima, con el `id_token`. Las implementaciones que usan OAuth a secas como login —tomando el `access_token` y preguntando "¿de quién es?" a una API de perfil— son precisamente las que caen a la [[16 - Ataques a OpenID Connect y OAuth moderno|confusión de audiencia]], porque un `access_token` no dice para qué cliente se emitió a menos que alguien lo compruebe.

# Reconocerlos en el tráfico

Antes de atacar hay que saber qué tienes delante, y los tres dejan huellas inconfundibles. <mark style="background: #ADCCFFA6;">Esta es la primera lectura de cualquier auditoría de autenticación: cinco minutos con el proxy y sabes qué notas de este sub-tema aplican</mark>.

| Lo que ves | Qué es | Por dónde seguir |
| - | - | - |
| Una cadena `eyJ…` con **dos puntos** | JWT. El primer segmento decodifica a `{"alg":…,"typ":"JWT"}` | [[01 - Introducción a JWT\|01]] → `02`–`06`, `17` |
| Un parámetro `SAMLResponse` en un `POST`, Base64 de XML | SAML | [[11 - Introducción a SAML\|11]] → `12`–`14` |
| Redirecciones con `client_id`, `redirect_uri`, `response_type`, `state` | OAuth 2.0 u OIDC | [[07 - Introducción a OAuth 2.0\|07]] → `08`–`10`, `15`, `16` |
| Un `scope` que incluye `openid` | <mark style="background: #FFB86CA6;">OIDC, no OAuth a secas</mark>: hay un `id_token` con identidad firmada | [[15 - OpenID Connect (OIDC) - de OAuth a la identidad federada\|15]], `16` |
| `Authorization: DPoP …` en vez de `Bearer` | Tokens *sender-constrained* | [[18 - Gestión de sesión y cookies modernas\|18]] |
| Un `POST` con `assertion` y `grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer` | Puente JWT→OAuth | `06` y `07` |
| Una cookie opaca sin estructura | Sesión clásica con estado en servidor | [[10 - Ataques a tokens de sesión\|área fundacional]] |

Dos atajos que ahorran tiempo:

- **`/.well-known/openid-configuration`** es el documento de descubrimiento. Si responde, el objetivo habla OIDC y ese JSON te entrega los endpoints, los algoritmos aceptados (`id_token_signing_alg_values_supported`), los flujos permitidos (`response_types_supported`) y la URL del JWKS. <mark style="background: #FF5582A6;">Es el mejor único punto de partida del sub-tema</mark>: media auditoría de OIDC sale de leer ese fichero con atención.
- **El metadata del SP/IdP en SAML** (`/metadata`, `/saml/metadata`, `/simplesaml/module.php/saml/sp/metadata.php`) revela qué certificado espera el SP, si exige firma y qué *bindings* acepta.

> [!warning]+ Convivencia: lo normal es encontrar varios a la vez
> Una aplicación empresarial típica usa **SAML** para el SSO corporativo, **OIDC** para el login social, y un **JWT** propio como sesión interna una vez autenticado. <mark style="background: #8000E1A6;">Cada frontera entre dos de ellos es una traducción de identidad, y las traducciones son donde se pierden las validaciones</mark>: el `aud` que el IdP puso y el consumidor no comprueba, el `NameID` de SAML que se convierte en un claim de JWT sin verificar unicidad, el rol que viaja en un atributo y se copia al token interno. Mapea las tres capas antes de atacar una.

Y el orden en que se prueba cada rama durante un engagement —qué va primero, qué descarta qué y cuándo se abandona— está en [[20 - Playbook de autenticación avanzada]].

> [!info]+ Fuentes
> - [RFC 7519 — JWT](https://datatracker.ietf.org/doc/html/rfc7519) · [RFC 6749 — OAuth 2.0](https://datatracker.ietf.org/doc/html/rfc6749) · [SAML (OASIS)](https://wiki.oasis-open.org/security/FrontPage)
> - [OWASP — Authentication Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Authentication_Cheat_Sheet.html)
