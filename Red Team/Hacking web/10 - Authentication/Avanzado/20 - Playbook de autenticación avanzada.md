---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Authentication
  - JWT
  - OAuth
  - SAML
  - OIDC
  - Tipo/Playbook
Descripción: "El procedimiento de JWT, OAuth, SAML, sesión y WebAuthn - fingerprint de las capas, las tres familias de fallo y el orden de pruebas de cada rama"
Fecha de actualización: 2027-01-01
Nota previa: "[[19 - WebAuthn, passkeys y MFA moderno]]"
Nota siguiente: ""
Area: "[[Authentication Avanzado.base|Authentication Avanzado]]"
---

El sub-tema tiene cinco ramas —JWT, OAuth/OIDC, SAML, sesión y WebAuthn— y veinte notas de técnica. Esta es la capa que decide **qué rama toca, en qué orden se prueba y cuándo se abandona**. No repite los ataques: los encadena.

Tres reglas gobiernan todo. <mark style="background: #FF5582A6;">**Mapea las tres capas antes de atacar una**</mark>: lo normal en una aplicación empresarial es SAML para el SSO corporativo, OIDC para el login social y un JWT propio como sesión interna, y <mark style="background: #8000E1A6;">cada frontera entre dos de ellas es una traducción de identidad donde se pierden las validaciones</mark>. <mark style="background: #FFB86CA6;">**La prueba más barata va primero**</mark>: presentar un token de otra aplicación del mismo emisor cuesta treinta segundos y rompe más implementaciones que cualquier forja criptográfica. Y **lo que se reporta casi nunca es «la firma es débil»**: es que el token no caduca, no se revoca, no se comprueba para quién se emitió, o que existe un camino que rodea el mecanismo fuerte.

# Las tres familias de fallo

Los veinte ataques del sub-tema son tres errores repetidos en cinco formatos distintos. Reconocer cuál tienes delante dice qué probar sin consultar el catálogo.

| Familia | El error | Dónde aparece |
| - | - | - |
| **1 · El mensaje elige su propia clave** | La implementación usa la clave que el token declara, en vez de la que el servidor tiene configurada | `alg` · `jwk` · `jku` · `kid` · `x5c`/`x5u` en JWT · `ds:KeyInfo/X509Certificate` en SAML · búsqueda de la clave por el `id` de la petición en WebAuthn |
| **2 · «Está firmado» ≠ «lo que leo está firmado»** | El verificador valida una cosa y la lógica de negocio lee otra | XSW · assertions múltiples · comment injection / C14N · exclusión parcial de firma · void canonicalization |
| **3 · Firma válida, contexto equivocado** | La firma dice quién emitió; no dice **para quién**, **para qué servicio** ni **si sigue vigente** | `aud` · `iss` · `nonce` · `exp` · binding del `state` · `InResponseTo` · `Audience` de SAML · replay del `challenge` · `cnf` de DPoP |

<mark style="background: #ADCCFFA6;">La familia 3 es la que más compromisos serios produce y la que menos se prueba</mark>, porque no parece un ataque: no rompes nada, presentas una credencial auténtica en el sitio equivocado.

# El flujo

```mermaid
flowchart TD
    A["0 · Fingerprint<br>5 min con el proxy"] --> B{"¿Qué hay<br>en el tráfico?"}
    B -->|"eyJ… con 2 puntos"| C["Rama JWT"]
    B -->|"client_id · redirect_uri · state"| D{"¿scope incluye<br>openid?"}
    B -->|"SAMLResponse (POST)"| E["Rama SAML"]
    B -->|"Cookie opaca"| F["Rama sesión"]
    B -->|"clientDataJSON · rawId"| G["Rama WebAuthn"]
    D -->|"Sí"| D1["OIDC: hay id_token<br>→ también rama JWT"]
    D -->|"No"| D2["OAuth a secas:<br>sospecha de confusión<br>de audiencia"]
    C --> C1{"¿Verifica<br>la firma?"}
    C1 -->|"No / alg:none"| W["Forjar claims"]
    C1 -->|"Sí, HS*"| C2["Buscar el secreto<br>antes de crackearlo"]
    C1 -->|"Sí, RS*/ES*"| C3["Confusión de algoritmos<br>· jwk/jku/kid · psychic"]
    C2 --> C4["¿No cae? → familia 3:<br>exp · aud · revocación"]
    C3 --> C4
    E --> E1["1 · Assertions múltiples (30 s)"]
    E1 --> E2["2 · Exclusión / matriz de firma"]
    E2 --> E3["3 · Las 8 variantes de XSW"]
    E3 --> E4["4 · C14N · XXE · XSLT · void canon."]
    D1 --> D3["state · PKCE · redirect_uri · aud · nonce"]
    D2 --> D3
    G --> G1["El camino que la evita:<br>fallback · recuperación · registro sin step-up"]
    W --> R["Reporte"]
    C4 --> R
    E4 --> R
    D3 --> R
    F --> R
    G1 --> R
```

# Señales

| Lo que ves | Qué significa | Rama |
| - | - | - |
| Una cadena `eyJ…` con **dos** puntos | JWT (JWS). Cinco partes en vez de tres → **JWE** | JWT |
| `scope=openid` en la URL de autorización | <mark style="background: #FFB86CA6;">OIDC, no OAuth a secas</mark>: hay `id_token` con identidad firmada que validar | OAuth |
| `response_type=token` | Implicit grant: implementación antigua y token expuesto en el cliente. Ya es bandera | OAuth |
| `Authorization: DPoP …` en vez de `Bearer` | Token *sender-constrained*: la primera prueba es el downgrade a `Bearer` | Sesión |
| `"cnf":{"jkt":"…"}` en el access token | El token está atado a una clave concreta | Sesión |
| `Invalid redirect URI` | <mark style="background: #ADCCFFA6;">Hay allow-list: pasa a la tabla de bypasses, no abandones</mark> | OAuth |
| `Invalid state` (500 o 400) | El `state` tiene binding real. Prueba el cruce de navegadores igualmente | OAuth |
| `"email_verified": false` (o el claim ausente) | El `email` no sirve como identidad: si la app se identifica por él, registra una cuenta con el correo de la víctima | OAuth |
| `Invalid SAML Response` | La firma no cuadra con tu XML → **te dejaste una `ds:Signature`** | SAML |
| `Invalid signature` tras re-firmar con cert clonado | Correcto: el SP usa su certificado configurado. Pasa al XSW | SAML |
| `Unknown issuer` | Valida el `Issuer`: conserva el original y cambia solo la clave | SAML |
| `[-] TOKEN IS EXPIRED!` (`jwt_tool`) | El `exp` existe. Otra cosa es que el servidor lo mire: reenvíalo | JWT |
| `[+] Tampered JWT: eyJhbGciOiJIUzI1Ni…` (`rsa_sign2n`) | Ya tienes candidatos de clave pública **y** tokens HS256 listos | JWT |
| `eyJ…WTW0:rayruben1` en `hashcat --show` | Secreto HMAC recuperado: ahora eres el servidor | JWT |
| `kid` con un ARN de KMS o un UUID | Clave generada, no escrita: <mark style="background: #FF5582A6;">el crackeo no va a salir</mark> | JWT |
| Cookie de sesión **sin** prefijo `__Host-` | Cookie tossing posible desde cualquier subdominio bajo tu control | Sesión |
| Un subdominio por usuario como *feature* del producto | Es el `XSS` del caso GitPod sin necesidad de XSS | Sesión |
| Un `state` que no cambia entre dos flujos | Predecible: el atacante replica el valor | OAuth |
| Un flujo de CLI que imprime un enlace con una clave | Pregunta **quién genera** ese identificador: si el cliente, el `state` nunca fue secreto | OAuth |

> [!danger]+ Sin control, no hay oráculo
> - **Dos cuentas propias**, siempre. La mitad del sub-tema (confusión de audiencia, `aud`, assertions de otro tenant, `id` de otra credencial) exige comparar dos identidades legítimas. Sin la segunda cuenta no distingues «no es vulnerable» de «no lo has probado».
> - **Un cliente OAuth propio registrado** en el mismo authorization server, si el registro está abierto. Es lo que convierte la confusión de audiencia de teoría en prueba.
> - **Un dominio y un listener** (Collaborator o `interactsh`) para `jku`, `redirect_uri`, XXE y XSLT. Todos los vectores OOB de este sub-tema necesitan uno.
> - **El flujo completo con tu propia cuenta, capturado y anotado**, antes de tocar nada: de ahí salen el `client_id`, el `redirect_uri` legítimo, el formato exacto del `kid` y los dos JWT que necesita `rsa_sign2n`.
> - **Sospecha de tu herramienta antes que del objetivo.** Los dos falsos negativos clásicos: decodificar base64**url** con `base64 -d` (usa `-`/`_` y omite el padding), y olvidar el **punto final** en un token `alg:none`, que muchos parsers rechazan por malformado.

# 0 · Fingerprint: cinco minutos con el proxy

Antes de elegir rama, responde cuatro preguntas. <mark style="background: #ADCCFFA6;">Con eso sabes qué notas aplican y, más importante, dónde están las fronteras</mark>.

1. **¿Qué estándares hay, y cuántos a la vez?** La tabla de señales de arriba los identifica por su huella en el tráfico. Espera encontrar varios.
2. **¿Dónde está cada traducción de identidad?** El `NameID` de SAML que se convierte en un claim del JWT interno; el `sub` del `id_token` que se mapea a un usuario local; el rol que viaja en un atributo y se copia al token de sesión. Cada una es un punto donde alguien pudo decidir confiar sin verificar.
3. **¿Qué publica el objetivo sobre sí mismo?** Dos ficheros que ahorran medio engagement:

```shell-session
# OIDC: algoritmos aceptados, flujos permitidos, dónde está el JWKS
$ curl -s https://idp.htb/.well-known/openid-configuration | jq '{jwks_uri, id_token_signing_alg_values_supported, response_types_supported, grant_types_supported}'

# El JWKS real: cuántas claves, qué kid son legítimos, qué formato
$ curl -s https://idp.htb/.well-known/jwks.json | jq '.keys[] | {kid, kty, alg}'
```

<mark style="background: #FF5582A6;">El documento de descubrimiento es el mejor único punto de partida del sub-tema</mark>. En SAML, el equivalente es el metadata del SP o del IdP (`/metadata`, `/saml/metadata`, `/simplesaml/module.php/saml/sp/metadata.php`): dice qué certificado espera el SP, si exige firma y qué *bindings* acepta.

4. **¿La app usa OAuth como si fuera autenticación?** Si el login toma el `access_token` y pregunta «¿de quién es?» a una API de perfil, en vez de validar un `id_token` con `aud`, <mark style="background: #8000E1A6;">ya tienes un candidato fuerte de confusión de audiencia antes de probar nada</mark>: un `access_token` no dice para qué cliente se emitió a menos que alguien lo compruebe.

# 1 · Rama JWT

El orden importa porque cada paso descarta el siguiente.

**Paso 1 — ¿se verifica la firma?** Cambia un claim y reenvía con la firma rota. Después `alg:none` y sus variantes de caso (`None`, `NONE`, `nOnE`: el parsing del `alg` suele ser *case-insensitive* y la denylist ingenua solo filtra minúsculas). Con `ES*` y un backend Java, la **psychic signature** (`r=s=0`) es el `alg:none` de ECDSA: afecta a **Java 15–18**, fix en 17.0.3 / 18.0.1 — Oracle incluyó Java 11 en el aviso inicial por error y lo retiró. `jwt_tool -X a` cubre las cuatro variantes de `none`; `-X n` la firma nula; `-X b` el secreto en blanco; `-X p` la psychic.

**Paso 2 — si es `HS*`, busca el secreto antes de crackearlo.** El orden de rentabilidad no es obvio:

| Dónde | Cómo | Por qué |
| - | - | - |
| **Historial de Git** | `trufflehog git file://./repo --only-verified` · `git log --all -p -- .env` | <mark style="background: #FF5582A6;">La que más veces funciona</mark>: el reflejo ante «he subido un secreto» es borrarlo en el commit siguiente, lo cual no lo quita del historial. Y el repo no tiene por qué ser el del objetivo: vale el de un empleado, un fork o un *gist* |
| Bundles de JS | `grep` en el bundle | Acaba ahí cuando se comparte código cliente/servidor |
| APK/IPA | `apktool d` + `grep -ri secret` | El cliente móvil firma localmente más de lo que debería |
| Endpoints de depuración | `/actuator/env`, `/debug`, `phpinfo()`, un *stack trace* | Variables de entorno expuestas |
| Capas de contenedor | `docker history` | Los `ENV` y los `.env` copiados sobreviven en la imagen pública |
| Backups sueltos | `.env.bak`, `config.php~`, `.git/config` | Servidos por descuido |

Y solo entonces `hashcat -m 16500`, con `jwt.secrets.list` (Wallarm, secretos por defecto de frameworks y tutoriales) **antes** que `rockyou`.

**Paso 3 — si es `RS*`/`ES*`, ataca cómo se elige la clave.** Primero la confusión de algoritmos: firmar HMAC con la clave pública. Si no está publicada en el JWKS, `rsa_sign2n` la deriva del GCD sobre dos JWT del mismo emisor (captúralos repitiendo el login).

> [!warning]+ El formato del PEM decide el resultado
> Al firmar HMAC con la clave pública, un salto de línea final de más o de menos cambia el HMAC y la firma no cuela. <mark style="background: #FFB8EBA6;">Si el ataque «no funciona» pese a tener la clave correcta, prueba con y sin `\n` final, y X.509 frente a PKCS1</mark> — `rsa_sign2n` genera ambas variantes precisamente por esto. Nota de tooling: el CyberChef moderno **ya no firma JWT**; usa la release v9.0.0 local, el Encoder de jwt.io o `jwt_tool -X k`.

**Paso 4 — inyección de clave, de menos a más esfuerzo.** Es una secuencia, no un menú:

1. `jwk` inline (`-X i`). Si pasa, no hace falta nada más.
2. `jku` a tu dominio (`-X s -ju <URL>`). Comprueba si hay allow-list — y de regalo, un SSRF ciego por GET.
3. Si la hay, rómpela. Es el mismo problema que el `redirect_uri` de OAuth, porque comparar URLs es más difícil de lo que parece:

| Comprobación del servidor | Bypass |
| - | - |
| `startsWith("https://idp.htb")` | `https://idp.htb.attacker.htb/jwks.json` |
| «el host debe contener `idp.htb`» | `https://attacker.htb/?x=idp.htb` · `https://idp.htb@attacker.htb/` |
| Host exacto | Un **open redirect** en `idp.htb` que lleve a tu JWKS |
| Host exacto, sin seguir redirecciones | Cualquier endpoint de `idp.htb` que **refleje** contenido controlado: un upload, un perfil con campo libre, un error que devuelva tu input en JSON |
| Comodín `*.idp.htb` | Un subdominio tomado o un servicio de terceros alojado ahí |

<mark style="background: #8000E1A6;">No necesitas alojar el JWKS en tu dominio: necesitas que el servidor lea un JWKS que tú controlas desde una URL que él considera suya</mark>. Casi ninguna implementación comprueba el `Content-Type`, así que un endpoint que devuelva tu JSON suele bastar. Y un detalle que decide muchos intentos: <mark style="background: #FFB8EBA6;">el `kid` de tu JWKS debe coincidir con el `kid` del header de tu token</mark>, o la implementación no encontrará la clave y rechazará el token por un motivo ajeno a la allow-list, llevándote a concluir que la defensa funciona.

4. El `kid` como **sink de inyección**, que es independiente de todo lo anterior: path traversal (mejor que `/dev/null`, apuntar a un fichero estático de contenido conocido y firmar HMAC con ese contenido exacto), SQLi (`x' UNION SELECT 'mysecret`), y en casos extremos command injection.

**Paso 5 — los claims que nadie valida.** Una firma correcta no dice para quién ni hasta cuándo. La prueba de `aud` es la más barata del sub-tema y no requiere romper nada: **obtén un token de otra aplicación del mismo tenant y preséntalo aquí**. Si entra, un usuario legítimo de la aplicación menos protegida accede a la crítica, con firma válida. La de `sub` es más sutil y vive en integraciones SSO caseras: si la app identifica por `email` en vez de por `sub`, y el IdP permite cambiar el correo sin reverificarlo, cambiar el correo al de la víctima es acceso a su cuenta. Y la reutilización de secretos entre aplicaciones de la misma empresa hereda roles: el token donde eres `moderator` presentado donde eras `user`.

# 2 · Rama OAuth / OIDC

Cuatro bloques, y el primero es el que más ATO paga.

**`redirect_uri`.** Saca el legítimo completando el flujo con tu cuenta, y prueba según cómo valide: subdominio (`academy.htb.attacker.htb`), `@` como *userinfo* (`academy.htb@attacker.htb` — el clásico), query (`attacker.htb/callback?a=http://academy.htb`), fragmento, traversal en el path. <mark style="background: #FF5582A6;">El caso de Microsoft ($13.000) es el patrón a buscar siempre: validar una vez y **decodificar recursivamente** después</mark>, de modo que `…outlook.office.com%252f@example.com` pasa el chequeo y tras decodificar resuelve al host `example.com`. Y aunque la validación sea por igualdad exacta de origen, un **open redirect dentro del cliente** rompe todo igual (la cadena de Booking.com): por eso un open redirect «informational» es crítico en presencia de OAuth.

**`state`: los tres requisitos, no uno.** Auditarlo como booleano deja fuera dos tercios de los fallos.

| Requisito | Cómo se prueba | Fallo típico |
| - | - | - |
| **Presente** | ¿Está en la URL de `/authorize`? | Desactivado por configuración sin querer (`AUTH_<PROVIDER>_CHECKS` sin valor por defecto) |
| **Verificado** | Envía un `state` inventado al callback | Se genera, viaja y **no se compara nunca**: decoración que en caja negra se ve igual que uno correcto |
| **Impredecible** | ¿Cambia entre dos flujos? | Un JWT con payload fijo verifica la firma y vale para cualquiera durante una hora |
| **Ligado a la sesión** | <mark style="background: #FF5582A6;">Inicia el flujo en el navegador A, completa el callback desde el B</mark> | Se valida contra un almacén **global**: cualquier `state` que el servidor haya emitido alguna vez es válido en cualquier navegador |

La cuarta fila es la que más se incumple porque el código «parece» correcto —hay aleatoriedad, se guarda y se compara—; el problema es **dónde** se guarda. Treinta segundos y dos navegadores la resuelven.

> [!important]+ El `linkAccount` es lo que convierte un Login CSRF en ATO
> Un login CSRF parece inofensivo hasta que la aplicación **vincula** identidades. La rama peligrosa es siempre la misma: el callback recibe una identidad del proveedor, no encuentra cuenta local asociada, **detecta que hay sesión activa** y vincula esa identidad al usuario de la sesión. <mark style="background: #FF5582A6;">Si la petición la provocó el atacante, el usuario de la sesión es la víctima y la identidad es la del atacante</mark> → el atacante entra a la cuenta de la víctima con su propio login social. Al auditar, busca exactamente esa rama de *«link to current session user»* alcanzable desde el callback. El `code` caduca en 10 minutos según la RFC, así que la entrega tiene que ser inmediata.

**PKCE.** Tres pruebas, en orden, y <mark style="background: #FFB86CA6;">las dos mitades por separado</mark>: hay servidores que exigen `code_challenge` en `/authorize` pero no verifican `code_verifier` en `/token`, así que no concluyas nada tras la primera.

1. Omitir `code_challenge` en `/authorize`; si el flujo sigue, omitir `code_verifier` en `/token`.
2. Forzar `code_challenge_method=plain`, que desactiva la protección con un parámetro (`plain` existe por compatibilidad con clientes incapaces de calcular SHA-256, un caso que ya no se da).
3. Canjear el `code` con un `code_verifier` incorrecto. Debe fallar.

**Lo que rodea al flujo.** Registro de cliente malicioso + confusión de audiencia (el caso OH-Auth: un token obtenido por un cliente valía en otro que no validaba la audiencia). Mix-up si el RP soporta varios IdP y no ata el `code` al `issuer` (mitigación: el parámetro `iss` de la RFC 9207). XSS en los parámetros reflejados del formulario de autorización, que es <mark style="background: #8000E1A6;">el peor sitio posible para un XSS reflejado</mark> porque el authorization server custodia las sesiones de todos los clientes. Y los flujos de CLI o dispositivo, donde la pregunta es quién genera el identificador que correlaciona los dos extremos: si lo genera el cliente, el `state` nunca fue un secreto del servidor.

> [!warning]+ Dos matices de ejecución de la PoC
> **Ventana emergente, nunca iframe.** Los IdP modernos mandan `X-Frame-Options` o `CSP: frame-ancestors 'none'` en la pantalla de autorización, así que el flujo no se embebe. Una ventana emergente es navegación *top-level*, así que <mark style="background: #FFB8EBA6;">`SameSite=Lax` **sí** manda las cookies</mark> y el flujo se completa. Al defender, recuerda que `frame-ancestors` no cubre este vector.
>
> **El `state` protege el callback, no el clic.** El DoubleClickjacking ataca la otra mitad: lleva a la víctima a `/oauth/authorize?client_id=ATACANTE` en una ventana real y le roba el segundo clic, así que la autorización se concede de verdad, con un `state` perfectamente válido que genera el propio servidor. No lo frenan `X-Frame-Options`, `frame-ancestors` ni `SameSite`. La otra mitad de la auditoría de un authorization server es si la pantalla de consentimiento exige un gesto real o reautenticación para *scopes* sensibles.

# 3 · Rama SAML

<mark style="background: #FFB8EBA6;">La assertion pasa por el navegador del usuario de camino al SP</mark> — por tus manos. Todo lo demás se deriva de ahí. El orden va de treinta segundos a media tarde:

**1 · Assertions múltiples.** Lo más barato y se salta siempre. Añade una `<saml:Assertion>` tuya sin firmar junto a la legítima, que se conserva **intacta y válida**. Caso canónico: `CVE-2022-41912` en `github.com/crewjam/saml` < 0.4.9, *critical*. El orden depende de la implementación: prueba la inyectada **antes** y **después** de la firmada, porque unos verificadores toman la primera coincidencia y otros la última.

**2 · La matriz de la firma.** No es solo «quitarla»: es averiguar qué grado de firma acepta el SP.

| Variante | Qué revela |
| - | - |
| Sin ningún `ds:Signature` | `fail-open` puro |
| `ds:Signature` presente con `<ds:SignatureValue>` **vacío** | Comprueba la presencia del elemento, no su contenido |
| Quitar la firma de la **Response** conservando la de la Assertion (y viceversa) | <mark style="background: #FF5582A6;">Exige firma, pero no comprueba **qué** está firmado</mark> |
| `ds:Reference URI` apuntando a un `ID` inexistente | La verificación no falla cuando no encuentra lo referenciado |
| Firma válida de **otro** tenant o de una sesión anterior | Falta de atadura entre firma y contexto |
| Firma tuya con tu certificado en `ds:KeyInfo/X509Data/X509Certificate` | <mark style="background: #8000E1A6;">El SP comprueba *que la firma cuadra*, no *quién firmó*</mark> — el mismo error que `jku`/`x5c` en JWT |

El error de ejecución número uno: **dejarse una `ds:Signature`**. Puede haber varias (sobre la Response y sobre la Assertion); si queda una y no cuadra con tu XML manipulado, el SP rechaza todo y crees que no es vulnerable. Para la última fila, `SAML Raider` clona el certificado del IdP legítimo conservando CN, issuer y validez, con clave privada tuya.

**3 · Las ocho variantes de XSW.** Es fuerza bruta estructural: el éxito depende de la idiosincrasia del parser y de la lógica del SP, así que se prueban todas con `SAML Raider` y no a mano. El principio que las une: <mark style="background: #8000E1A6;">«hay una firma válida» y «los datos que estoy leyendo están firmados» son afirmaciones distintas</mark>, y toda la familia SAML vive en el espacio entre las dos. Son ocho y no nueve porque `XSW9` está en el código pero no en la interfaz, con el comentario literal de que no funciona.

**4 · Lo que no toca la firma.** Comment injection en el `NameID` (`admin<!---->@evil.com`): la canonicalización elimina el comentario antes de verificar, y el parser de la app trunca al primer text-node. Es **ortogonal al XSW**: pruébalo aunque el wrapping falle. XXE inyectando el `DOCTYPE` al principio del XML decodificado, y XSLT.

> [!warning]+ Dos trampas de diagnóstico en SAML
> **Que el SP rechace tu petición por SAML inválido no significa que no sea vulnerable.** Algunos SP solo procesan las transformaciones XSLT durante la verificación de la firma, así que el payload hay que inyectarlo en el `ds:Transform` de una `SAMLResponse` **válida** — y la conexión OOB puede llegar igual aunque la autenticación falle. Ten el listener puesto antes de concluir.
>
> **El `InResponseTo` suele estar desactivado de hecho.** Existe el flujo legítimo *IdP-initiated*, en el que no hay `AuthnRequest` previo, así que muchas implementaciones aceptan assertions sin `InResponseTo` **siempre** para no romperlo — lo que anula la protección también en el flujo iniciado por el SP. Si el SP acepta un `SAMLResponse` sin `InResponseTo` en un flujo que empezó con un `AuthnRequest`, eso es un hallazgo.

**5 · Los bypass modernos, a mano.** La *void canonicalization* de *The Fragile Lock* declara un namespace con URI **relativa** (`xmlns:ns="1"`), que `libxml2` no resuelve al canonicalizar y devuelve **cadena vacía** en vez de fallar: una firma precalculada para «cadena vacía» valida cualquier assertion. <mark style="background: #FF5582A6;">No está automatizada en `SAML Raider`</mark> — se construye sobre el XML decodificado. La hermana es la inconsistencia de parsers: atributos duplicados con distinto namespace (`ID` frente a `samlp:ID`) que el verificador de firma y la lógica de negocio resuelven distinto.

Y el bloque `<saml:Conditions>`, que es familia 3 pura: `NotBefore`/`NotOnOrAfter` (sin ellos, un `SAMLResponse` sacado de un log de hace meses sigue autenticando), `Recipient`, `Method` y, sobre todo, <mark style="background: #FF5582A6;">`Audience`</mark>. La de `Audience` es la que más compromisos serios produce en una federación grande, y el escenario es siempre el mismo: el IdP corporativo sirve a treinta aplicaciones, tienes cuenta legítima en la más descuidada, y presentas su assertion firmada en la crítica.

# 4 · Rama sesión y cookies

Cinco comprobaciones, de más a menos rentable:

1. **¿La cookie de sesión lleva el prefijo `__Host-`?** Si no, hay **cookie tossing** desde cualquier subdominio bajo tu control —y eso incluye una *feature* del producto que dé subdominios a los usuarios, no hace falta un XSS—. <mark style="background: #8000E1A6;">`SameSite` no aporta nada aquí</mark>, y es el error de triaje más habitual: un subdominio hermano es *same-site* por definición.
2. **¿Rota el identificador al autenticar?** Captura el id pre-login, autentícate, comprueba si cambió. Si no cambia, hay *session fixation*.
3. **¿El token de sesión es un JWT autofirmado?** Entonces no se puede revocar: el logout borra la cookie, pero el token que el atacante copió sigue valiendo hasta el `exp`.
4. **¿Hay `DPoP`?** La primera prueba es cambiar el esquema a `Bearer` y quitar la cabecera. <mark style="background: #FFB86CA6;">Es la que más veces da positivo</mark>, porque DPoP se añade sobre una API que ya existía y el soporte de `Bearer` se conserva «por compatibilidad» — exactamente el mismo patrón que un PKCE que el servidor no exige. Después: reenviar la misma prueba dos veces (`jti`), alterar `htu`/`htm`, firmar con otra clave que la del `cnf.jkt`, y un `iat` antiguo.
5. **Los bypasses de `SameSite`**: la ventana de ~120 s de Lax+POST, las acciones sensibles por GET (que `Lax` permite en navegación top-level), un *gadget same-site* que convierta la petición en same-site, y los subdominios hermanos.

> [!important]+ El tossing depende del parser del backend: verifícalo
> Se dice que «la cookie de ruta más específica gana». No es exacto. <mark style="background: #ADCCFFA6;">Dos cookies con el mismo nombre y distinto `Path` son entradas **distintas** del almacén y el navegador envía **las dos** en la misma cabecera `Cookie`</mark> (RFC 6265 §5.3). El orden por longitud de ruta es un **SHOULD** (§5.4) y §4.2.2 dice explícitamente que los servidores *«SHOULD NOT rely upon the serialization order»*.
>
> <mark style="background: #FF5582A6;">El ataque funciona porque el servidor hace justo lo que la RFC le prohíbe</mark>: coger la primera cookie del nombre que encuentra. Express, Flask y la mayoría se quedan con la primera; si el backend se queda con la última, el ataque se cae. En un engagement se **comprueba**, no se asume.
>
> Y el detalle que lo hace explotable de verdad (caso GitPod, `CVE-2024-21583`): no se reemplaza la sesión de la víctima, se **sombrea en dos rutas concretas** —las que intervienen en el flujo sensible—, de modo que en el resto de la aplicación la víctima sigue con su sesión, su avatar es el suyo y no nota nada.

# 5 · Rama WebAuthn y passkeys

<mark style="background: #FF5582A6;">Con passkeys desplegadas, el hallazgo de valor casi nunca es la passkey: es el camino que la evita</mark>. El phishing de credenciales no funciona —la firma incluye el `origin`/`rpId` y el navegador se niega a firmar para un dominio que no es el del registro—, así que se ataca todo lo demás, por este orden:

1. **Downgrade al factor débil.** La passkey convive casi siempre con un fallback: contraseña, OTP por SMS o email, «¿problemas para entrar?». El sistema es tan fuerte como su método de recuperación más débil, y este es con diferencia el vector principal.
2. **Recuperación de cuenta**, que vuelve a la lógica de reset clásica: token predecible, host header poisoning, enlace sin expirar.
3. **Registro de passkey sin step-up.** Si con una sesión ya robada puedes registrar **tu** passkey sin reautenticación fuerte, te otorgas acceso persistente.
4. **Validación en servidor**, el único ataque criptográfico viable. En Burp una aserción parece una masa inmanipulable de Base64, y no lo es: `clientDataJSON` es Base64URL de un **JSON en claro** y tres de los cuatro campos se modifican sin tocar la firma. Cambia `"origin"` a `https://evil.htb` dejando la firma intacta (si autentica, no verifica la firma o no valida el origin); cambia `"type"` de `webauthn.get` a `webauthn.create`; reenvía una aserción válida dos veces (anti-replay); baja el contador de firmas. Y la peor y menos intuitiva: <mark style="background: #8000E1A6;">cambiar el `id`/`rawId` por el de **otra** cuenta conservando tu firma</mark> — si el servidor localiza la clave pública por el `id` de la petición y luego verifica contra ella, la verificación siempre cuadra, y te autentica como el usuario que indiques en otro campo. Es un fallo de **atadura**, el mismo error conceptual que el certificado adjunto en SAML.
5. **El alcance del `rpId`.** Puede ser cualquier sufijo registrable del origin, así que una credencial con `rpId: "empresa.htb"` vale para **todos** los subdominios: un XSS en `blog.empresa.htb` permite invocar `navigator.credentials.get()` con ese `rpId` y obtener una aserción que `app.empresa.htb` acepta.

# 6 · Reporte

| Pieza | Por qué el triaje la pide |
| - | - |
| **Cuál de las tres familias** es el fallo | Determina la corrección: fijar la clave en el servidor · verificar lo que se lee · validar el contexto. Sin eso, el cliente parchea el síntoma |
| La **cadena completa** hasta el impacto | «`aud` no validado» no se entiende; «una cuenta de la aplicación de marketing accede al panel financiero con una firma legítima» sí |
| El **token o la assertion forjada**, y la petición que la aceptó | Es la prueba. Con la identidad de la víctima **redactada** |
| El **eslabón de baja severidad** que lo habilitó | El open redirect y el file upload «informational» son los que convirtieron una validación correcta en ATO. Repórtalos juntos, no por separado |
| La **versión** de la librería afectada | En SAML y en OIDC casi todo es CVE de librería, con rangos que no son intuitivos (GHES se parcheó en **cuatro** ramas a la vez: una instancia en 3.13.5 sigue vulnerable aunque sea «posterior a 3.12.14») |
| Corrección | Algoritmo y clave fijados en el servidor, nunca desde el token · `redirect_uri` por igualdad exacta · PKCE `S256` obligatorio en **todos** los flujos · `state` presente, impredecible y **ligado a la sesión** · validar `aud`, `iss`, `exp` y `nonce` explícitamente · `__Host-` en la cookie de sesión y rotación al login · step-up para registrar o borrar passkeys · librería SAML establecida y al día, con entidades externas deshabilitadas |

> [!danger]+ Límites de alcance
> - **El token de otra persona es el de otra persona.** Si una prueba de `aud` o de assertions múltiples te deja dentro de una cuenta ajena, para, documenta el acceso y no navegues por sus datos.
> - **Registrar un cliente OAuth** en el authorization server del cliente es crear un artefacto en su infraestructura: acuérdalo antes y retíralo al cerrar.
> - **El phishing necesita autorización explícita.** Media rama OAuth (login CSRF, robo de `code`, DoubleClickjacking) exige una víctima que haga clic. Contra cuentas de prueba tuyas siempre; contra personas reales, solo con el alcance firmado.
> - **No reportes lo que no se puede demostrar.** «El autenticador podría estar comprometido» no es auditable desde una prueba web y resta credibilidad al resto del informe.
> - **Los secretos que encuentres en un repositorio público son datos reales**: no los pegues en el informe, referencia el commit.

# Criterio de abandono

- <mark style="background: #FF5582A6;">Varias pasadas con `rockyou`, `jwt.secrets.list` y reglas sin un acierto, y el `kid` apunta a un KMS o el emisor es un IdP comercial</mark> → el secreto no va a caer. No es un hash débil, es una clave criptográfica. El vector deja de ser la clave y pasa a ser **cómo se verifica** y, más prosaico, **la familia 3**: `exp`, `aud`, revocación rota.
- <mark style="background: #FF5582A6;">La confusión de algoritmos falla con la clave pública correcta</mark> → antes de descartarla, agota las variantes de PEM. Solo entonces pasa a `jwk`/`jku`/`kid`.
- <mark style="background: #FF5582A6;">El SP devuelve `Invalid signature` con un certificado clonado</mark> → esa es la respuesta correcta de un SP bien configurado. No insistas por ahí: XSW, y si las ocho fallan, C14N y los bypass de *The Fragile Lock*.
- <mark style="background: #FF5582A6;">`Invalid redirect URI` con las cinco variantes de la tabla</mark> → deja de permutar URLs y busca el gadget: un open redirect o un reflejo de contenido **dentro** del host permitido. El problema pasa a ser de recon, no de payload.
- <mark style="background: #FF5582A6;">El `state` sobrevive al cruce de navegadores y PKCE se exige en las dos mitades</mark> → el flujo está bien implementado. Sube una capa: la pantalla de consentimiento, el `linkAccount`, el fallback de recuperación.
- <mark style="background: #FF5582A6;">La passkey resiste las seis manipulaciones de la aserción</mark> → está bien implementada y ahí se acaba. El hallazgo está en el fallback, no en la criptografía.
- <mark style="background: #FF5582A6;">Una rama entera no da nada</mark> → vuelve al paso 0 y mira las **fronteras** entre capas, que es lo que no se prueba: el `NameID` que se convierte en claim, el rol que se copia del atributo al token interno, el `sub` que se mapea a un usuario local.

> [!info]+ Notas que sostienen cada paso
> [[00 - Introducción a los mecanismos de autenticación|00 · fingerprint y convivencia de capas]] · [[01 - Introducción a JWT|01 · estructura y claims]] · [[02 - Ataques a la verificación de firma JWT|02 · `alg:none` y psychic]] · [[03 - Ataque al secreto de firma JWT|03 · dónde está el secreto y cuándo rendirse]] · [[04 - Confusión de algoritmos JWT|04 · confusión de algoritmos]] · [[05 - Más ataques JWT - jku, kid y x5c|05 · `jku`/`kid` y romper la allow-list]] · [[06 - Herramientas JWT y prevención|06 · `jwt_tool` y los claims sin validar]] · [[07 - Introducción a OAuth 2.0|07 · el flujo y PKCE a fondo]] · [[08 - Robo de tokens de acceso OAuth|08 · `redirect_uri`]] · [[09 - Protección CSRF deficiente en OAuth|09 · los tres requisitos del `state`]] · [[10 - Vulnerabilidades adicionales y prevención OAuth|10 · cadenas y confusión de audiencia]] · [[11 - Introducción a SAML|11 · la assertion y sus `Conditions`]] · [[12 - Ataque de exclusión de firma SAML|12 · matriz de firma y certificado adjunto]] · [[13 - Ataque de envoltura de firma XML (XSW)|13 · XSW]] · [[14 - Vulnerabilidades adicionales y herramientas SAML|14 · C14N, XXE, XSLT y SAML Raider]] · [[15 - OpenID Connect (OIDC) - de OAuth a la identidad federada|15 · el `id_token`]] · [[16 - Ataques a OpenID Connect y OAuth moderno|16 · mix-up y OAuth 2.1]] · [[17 - JWT avanzado - inyección de jwk, JWE y psychic signatures|17 · `jwk`, JWE y psychic]] · [[18 - Gestión de sesión y cookies modernas|18 · `__Host-`, tossing y DPoP]] · [[19 - WebAuthn, passkeys y MFA moderno|19 · passkeys y el camino que las evita]].
>
> El login «básico» —enumeración, fuerza bruta, bypass de parámetros, reset— es el otro sub-tema, con su propio procedimiento: [[14 - Playbook de autenticación]].
