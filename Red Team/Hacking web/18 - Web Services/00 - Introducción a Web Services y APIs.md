---
tags:
  - Web/Red-Team
  - Web-Services
  - Tipo/Introduccion
Descripción: "Anatomía del sobre SOAP, las diferencias de SOAP 1.1 y 1.2 que deciden cómo se despacha la operación, y qué capa del stack WS-* es atacable"
Fecha de actualización: 2026-12-23
Nota previa: ""
Nota siguiente: "[[01 - WSDL - enumeración y descubrimiento]]"
Area: "[[Web Services.base|Web Services]]"
---

<mark style="background: #ADCCFFA6;">Un *web service* es una pieza de software que expone funcionalidad a otras aplicaciones a través de la red</mark>, típicamente con XML o JSON sobre HTTP. Permite que sistemas heterogéneos —un Java sobre Linux con Oracle y un C++ sobre Windows con SQL Server— se comuniquen. Este sub-tema cubre el ataque a los *web services* clásicos (SOAP/WSDL/XML-RPC), terreno que las notas de [[00 - Introducción a las API Attacks|API Attacks]] (OWASP API Top 10, orientadas a REST/JSON) no tocan.

# Web Service vs API

No son sinónimos, aunque se solapan:

- Un *web service* **es** un tipo de API; lo contrario no siempre se cumple.
- Un *web service* **necesita red**; una API puede funcionar offline (una librería local es una API).
- Los *web services* suelen usar **SOAP** y codificar en **XML**; las APIs modernas usan REST/JSON, GraphQL o gRPC.

| Tecnología | Codificación | Transporte | Notas |
| - | - | - | - |
| **XML-RPC** | XML | HTTP | RPC simple; `<methodCall>`/`<methodResponse>`. WordPress `xmlrpc.php` ([[05 - Ataques a xmlrpc.php]]) |
| **JSON-RPC** | JSON | HTTP | `{"method":…,"params":…,"id":…}`. Muy vivo en blockchain y en extensiones de editor |
| **SOAP** | XML | HTTP, JMS, SMTP, TCP | El pesado: sobre con cabecera, cuerpo y errores. Descrito por [[01 - WSDL - enumeración y descubrimiento\|WSDL]] |
| **WS-BPEL** | XML | HTTP | SOAP con orquestación de procesos de negocio |
| **REST** | XML/JSON | HTTP | El estándar actual; sin contrato formal obligatorio |
| **gRPC** | Protobuf | HTTP/2 | Microservicios ([[13 - gRPC - fundamentos, transporte y enumeración]]) |
| **GraphQL** | JSON | HTTP | Consulta flexible ([[00 - Introducción a GraphQL\|GraphQL]]) |

# Anatomía de un mensaje SOAP

SOAP es el que más superficie ofrece. Un mensaje es un **sobre XML** con cuatro bloques:

```xml
<soap:Envelope xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/">
  <soap:Header>...</soap:Header>          <!-- opcional: WS-Security, direccionamiento, sesión -->
  <soap:Body>                             <!-- requerido: la operación y sus parámetros -->
    <m:GetQuotation xmlns:m="http://xyz.org/quotations">
      <m:QuotationsName>Microsoft</m:QuotationsName>
    </m:GetQuotation>
  </soap:Body>
</soap:Envelope>
```

- **`soap:Envelope`** (requerido) — la raíz; lo que distingue SOAP de un XML cualquiera. La spec de 1.1 exige que esté asociado al namespace `http://schemas.xmlsoap.org/soap/envelope/`.
- **`soap:Header`** (opcional) — extensibilidad. Aquí viven la autenticación ([[02 - WS-Security - UsernameToken, firmas y XML Signature Wrapping|WS-Security]]), el enrutado y las políticas: <mark style="background: #FFB86CA6;">es la mitad más interesante del mensaje y la que casi nadie prueba</mark>.
- **`soap:Body`** (requerido) — el procedimiento, sus parámetros y los datos. Aquí se inyecta.
- **`soap:Fault`** (opcional, dentro de `Body`) — los errores. Y un surtidor de información: los *faults* por defecto devuelven el **stack trace**, la versión del framework y a veces la consulta SQL completa.

<mark style="background: #FFB86CA6;">Que el cuerpo sea XML lo hace vector directo de [[14 - Introducción a XXE|XXE]]</mark> y de inyección XML: cualquier parser mal configurado que procese el `Body` es explotable.

## SOAP 1.1 frente a SOAP 1.2: dónde va la operación

La diferencia parece burocrática y decide cómo se despacha la llamada — y, por tanto, cómo se ataca. Datos verificados contra las especificaciones:

| | SOAP 1.1 (W3C Note, 2000) | SOAP 1.2 (Recomendación, 2007) |
| - | - | - |
| Namespace del sobre | `http://schemas.xmlsoap.org/soap/envelope/` | `http://www.w3.org/2003/05/soap-envelope` |
| Content-Type | `text/xml; charset="utf-8"` | `application/soap+xml` |
| Operación | <mark style="background: #FFB8EBA6;">Cabecera HTTP **`SOAPAction`**</mark>, con la URI entre comillas | Parámetro opcional **`action`** del media type |
| Estado | Nota del W3C "for discussion only" — pero es lo que está desplegado | *"SOAP Version 1.2 supercedes all previous versions of SOAP"* |

Tres consecuencias operativas:

1. **`SOAPAction` es obligatoria para el cliente, no para el servidor.** La spec de 1.1 dice que el cliente *MUST* enviarla; nada obliga al servidor a comprobar que concuerda con el cuerpo. <mark style="background: #FF5582A6;">Ese hueco es exactamente el [[03 - SOAP Action Spoofing|SOAP Action Spoofing]]</mark>.
2. **La spec invita a filtrar por ella**: dice que la cabecera *"can be used by servers such as firewalls to appropriately filter SOAP request messages"*. Un control que depende de un valor que el cliente controla y el servidor no valida es un control que se evade.
3. **En 1.2 la operación se mueve al `Content-Type`**, donde ningún WAF la busca: `Content-Type: application/soap+xml; action="http://ejemplo/AdminOp"`.

# El stack WS-*, y qué parte es atacable

Alrededor de SOAP creció una familia de especificaciones. Las que de verdad te encuentras:

| Especificación | Qué resuelve | Superficie |
| - | - | - |
| **WS-Security** | Autenticación, firma y cifrado en la cabecera | <mark style="background: #FF5582A6;">Contraseñas en claro, replay, XML Signature Wrapping</mark> → [[02 - WS-Security - UsernameToken, firmas y XML Signature Wrapping]] |
| **WS-Addressing** | Enrutado: `To`, `ReplyTo`, `FaultTo` en la cabecera | SSRF: el servidor manda la respuesta o el fault a donde digas |
| **WS-Policy** | Publica los requisitos del servicio | *Information disclosure*: dice qué autenticación acepta |
| **MTOM / SwA** | Adjuntos binarios | Superficie de subida de ficheros dentro de SOAP |
| **WS-ReliableMessaging** | Entrega garantizada y reintentos | Amplificación: un mensaje reintentado N veces |
| **WS-Trust / WS-Federation** | Tokens federados (SAML) | Toda la superficie de [[11 - Introducción a SAML\|SAML]] |

La de **WS-Addressing** merece una prueba explícita siempre que esté presente: si el `ReplyTo` o el `FaultTo` se respetan, tienes un SSRF ciego regalado por el protocolo, no por un bug.

# El mapa de ataque

```mermaid
flowchart TD
    A["Contrato<br>WSDL · DISCO · MEX"] --> B["Despacho de operación<br>SOAPAction / action"]
    A --> C["Cabecera<br>WS-Security · WS-Addressing"]
    A --> D["Cuerpo<br>parámetros"]
    B --> B1["Action spoofing"]
    C --> C1["Replay · XSW · SSRF"]
    D --> D1["XXE · SQLi · XPath<br>command injection"]
    D --> D2["Deserialización<br>del serializador del framework"]
```

Cinco superficies, y el orden importa: **primero el contrato** (sin él se trabaja a ciegas), luego el despacho, y solo después las inyecciones clásicas.

> [!info]+ ¿Sigue vivo SOAP en 2026?
> REST y GraphQL dominan lo nuevo, pero <mark style="background: #FF5582A6;">SOAP sigue muy presente en banca, seguros, telco, salud, administración pública, SAP y Exchange</mark> — justo donde hay dinero y datos sensibles. Un cazador se lo encuentra auditando integraciones internas, *middleware* y APIs antiguas de grandes organizaciones. No es lo más común, pero cuando aparece suele estar mal protegido: *legacy* no significa muerto, significa **poco auditado**. Dónde vive exactamente y cómo se reconoce cada variante, en [[06 - El SOAP vivo de 2026 - WCF, ASMX y la traducción a REST]].

El recorrido completo sobre esas cinco superficies, con sus señales y su criterio de abandono, en [[09 - Playbook de Web Services]].

El primer paso al encontrar un servicio SOAP es conseguir su contrato: [[01 - WSDL - enumeración y descubrimiento]].

## Fuentes

- W3C — [SOAP 1.1 (Note, 2000-05-08)](https://www.w3.org/TR/2000/NOTE-SOAP-20000508/): namespace del sobre, `Content-Type: text/xml`, cabecera `SOAPAction` obligatoria para el cliente y la mención explícita al filtrado por cortafuegos
- W3C — [SOAP 1.2 Part 1](https://www.w3.org/TR/soap12-part1/) (namespace `http://www.w3.org/2003/05/soap-envelope`) y [Part 2 — Adjuncts](https://www.w3.org/TR/soap12-part2/), §6.5.2: *"The media type specifies an optional action parameter, which can be used to optimize dispatch or routing"*; todo verificado el 2026-12-23
- W3C — [WS-Addressing Core](https://www.w3.org/TR/ws-addr-core/) (`ReplyTo`, `FaultTo`)
- OWASP — [Web Service Security Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Web_Service_Security_Cheat_Sheet.html) · [WSTG — Testing Web Services](https://owasp.org/www-project-web-security-testing-guide/)
- HTB Academy — *Attacking Web Applications with Ffuf* / *Web Service & API Attacks* (borrador de partida)
