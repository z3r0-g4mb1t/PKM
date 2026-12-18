---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Authentication
  - JWT
Descripción: "Si la app sí verifica la firma, hay otra vía: conocer el secreto de firma permite calcular firmas válidas para tokens forjados"
Fecha de actualización: 2026-12-17
Nota previa: "[[02 - Ataques a la verificación de firma JWT]]"
Nota siguiente: "[[04 - Confusión de algoritmos JWT]]"
Area: "[[Authentication Avanzado.base|Authentication Avanzado]]"
---

Si la app **sí** verifica la firma, hay otra vía: <mark style="background: #ADCCFFA6;">conocer el secreto de firma permite calcular firmas válidas para tokens forjados.</mark> Funciona contra los algoritmos simétricos (`HS256/384/512`), donde la misma clave firma y verifica — y donde los desarrolladores meten secretos débiles con demasiada frecuencia.

# Por qué el secreto HMAC es atacable

`HS256` usa HMAC: una clave secreta compartida. Si esa clave es una contraseña corta, una palabra, un valor por defecto de un tutorial (`secret`, `your-256-bit-secret`, `changeme`) o una key filtrada en el repo, se **crackea offline**. A diferencia de RSA, no hay clave privada de 2048 bits que romper, solo un string que el dev eligió mal.

Confirma primero que el token es simétrico mirando el `alg` (`HS256`). Entonces el ataque es crackeo offline puro, sin tocar el servidor.

# Crackear con hashcat

El modo `16500` de `hashcat` es para JWT. Guarda el token y tíralo contra una wordlist:

```shell-session
$ echo -n 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJ1c2VyIjoiaHRiLXN0ZG50Ii...' > jwt.txt
$ hashcat -m 16500 jwt.txt rockyou.txt
$ hashcat -m 16500 jwt.txt rockyou.txt --show
eyJ...WTW0:rayruben1          ← secreto recuperado
```

<mark style="background: #FFB86CA6;">Es rapidísimo</mark>: HMAC es un hash veloz (millones de intentos/seg en GPU), así que la velocidad solo depende de la wordlist. Para secretos JWT conviene una lista especializada además de `rockyou`:

```shell-session
$ jwt_tool <JWT> -C -d jwt.secrets.list      # crackeo con jwt_tool
```

La wordlist [`jwt.secrets.list`](https://github.com/wallarm/jwt-secrets) (Wallarm) recopila secretos por defecto de frameworks y tutoriales — el primer sitio donde mirar, antes que `rockyou`.

# Dónde se encuentra el secreto sin crackear nada

Antes de lanzar `hashcat`, merece la pena buscarlo: <mark style="background: #ADCCFFA6;">un secreto HMAC es una cadena que alguien tuvo que escribir en algún sitio, y ese sitio suele ser recuperable</mark>. Por orden de rentabilidad:

| Dónde | Cómo se busca |
| - | - |
| **Historial de Git** | <mark style="background: #FF5582A6;">El secreto se commiteó una vez y se "quitó" después: el commit sigue ahí</mark>. `trufflehog`, `gitleaks`, o `git log -p -S 'JWT_SECRET'` |
| **Bundles de JavaScript** | Un secreto que el frontend nunca debería tener, pero que acaba ahí cuando se comparte código entre cliente y servidor |
| **APK / IPA descompilados** | El cliente móvil firma localmente en más apps de las que debería. `apktool d` y `grep -ri secret` |
| **Variables de entorno expuestas** | `/actuator/env` de Spring, `/debug`, `phpinfo()`, una página de error con el *stack trace* |
| **Imágenes de contenedor públicas** | `docker history` y las capas de una imagen en Docker Hub conservan los `ENV` y los ficheros `.env` copiados |
| **Backups y ficheros sueltos** | `.env.bak`, `config.php~`, `.git/config`, `web.config` servidos por descuido |

```shell-session
# El historial completo, no solo el árbol actual
$ trufflehog git file://./repo --only-verified

# Todas las revisiones de un fichero de configuración concreto
$ git log --all -p -- .env config/secrets.yml 2>/dev/null | grep -iE 'secret|jwt|key'
```

<mark style="background: #8000E1A6;">La primera fila es la que más veces funciona en bug bounty</mark>, porque el reflejo del desarrollador ante "he subido un secreto" es borrarlo en el commit siguiente, lo cual no lo elimina del historial. Y el repositorio no tiene por qué ser el del objetivo: a menudo es el de un empleado, un fork, o un *gist*.

# Cuándo rendirse (y qué reportar entonces)

Conviene saber cuándo el crackeo no va a salir, para no quemar horas. <mark style="background: #FFB8EBA6;">`HS256` con un secreto de 256 bits de un CSPRNG es, a efectos prácticos, infranqueable</mark>: no es un hash débil, es que el espacio de búsqueda es el de una clave criptográfica. Las señales de que estás en ese caso:

- Varias pasadas con `rockyou`, `jwt.secrets.list` y reglas de mutación sin un solo acierto.
- El `kid` del header apunta a un identificador de un gestor de claves (`arn:aws:kms:...`, un UUID), lo que sugiere clave generada, no escrita.
- El emisor es un IdP comercial (Auth0, Okta, Cognito): esos usan `RS256` con claves rotadas y publicadas en el JWKS.

En ese punto el vector deja de ser la clave y pasa a ser **cómo se verifica**: la [[04 - Confusión de algoritmos JWT|confusión de algoritmos]], la [[05 - Más ataques JWT - jku, kid y x5c|inyección por `jku`/`kid`]] o, más prosaico y más frecuente, la [[10 - Ataques a tokens de sesión#Invalidar la sesión: el fallo que la fuente original no cubre|revocación rota]]. <mark style="background: #FFB86CA6;">El informe de un JWT bien firmado casi nunca dice "la firma es débil": dice que el token no caduca, no se revoca, o lleva claims que no debería</mark>.

# Forjar el token

Con el secreto en mano, eres el servidor. Manipulas el payload y firmas con la clave recuperada en [jwt.io](https://jwt.io), CyberChef o jwt_tool:

```shell-session
$ jwt_tool <JWT> -S hs256 -p 'rayruben1' -T    # edita claims y firma con el secreto
```

<mark style="background: #8000E1A6;">El resultado es un JWT con firma **válida** y `isAdmin: true`</mark> — indistinguible de uno legítimo. El servidor lo verifica correctamente y concede el acceso.

> [!important]+ La defensa es trivial pero se incumple
> Un secreto HMAC debe ser **aleatorio y largo** (≥256 bits de un CSPRNG), no una contraseña memorizable. La RFC lo exige, pero los devs copian el `secret` del ejemplo de la doc. Por eso este ataque sigue funcionando en producción. Para eliminarlo de raíz, muchas apps migran a algoritmos asimétricos (`RS256`) — que, mal configurados, abren la [[04 - Confusión de algoritmos JWT|confusión de algoritmos]].

> [!info]+ Fuentes
> - [PortSwigger — Brute-forcing secret keys](https://portswigger.net/web-security/jwt#brute-forcing-secret-keys-using-hashcat)
> - [trufflehog](https://github.com/trufflesecurity/trufflehog) · [gitleaks](https://github.com/gitleaks/gitleaks) para el historial de Git
> - [hashcat — mode 16500](https://hashcat.net/wiki/) · [jwt-secrets wordlist (Wallarm)](https://github.com/wallarm/jwt-secrets) · [jwt_tool](https://github.com/ticarpi/jwt_tool)
