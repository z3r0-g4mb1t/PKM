---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Authentication
  - JWT
Descripción: "Los ataques JWT que van más allá de alg:none y la confusión de algoritmos: inyectar tu clave en el header jwk, romper JWE y la firma fantasma de ECDSA en Java"
Fecha de actualización: 2026-12-03
Nota previa: "[[16 - Ataques a OpenID Connect y OAuth moderno]]"
Nota siguiente: "[[18 - Gestión de sesión y cookies modernas]]"
Area: "[[Authentication Avanzado.base|Authentication Avanzado]]"
---
---

Las notas [[02 - Ataques a la verificación de firma JWT|alg:none]], [[04 - Confusión de algoritmos JWT|confusión de algoritmos]] y [[05 - Más ataques JWT - jku, kid y x5c|jku/kid/x5c]] cubren el núcleo. Esta añade los vectores que un senior tiene en el arsenal y que suelen escaparse: la **inyección de `jwk`**, los ataques contra **JWE** (JWT cifrado) y la **Psychic Signature** de Java, un fallo que convirtió en triviales las firmas ECDSA de medio ecosistema.

# Inyección de clave en el header `jwk`

El header de un JWS admite el parámetro **`jwk`**: una clave pública **embebida en el propio token**. Es distinto de [[05 - Más ataques JWT - jku, kid y x5c|`jku`]] (que apunta a una URL). El fallo: <mark style="background: #ADCCFFA6;">librerías que verifican la firma con la clave que viene **dentro** del token</mark> en lugar de con la clave que el servidor tiene configurada.

```json
{
  "alg": "RS256",
  "jwk": { "kty":"RSA", "n":"<tu módulo>", "e":"AQAB" }
}
```

Generas tu par de claves, firmas el token con tu privada e incrustas tu pública en `jwk`. Si el servidor confía en ella, <mark style="background: #FFB86CA6;">tu firma valida y forjas cualquier identidad</mark>. En `jwt_tool`: `-X i` (inject jwk). La defensa es la misma de siempre: la clave la decide el servidor, nunca el token.

# Ataques contra JWE (JWT cifrado)

Un JWE tiene **cinco** partes (header, key, iv, ciphertext, tag) en vez de tres. Superficie específica:

- **Algoritmos de gestión de clave débiles**: `RSA1_5` (PKCS#1 v1.5) es vulnerable a un **oráculo de padding de Bleichenbacher** → recuperación de la clave de contenido. `ECDH-ES` mal implementado sufre el **Invalid Curve Attack** (enviar un punto que no está en la curva para extraer la clave privada). Prefiere ver `RSA-OAEP`/`ECDH-ES` **bien** implementados; `RSA1_5` es bandera roja.
- **Confusión de dirección de clave**: igual que en JWS, mezclar roles de clave.
- **`zip: DEF`**: compresión antes de cifrar → un **JWE bomb** (descompresión masiva) como DoS.
- Y el error de diseño de fondo: cifrar **no** autentica al emisor; sigue haciendo falta validar quién firmó/emitió.

# Psychic Signatures — CVE-2022-21449

El fallo más espectacular reciente en JWT. <mark style="background: #FFB86CA6;">Java 15 a 18 reimplementó ECDSA en puro Java y **no rechazaba** la firma `(r=0, s=0)`</mark>. Como la verificación ECDSA, mal hecha, da válido para `r=s=0` frente a **cualquier** clave y **cualquier** mensaje, <mark style="background: #FFB86CA6;">podías forjar un JWT firmado con `ES256`/`ES384`/`ES512` sin conocer ninguna clave</mark>: bastaba poner `r` y `s` a cero (una firma que codifica a bytes nulos).

```text
alg: ES256
firma = base64url( 00...00 )   ← r y s a cero → "válida" en Java 15-18 sin parche
```

Descubierto por Neil Madden (abril 2022). Prueba de oro cuando el backend es Java moderno y usa ECDSA: manda un token `ES256` con firma nula. Si valida, es RCE-de-identidad instantáneo. Parcheado en los *Critical Patch Updates* de Oracle de abril 2022.

# `kid` como inyección (más allá de la nota 05)

El `kid` (key ID) elige qué clave usar, y a menudo se usa **sin sanear** para construir una ruta o una consulta:

- **Path traversal**: `kid: "../../../../dev/null"` → el servidor lee un fichero vacío como clave → firmas HMAC con clave **vacía/conocida**. Variante con `/proc/sys/...` o un fichero cuyo contenido controlas (un upload).
- **SQLi**: `kid: "x' UNION SELECT 'clave_conocida'-- -"` → devuelves tú la clave de verificación.
- **Command injection** si el `kid` alimenta un comando.

<mark style="background: #8000E1A6;">El patrón es el mismo de toda inyección: un valor controlado por el atacante decide de dónde sale la clave de verificación.</mark>

> [!warning]+ Checklist operativo
> Ante cualquier JWT: decodéalo (header primero). Si ves `jwk` → inyección directa. `jku`/`x5u` → [[05 - Más ataques JWT - jku, kid y x5c|nota 05]]. `kid` → prueba traversal/SQLi. `alg: ES*` y backend Java → [[#Psychic Signatures — CVE-2022-21449|psychic signature]]. Cinco partes → JWE, revisa el `alg` de gestión de clave. `jwt_tool` automatiza casi todo (`-X` para cada modo).

> [!info]+ Fuentes
> - [Neil Madden — Psychic Signatures in Java (CVE-2022-21449, 2022)](https://neilmadden.blog/2022/04/19/psychic-signatures-in-java/)
> - [PortSwigger — JWT attacks (jwk / kid injection)](https://portswigger.net/web-security/jwt)
> - [RFC 7519 — JSON Web Token](https://www.rfc-editor.org/rfc/rfc7519.html) · [RFC 7516 — JSON Web Encryption](https://www.rfc-editor.org/rfc/rfc7516.html)
