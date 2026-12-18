---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Authentication
  - Tipo/Introduccion
Descripción: "Instalación de SAML Raider y qué hace exactamente cada botón de sus dos pestañas, incluidos los cuatro CVE con implementación propia"
Fecha de actualización: 2026-12-17
Nota previa:
Nota siguiente: "[[01 - Flujo de ataque con SAML Raider]]"
Area: "[[SAML Raider.base|SAML Raider]]"
---

<mark style="background: #ADCCFFA6;">SAML Raider (Compass Security) es la extensión de Burp que convierte el ataque a SAML en algo practicable</mark>. Sin ella, cada intento son cuatro pasos manuales —URL-decode, Base64-decode, editar XML, recodificar— y cualquier error de codificación se confunde con una defensa del servidor.

Versión vigente verificada: **`v2.5.2`**, publicada el **24 de febrero de 2026**. El repositorio está activo y el ritmo de releases es de varias al año.

# Instalación

Se instala desde `Extensions > BApp Store > SAML Raider`. Requiere Burp con entorno Java, que es el caso por defecto. Para compilar desde fuente:

```shell-session
$ git clone https://github.com/CompassSecurity/SAMLRaider && cd SAMLRaider
$ ./gradlew build          # produce el .jar en build/libs
```

Una vez cargada, la extensión hace tres cosas: <mark style="background: #FFB8EBA6;">resalta en el historial de proxy las peticiones que llevan SAML</mark>, añade una pestaña **SAML Raider** dentro de cada petición en Repeater y en el proxy, y añade una pestaña **SAML Raider Certificates** de primer nivel.

# La pestaña de mensaje

Es la que aparece dentro de una petición que contenga un `SAMLRequest` o `SAMLResponse`. Decodifica el parámetro —descomprimiendo si viene en *redirect binding*— y muestra el XML editable. Lo que puedes hacer desde ahí:

| Acción | Qué hace exactamente |
| - | - |
| Ver el XML | Decodifica Base64 y descomprime; al reenviar, recodifica solo |
| `SAML Message Info` | Resume emisor, algoritmo de firma, qué elementos están firmados |
| **Remove Signatures** | Elimina **todos** los elementos `ds:Signature` del documento |
| **XSW Attack** | Aplica una de las ocho variantes de envoltura de firma |
| **XXE / XSLT** | Inyecta los payloads de esas dos clases |
| **Send certificate to...** | Pasa un certificado del mensaje a la pestaña de certificados |
| Firmar | Re-firma el mensaje o las assertions con un certificado de tu almacén |

<mark style="background: #FFB86CA6;">`Remove Signatures` quita **todas** las firmas, que es justo lo que hace falta</mark>: el error de ejecución más común al hacerlo a mano es dejar una olvidada —la de la Response cuando mirabas la de la Assertion, o al revés— y que el SP rechace todo por un motivo que no tiene nada que ver con la vulnerabilidad que pruebas.

Los mensajes de confirmación que verás en la salida, y que conviene reconocer: `Message signature successful removed`, `No Signatures available to remove`, `XSW Attack applied`, `XXE content applied`, `XSLT content applied`, `Assertions successfully signed`, `Message successfully signed`.

## Los cuatro CVE con implementación propia

El detalle que distingue a la herramienta de un editor de XML, y que mucha documentación de terceros no recoge. SAML Raider lleva un fichero de implementación por cada uno:

| CVE | Qué ataque automatiza | Desde |
| - | - | - |
| [`CVE-2025-23369`](https://github.com/advisories/GHSA-jqqp-8w3h-pwg3) | Verificación de firma en GitHub Enterprise Server (*medium*) | `v2.4.0`, jun-2025 |
| [`CVE-2025-25291`](https://github.com/advisories/GHSA-4vc4-m8qh-g8jm) | Diferencial de parser de Ruby-SAML por manejo de `DOCTYPE` (**critical**) | `v2.4.0` |
| [`CVE-2025-25292`](https://github.com/advisories/GHSA-754f-8gm6-c4r2) | Diferencial de parser de Ruby-SAML por manejo de namespaces (**critical**) | `v2.4.0` |
| [`CVE-2022-41912`](https://github.com/advisories/GHSA-j2jp-wvqg-wc2g) | Assertions múltiples en `crewjam/saml` (**critical**) | `v2.5.0`, dic-2025 |

<mark style="background: #8000E1A6;">Los dos de Ruby-SAML son los que más importan hoy</mark>: afectan a `< 1.12.4` y a `>= 1.13.0, < 1.18.0`, y Ruby-SAML es la librería que sostiene el SSO de buena parte del ecosistema Rails, GitLab incluido. Que la herramienta los traiga implementados significa que probar esa familia cuesta un clic en vez de construir el XML a mano.

# La pestaña de certificados

`SAML Raider Certificates` es un almacén propio, independiente del de Burp, y es la pieza que habilita la [[12 - Ataque de exclusión de firma SAML#La variante hermana: sustituir el certificado|sustitución de certificado]].

| Función | Para qué |
| - | - |
| **Import** | Carga un certificado, con o sin cadena |
| <mark style="background: #FF5582A6;">**Clone Certificate**</mark> | Genera un certificado nuevo que **copia** los campos del original (CN, issuer, validez) pero con una clave privada que tú controlas |
| **Clone Certificate (with chain)** | Lo mismo para toda la cadena |
| **Export / Save** | Saca el certificado o la clave |

La clonación es la función central. <mark style="background: #ADCCFFA6;">Replica la apariencia del certificado del IdP legítimo y le asocia una clave privada tuya</mark>, de modo que puedes re-firmar una assertion manipulada y que el resultado parezca —y verifique— como si lo hubiera firmado el IdP, siempre que el SP cometa el error de confiar en el certificado que viaja dentro del mensaje en vez de en el que tiene configurado.

Dos mensajes que indican el resultado: `Certificate chain cloned` y `Cloned and signed by cloned`. Y uno que indica un problema de uso: <mark style="background: #FFB8EBA6;">`No private key found`</mark> aparece cuando intentas firmar con un certificado importado del que solo tienes la parte pública — hay que clonarlo primero, no importarlo y usarlo tal cual.

> [!info]+ Fuentes
> - [SAML Raider (Compass Security)](https://github.com/CompassSecurity/SAMLRaider) · [BApp Store](https://portswigger.net/bappstore/c61cfa893bb14db4b01775554f7b802e)
> - Versión y fechas verificadas contra la API de releases de GitHub el 2026-12-17. Los ficheros de implementación por CVE (`helpers/CVE_2022_41912.java`, `CVE_2025_23369.java`, `CVE_2025_25291.java`, `CVE_2025_25292.java`) y sus fechas de commit, leídos del repositorio; los textos de los mensajes de la interfaz, de `application/SamlTabController.java` y `application/CertificateTabController.java`.
