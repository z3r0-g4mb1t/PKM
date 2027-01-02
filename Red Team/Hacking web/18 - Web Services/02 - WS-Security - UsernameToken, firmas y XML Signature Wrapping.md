---
tags:
  - Web/Red-Team
  - Web-Services
  - Pentesting/Explotacion
Descripción: "La autenticación que vive en la cabecera SOAP: por qué PasswordDigest no aporta seguridad real, cómo se replica un token y en qué consiste el XML Signature Wrapping"
Fecha de actualización: 2026-12-23
Nota previa: "[[01 - WSDL - enumeración y descubrimiento]]"
Nota siguiente: "[[03 - SOAP Action Spoofing]]"
Area: "[[Web Services.base|Web Services]]"
---

<mark style="background: #ADCCFFA6;">`WS-Security` (WSS) es el estándar de OASIS que lleva autenticación, firma y cifrado dentro de la cabecera del mensaje SOAP</mark>, en vez de delegarlo en el transporte. La idea es sensata —el mensaje viaja seguro aunque atraviese intermediarios y cambie de protocolo— y la implementación acumula veinte años de fallos.

Es, además, la parte del mensaje que casi nadie prueba: el pentester medio ataca el `Body` y deja el `Header` intacto.

# UsernameToken: la contraseña en la cabecera

El perfil más usado. Así viaja:

```xml
<soap:Header>
  <wsse:Security xmlns:wsse="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-secext-1.0.xsd">
    <wsse:UsernameToken>
      <wsse:Username>svc_integration</wsse:Username>
      <wsse:Password Type="...#PasswordText">S3cr3t!</wsse:Password>
      <wsse:Nonce>LKqI6G/AikKCQrN0zqZ...</wsse:Nonce>
      <wsu:Created>2026-12-23T10:15:00Z</wsu:Created>
    </wsse:UsernameToken>
  </wsse:Security>
</soap:Header>
```

El atributo `Type` decide el formato, con dos valores posibles (URIs completas bajo `http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-username-token-profile-1.0`):

| `Type` | Qué manda |
| - | - |
| <mark style="background: #FF5582A6;">`#PasswordText`</mark> | La contraseña **en claro**. Y es el valor **por defecto** |
| `#PasswordDigest` | Un resumen, calculado como se indica abajo |

## Por qué `PasswordDigest` no te salva

La fórmula, verbatim de la especificación:

```text
Password_Digest = Base64( SHA-1( nonce + created + password ) )
```

Concatena el nonce (sobre los **octetos de su valor decodificado**), el timestamp (sobre su codificación UTF-8) y la contraseña, aplica SHA-1 y codifica en Base64. Tres consecuencias:

1. **El servidor necesita la contraseña en claro** para recalcular el digest. Es decir: <mark style="background: #FFB86CA6;">la base de datos del servicio guarda contraseñas recuperables, no hashes</mark>. El "digest" empeora la postura del servidor a cambio de proteger el cable.
2. **El digest es crackeable offline**: capturado el mensaje, tienes `nonce`, `created` y el resultado. Un SHA-1 sin iteraciones ni sal real se ataca a miles de millones de intentos por segundo con `hashcat`.
3. La propia especificación lo dice sin rodeos: *"the digest offers no real additional security over use of wsse:PasswordText"*. Si está ahí, no es una defensa: es una formalidad.

Lo que de verdad protege es el transporte, y la spec lo recomienda explícitamente: *"It is RECOMMENDED that this element only be passed when a secure transport"* se esté usando o el token vaya cifrado. <mark style="background: #8000E1A6;">Un `UsernameToken` sobre HTTP en claro es credenciales en el cable</mark>, sea cual sea el `Type`.

## Replay: cuándo funciona

`Nonce` y `Created` son los dos elementos **opcionales** que la spec introduce *"to provide a countermeasure for replay attacks"*. Opcionales. Las pruebas, por orden:

1. **Reenviar el mensaje capturado tal cual.** Si el servicio no exige ambos elementos, funciona indefinidamente. La spec *recomienda* rechazar los tokens que no los traigan, y recomendar no es obligar.
2. **Reenviar con un `Created` antiguo.** La spec sugiere *"a value of five minutes can be used as a minimum"* como ventana de frescura. Si el servicio no comprueba el timestamp, un mensaje de hace meses sigue valiendo.
3. **Reenviar con el mismo `Nonce`.** La spec exige que cada mensaje use un nonce nuevo y que los usados se cacheen *"for a period at least as long as the timestamp freshness limitation period"*. Esa caché es lo primero que se omite al escalar a varios nodos: <mark style="background: #FF5582A6;">si el servicio está balanceado y la caché es local, basta con reintentar hasta caer en otro nodo</mark>.
4. **Quitar el `Nonce` y el `Created`** y mandar solo `Username` + `Password`. Si el servidor los trataba como opcionales, acabas de desactivar la protección entera.

# XML Signature y el Signature Wrapping

Cuando el mensaje va firmado (`XML Signature`, `ds:Signature` dentro de `wsse:Security`), la firma cubre unos elementos concretos, referenciados por su `Id`:

```xml
<ds:Reference URI="#TheBody">
  <ds:DigestValue>k3fR...=</ds:DigestValue>
</ds:Reference>
```

El <mark style="background: #ADCCFFA6;">**XML Signature Wrapping (XSW)**</mark> explota la distancia entre **lo que se verifica** y **lo que se procesa**. El atacante:

1. Mueve el elemento original firmado a un sitio donde el verificador lo siga encontrando por su `Id` (dentro de un `wsse:Security`, de un elemento envoltorio, de un `ds:Object`).
2. Inserta en el lugar que el **procesador de negocio** mira un elemento nuevo, con el contenido que él elige, sin firmar.
3. El verificador resuelve la referencia, encuentra el original intacto y da la firma por válida; la lógica de negocio lee el elemento falso.

```mermaid
flowchart LR
    V["Verificador de firma<br>busca por Id"] --> O["Body original<br>(firmado, intacto)"]
    P["Lógica de negocio<br>busca por posición"] --> F["Body inyectado<br>(sin firmar)"]
    O -.->|"misma firma, dos lecturas"| F
```

La familia entera de variantes —dónde esconder el original, qué envoltorios acepta cada librería, cómo se ordenan las referencias— está desarrollada en [[13 - Ataque de envoltura de firma XML (XSW)|XSW sobre SAML]], porque los ataques son los mismos: <mark style="background: #8000E1A6;">SAML es XML firmado, y WS-Security es XML firmado</mark>. Las ocho variantes clásicas de XSW se prueban igual en un `wsse:Security` que en una `saml:Assertion`.

> [!danger]+ No es historia: `CVE-2026-54783` en CoreWCF, junio de 2026
> El caso más reciente y el más didáctico, porque la causa raíz es exactamente la asimetría de arriba. **CoreWCF** es el port de WCF a .NET moderno, y su verificación de firmas *endorsing/supporting* de WS-Security resultó ser vulnerable a XSW:
>
> | Dato | Valor |
> | - | - |
> | Identificadores | `CVE-2026-54783` · `GHSA-gqv6-pwcg-87r8`, publicado el **2026-06-16** |
> | Severidad | **Alta**, 7,4 · `CVSS:3.1/AV:N/AC:H/PR:N/UI:N/S:U/C:H/I:H/A:N` |
> | CWE | `CWE-294` (bypass de autenticación por captura-reenvío) · `CWE-345` · `CWE-347` |
> | Paquete | `CoreWCF.Primitives` **1.8.0 y 1.9.0** → parcheado en **1.8.1 y 1.9.1** |
>
> El impacto, en los términos del aviso: con *"one captured signed SOAP envelope from a victim and no other privileges"*, el atacante *"can invoke arbitrary operations on the service as the victim principal for the lifetime of the captured signing key"*, y <mark style="background: #FF5582A6;">*"there is no rate limit on replays"*</mark>. Un solo mensaje capturado se convierte en control total de la identidad ajena, sin límite.
>
> **El detalle que hay que entender es por qué la defensa anti-replay no sirvió.** El aviso dice que el ajuste `DetectReplays` de los *bindings* de seguridad de transporte *"does not mitigate the issue"*, y da la razón: *"the attack does not reuse the original timestamp"*, porque *"the fresh timestamp in the `wsse:Security` header is what the replay-detection logic inspects"*. <mark style="background: #8000E1A6;">El atacante pone un `Timestamp` nuevo, la detección de replay mira ese timestamp nuevo y lo da por fresco, y la firma sigue validando contra el elemento original escondido</mark>. Es la prueba práctica de las dos recomendaciones de la sección de prevención: firmar **el `Timestamp` dentro de lo firmado** y verificar contra una **política que diga qué elementos deben estar firmados**, no solo que la firma sea válida.
>
> El único *workaround* que el propio aviso ofrece es revelador de lo poco que WS-Security se sostiene solo: *"ensure communication is protected by SSL/TLS to prevent capturing of signed SOAP envelope"*. Es decir, la mitigación de un fallo en la seguridad a nivel de mensaje es… usar seguridad a nivel de transporte.
>
> En un engagement esto se traduce en una comprobación concreta: si el objetivo corre CoreWCF, **pide la versión de `CoreWCF.Primitives`** y comprueba si es 1.8.0 o 1.9.0.

Y las dos preguntas que hay que hacerse siempre ante un mensaje firmado:

- **¿Qué cubre la firma?** Si cubre el `Body` pero no el `Header`, manipula el `Header` (`WS-Addressing`, `Timestamp`, el propio `UsernameToken`). Si cubre un elemento y no sus hermanos, inserta hermanos.
- **¿Quién elige la clave?** Si el `KeyInfo` del mensaje referencia un certificado que el atacante adjunta (`wsse:BinarySecurityToken`), y el servidor lo acepta sin validar la cadena contra un almacén de confianza, <mark style="background: #FF5582A6;">el atacante firma con su propia clave</mark>. Es el mismo fallo que el `jku`/`x5u` de [[01 - Introducción a JWT|JWT]].

# XML Encryption

Menos frecuente, pero si aparece: los ataques clásicos sobre `XML Encryption` son de oráculo de padding (CBC) y de intercambio de cifrados, y la mitigación es usar AES-GCM. En un pentest, lo rentable es comprobar si el servicio **acepta mensajes sin cifrar** cuando la política dice que deben ir cifrados: con mucha frecuencia, sí.

El orden en que se prueban las cuatro variantes de replay y las dos preguntas de la firma, en el [[09 - Playbook de Web Services|playbook]].

# Prevención

- **TLS siempre**, con verificación de certificado. WS-Security no sustituye al transporte seguro: la propia spec lo recomienda.
- **Nada de `UsernameToken` con contraseñas**: tokens de corta vida, `mTLS` o SAML/OAuth, que no exigen que el servidor custodie secretos reutilizables.
- Si hay que usarlo: **exigir** `Nonce` y `Created`, ventana de frescura corta y **caché de nonces compartida** entre todos los nodos.
- **Firmar el mensaje completo**, cabecera incluida, con el `Timestamp` dentro de lo firmado; y verificar con una política que diga **qué** elementos deben estar firmados, no solo que la firma sea válida.
- **Validar el certificado** del `KeyInfo` contra un almacén de confianza explícito; jamás confiar en el que trae el mensaje.
- **Rechazar por defecto**: si la política exige firma o cifrado, un mensaje sin ellos es un error, no un caso a procesar.

Siguiente: [[03 - SOAP Action Spoofing]], el abuso del mecanismo que decide qué operación se ejecuta.

## Fuentes

- OASIS — [WS-Security UsernameToken Profile 1.1.1 (OASIS Standard, 2012-05-18)](https://docs.oasis-open.org/wss-m/wss/v1.1.1/os/wss-UsernameTokenProfile-v1.1.1-os.html): URIs de `#PasswordText` (por defecto) y `#PasswordDigest`, la fórmula `Password_Digest = Base64( SHA-1( nonce + created + password ) )`, el carácter **opcional** de `Nonce` y `Created`, la guía de cinco minutos, la caché de nonces y la frase *"the digest offers no real additional security over use of wsse:PasswordText"*; todo verificado el 2026-12-23
- OASIS — [WS-Security Core Specification 1.1.1](https://docs.oasis-open.org/wss-m/wss/v1.1.1/os/wss-SOAPMessageSecurity-v1.1.1-os.html)
- W3C — [XML Signature Syntax and Processing](https://www.w3.org/TR/xmldsig-core/) · [XML Encryption](https://www.w3.org/TR/xmlenc-core1/)
- Somorovsky et al. — *On Breaking SAML: Be Whoever You Want to Be* (USENIX Security 2012), origen de la taxonomía de XSW
- [GHSA-gqv6-pwcg-87r8 / CVE-2026-54783](https://github.com/CoreWCF/CoreWCF/security/advisories/GHSA-gqv6-pwcg-87r8) — *"XML Signature Wrapping in WS-Security endorsing/supporting signature verification allows replay of captured signed messages"*, publicado el 2026-06-16. De ahí salen la puntuación 7,4, el vector CVSS, los tres CWE, las versiones de `CoreWCF.Primitives` y las citas sobre `DetectReplays` y el timestamp fresco. Consultado el 2026-12-23
- OWASP — [XML Security Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/XML_Security_Cheat_Sheet.html)
