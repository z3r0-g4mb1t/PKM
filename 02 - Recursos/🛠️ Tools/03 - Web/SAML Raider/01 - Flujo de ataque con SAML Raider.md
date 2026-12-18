---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Authentication
Descripción: "El orden de ataque contra un SP, qué variante de XSW aplica según qué elemento esté firmado y cómo se distingue un fallo de la herramienta de una defensa real"
Fecha de actualización: 2026-12-17
Nota previa: "[[00 - Introducción a SAML Raider y sus pestañas]]"
Nota siguiente:
Area: "[[SAML Raider.base|SAML Raider]]"
---

Con la extensión cargada, el ataque a un *service provider* tiene un orden que va de lo barato a lo caro. <mark style="background: #ADCCFFA6;">Saltárselo cuesta tiempo: la gente empieza por el XSW, que son ocho pruebas, cuando la exclusión de firma es **una** y resuelve el caso cuando funciona</mark>.

# El orden

```text
1 · Capturar el SAMLResponse y leerlo       → SAML Message Info: ¿qué está firmado?
2 · Manipular + Remove Signatures            → ¿fail-open? Una petición.
3 · Manipular + mantener firma, cambiar nada → control: debe fallar
4 · Clonar certificado del IdP + re-firmar   → ¿confía en el KeyInfo del mensaje?
5 · XSW, la variante que corresponda         → ¿lee datos no firmados?
6 · Los cuatro CVE implementados             → un clic cada uno
7 · Condiciones de validez (Audience, InResponseTo, NotOnOrAfter)
8 · XXE y XSLT, sueltos y dentro de ds:Transform
```

El paso 3 es el que casi nadie hace y el que evita horas perdidas: <mark style="background: #FFB86CA6;">enviar el mensaje **sin modificar nada** confirma que tu ciclo de decodificar-recodificar no rompe el documento</mark>. Si esa petición también falla, el problema está en tu manipulación, no en el SP, y todo lo que pruebes después será ruido.

El paso 7 no necesita la herramienta y se olvida constantemente: está en [[11 - Introducción a SAML#Las condiciones de validez: lo que el SP debería comprobar y no comprueba|las condiciones de validez de la assertion]], y un `Audience` sin validar permite reutilizar una assertion legítima de otro SP del mismo IdP sin tocar la firma en absoluto.

# Qué variante de XSW aplicar

El dato que ahorra la mitad de los intentos y que no está en la documentación. Leído del código: <mark style="background: #FF5582A6;">**XSW1 y XSW2 operan sobre la firma de la `Response`; XSW3 a XSW8, sobre la firma de la `Assertion`**</mark>.

| Qué firma el IdP | Variantes a probar |
| - | - |
| Solo la `Response` | **XSW1, XSW2** |
| Solo la `Assertion` | **XSW3–XSW8** |
| Ambas | Las ocho, pero empezando por las de la Assertion |

Por eso el paso 1 del flujo es mirar `SAML Message Info` antes que nada: <mark style="background: #8000E1A6;">si el IdP solo firma la Assertion, probar XSW1 y XSW2 es malgastar dos peticiones garantizadas</mark>, y si solo firma la Response, lo son las seis restantes.

Las ocho son las del paper *On Breaking SAML: Be Whoever You Want to Be*. En el código existe un `applyXSW9`, pero la lista que expone la interfaz se detiene en ocho por un motivo que el propio fuente documenta: *"XSW9 was removed b/c it does not work. Code is still there if you want to have a look :)"*. Si alguna referencia te habla de nueve variantes, viene de leer el código y no la interfaz.

# El flujo de sustitución de certificado

Es el paso 4, y tiene un orden concreto porque la herramienta distingue entre importar y clonar:

1. En la pestaña del mensaje, localizar el certificado del IdP y usar **Send certificate to...** para llevarlo al almacén.
2. En `SAML Raider Certificates`, seleccionarlo y pulsar **Clone Certificate**. Esto genera uno nuevo con los mismos campos y **una clave privada tuya**.
3. Volver al mensaje, manipular el `AttributeStatement`.
4. Firmar la assertion (o el mensaje) eligiendo el certificado **clonado**.
5. Reenviar.

<mark style="background: #FFB8EBA6;">El error típico es importar el certificado del IdP y tratar de firmar con él</mark>: la herramienta responde `No private key found`, porque de un certificado público no sale una firma. Hay que clonar, no importar.

## Cómo se lee el resultado

| Respuesta | Diagnóstico |
| - | - |
| Autentica como el usuario manipulado | <mark style="background: #FF5582A6;">El SP confía en el certificado adjunto al mensaje: crítico</mark> |
| `Invalid signature` | El SP usa su certificado configurado. Correcto; pasa al XSW |
| Error de `Issuer` o de federación desconocida | Valida el emisor; prueba conservando el `Issuer` original |
| Acepta pero no cambia de usuario | La firma cuela pero el SP toma la identidad de otro sitio: revisa `NameID` frente a `AttributeStatement` |

La última fila es más común de lo que parece y lleva a conclusiones equivocadas: hay SP que autorizan por el `NameID` del `Subject` y otros por un atributo concreto del `AttributeStatement`. <mark style="background: #8000E1A6;">Si manipulas solo uno de los dos, el ataque "funciona" sin que cambie nada visible</mark>. Modifica ambos de forma coherente y compara.

# Distinguir un fallo tuyo de una defensa

Cuatro causas que producen un rechazo sin que el SP esté defendido:

1. **Queda una firma sin quitar.** `Remove Signatures` las quita todas, pero si editaste a mano después, puedes haber reintroducido una referencia.
2. **El ciclo de codificación.** Verificado con el paso 3 del flujo; si ese falla, nada más tiene sentido.
3. **La assertion caducó.** `NotOnOrAfter` suele ser de minutos: una respuesta capturada hace media hora se rechaza por expiración, no por tu manipulación. Hay que capturar y atacar seguido, o ajustar la marca temporal.
4. **El `ID` colisiona.** Varias variantes de XSW exigen que la assertion inyectada tenga un `ID` **distinto** del original; la herramienta le pone `_evil_assertion_ID`, pero si editas a mano y repites el `ID`, el parser puede descartar el documento entero.

> [!warning]+ Lo que la herramienta no cubre
> La ***void canonicalization*** de [*The Fragile Lock*](https://portswigger.net/research/the-fragile-lock) —declarar un namespace con URI relativa para que `libxml2` devuelva cadena vacía al canonicalizar— **no** está automatizada: se construye a mano sobre el XML decodificado. Es, hoy, el bypass de firma SAML más potente y el que menos herramientas prueban, precisamente porque no hay botón.
>
> Tampoco cubre la **lógica posterior a la autenticación**: que puedas forjar una assertion que diga `admin` no significa que el SP conceda privilegios por ese atributo. Eso se comprueba a mano contra los endpoints privilegiados.

> [!info]+ Fuentes
> - [SAML Raider (Compass Security)](https://github.com/CompassSecurity/SAMLRaider)
> - El reparto de XSW1–XSW2 sobre `Response` y XSW3–XSW8 sobre `Assertion`, el `ID` `_evil_assertion_ID` y el comentario sobre XSW9 están leídos de `src/main/java/helpers/XSWHelpers.java` en `master`; los mensajes de la interfaz, de `CertificateTabController.java`.
> - [*On Breaking SAML: Be Whoever You Want to Be* (Somorovsky et al.)](https://www.usenix.org/conference/usenixsecurity12/technical-sessions/presentation/somorovsky) · [*The Fragile Lock* (Zakhar Fedotkin, PortSwigger Research)](https://portswigger.net/research/the-fragile-lock)
