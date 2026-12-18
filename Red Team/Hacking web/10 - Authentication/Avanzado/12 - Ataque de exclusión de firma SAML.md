---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Authentication
  - SAML
Descripción: "El ataque SAML más simple y devastador cuando funciona"
Fecha de actualización: 2026-12-17
Nota previa: "[[11 - Introducción a SAML]]"
Nota siguiente: "[[13 - Ataque de envoltura de firma XML (XSW)]]"
Area: "[[Authentication Avanzado.base|Authentication Avanzado]]"
---

El ataque SAML más simple y devastador cuando funciona. <mark style="background: #ADCCFFA6;">La `signature exclusion` explota un SP que solo verifica la firma **si está presente**, y acepta la respuesta por defecto cuando no la hay.</mark> Quitas la firma, manipulas la assertion libremente y te haces pasar por quien quieras.

# El punto de partida

Tras autenticarte legítimamente, el SP te muestra tus datos, sacados de la [[11 - Introducción a SAML|assertion firmada]]. Para suplantar a `admin`, hay que cambiar el atributo de la assertion:

```xml
<saml:Attribute Name="name">
  <saml:AttributeValue xsi:type="xs:string">htb-stdnt</saml:AttributeValue>  <!-- → admin -->
</saml:Attribute>
```

Pero al editar el XML, la firma deja de cuadrar y el SP rechaza la respuesta con `Invalid SAML Response`. Editar sin más no basta.

# La exclusión

El fallo: un SP mal configurado **salta la verificación entera** si la respuesta no contiene elemento de firma. El ataque:

1. Captura el `SAMLResponse`, hazle **URL-decode** y **Base64-decode** para obtener el XML.
2. Manipula el `AttributeStatement` (`htb-stdnt` → `admin`, el `id` al del admin).
3. <mark style="background: #FF5582A6;">Elimina **todos** los elementos `ds:Signature`</mark> del XML — puede haber varios (sobre la Response y sobre la Assertion). Hay que quitarlos todos.
4. Re-codifica: **Base64** y luego **URL-encode**, y reemplaza el `SAMLResponse` en la petición.

```http
POST /acs.php HTTP/1.1
Host: academy.htb

SAMLResponse=PHNhbW...%2b&RelayState=%2Facs.php   ← sin firma, con name=admin
```

Si el SP es vulnerable, <mark style="background: #FFB86CA6;">acepta la respuesta sin firma y te autentica como `admin`.</mark>

> [!warning]+ Quita TODAS las firmas
> El error de ejecución más común: dejar una `ds:Signature` olvidada (la de la Response cuando solo mirabas la de la Assertion, o viceversa). Si queda **una** firma y no cuadra con tu XML manipulado, el SP rechaza todo. Localiza cada `ds:Signature` y elimínalo por completo, incluido su contenido.

## La matriz completa de la firma

Quitar la firma es un caso de una familia más amplia. Lo que se prueba, en orden, es **qué grado de firma acepta el SP**:

| Variante | Qué comprueba |
| - | - |
| Sin ningún `ds:Signature` | `fail-open` puro |
| `ds:Signature` presente pero `<ds:SignatureValue>` **vacío** | Verificador que comprueba la presencia del elemento, no su contenido |
| Firma sobre la **Response** eliminada, conservando la de la Assertion (y viceversa) | <mark style="background: #FF5582A6;">El SP exige firma, pero no comprueba **qué** está firmado</mark> |
| `ds:Reference URI` apuntando a un `ID` que ya no existe | Verificación que no falla cuando no encuentra lo referenciado |
| Firma válida de **otro** tenant o de una sesión anterior | Falta de atadura entre firma y contexto (`InResponseTo`, `NotOnOrAfter`, `Destination`, `Audience`) |

La tercera fila es la más instructiva y conecta con el [[13 - Ataque de envoltura de firma XML (XSW)|XSW]]: <mark style="background: #8000E1A6;">"hay una firma válida" y "los datos que estoy leyendo están firmados" son afirmaciones distintas</mark>, y toda la familia de ataques SAML vive en el espacio entre las dos.

La última fila se olvida casi siempre y no requiere tocar la firma en absoluto: si el SP no valida `Audience`, una assertion legítima emitida para **otro** service provider del mismo IdP sirve para autenticarse aquí. Es un hallazgo de alto impacto en federaciones grandes, donde el mismo IdP sirve a decenas de aplicaciones y basta con tener cuenta en la menos protegida.

# La variante hermana: sustituir el certificado

La exclusión quita la firma. Esta la **conserva, válida y verificable** — solo que firmada por ti. <mark style="background: #ADCCFFA6;">Una `SAMLResponse` puede llevar el certificado del firmante dentro de sí misma, en `<ds:KeyInfo><ds:X509Data><ds:X509Certificate>`</mark>. Si el SP verifica la firma contra **ese** certificado en vez de contra el del IdP que tiene configurado, el atacante aporta las dos cosas:

```xml
<ds:Signature>
  <ds:SignedInfo>...</ds:SignedInfo>
  <ds:SignatureValue>  <!-- firmado con MI clave privada --> </ds:SignatureValue>
  <ds:KeyInfo>
    <ds:X509Data>
      <ds:X509Certificate> <!-- MI certificado autofirmado --> </ds:X509Certificate>
    </ds:X509Data>
  </ds:KeyInfo>
</ds:Signature>
```

La firma es **matemáticamente correcta**: el SP la valida contra el certificado adjunto y concluye que todo está en orden. <mark style="background: #FF5582A6;">El fallo no es criptográfico, es de confianza: el SP comprueba *que la firma cuadra*, no *quién firmó*</mark>.

Es exactamente el mismo error que la [[05 - Más ataques JWT - jku, kid y x5c|inyección de `jku`/`x5c` en JWT]]: en ambos casos el token transporta la referencia a su propia clave de verificación, y la implementación la usa sin contrastarla con nada. <mark style="background: #8000E1A6;">Cuando un formato permite que el mensaje declare con qué clave validarlo, la implementación tiene que ignorar esa declaración</mark> — y la mitad no lo hace.

Cómo se prueba, con [[14 - Vulnerabilidades adicionales y herramientas SAML|SAML Raider]], que trae gestión de certificados precisamente para esto:

1. En la pestaña de certificados, **clonar** el certificado del IdP legítimo: conserva CN, issuer y validez, pero con una clave privada que tú controlas.
2. Manipular el `AttributeStatement` de la assertion.
3. **Re-firmar** la assertion (o la Response) con el certificado clonado, que SAML Raider incrusta en el `KeyInfo`.
4. Reenviar.

| Resultado | Diagnóstico |
| - | - |
| Autentica como `admin` | <mark style="background: #FFB86CA6;">El SP confía en el `KeyInfo` del mensaje: crítico</mark> |
| `Invalid signature` | El SP usa su certificado configurado; prueba el XSW |
| `Unknown issuer` o similar | Valida el `Issuer` pero quizá no la cadena: prueba a conservar el issuer original y cambiar solo la clave |

La fila del medio es la respuesta correcta y la que debería dar todo SP: <mark style="background: #FFB8EBA6;">el certificado del IdP se intercambia **fuera de banda** al establecer la federación</mark>, se almacena en la configuración del SP, y el `KeyInfo` del mensaje no debería influir en nada — como mucho, servir para seleccionar entre certificados ya conocidos por su huella.

# Por qué ocurre

Es un fallo de lógica `fail-open`: <mark style="background: #8000E1A6;">"verifica la firma si la hay" en vez de "exige una firma válida siempre".</mark> La ausencia de firma debería ser un rechazo inmediato, no un pase libre. La defensa es trivial de enunciar (firma **obligatoria** y válida) pero se incumple en implementaciones caseras de SAML. Cuando el SP **sí** exige firma pero su verificación es manipulable, se pasa al [[13 - Ataque de envoltura de firma XML (XSW)|signature wrapping]].

> [!info]+ Fuentes
> - [PortSwigger — SAML signature exclusion](https://portswigger.net/web-security/saml)
> - [OWASP — SAML Security Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/SAML_Security_Cheat_Sheet.html)
