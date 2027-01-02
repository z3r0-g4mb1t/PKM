---
tags:
  - Web/Red-Team
  - Web-Services
  - Pentesting/Explotacion
  - Tipo/Deteccion
Descripción: "Dónde se localiza un servicio SOAP, qué superficie XML-céntrica no ve ningún escáner y qué rastro deja el atacante en un stack sin telemetría moderna"
Fecha de actualización: 2026-12-23
Nota previa: "[[06 - El SOAP vivo de 2026 - WCF, ASMX y la traducción a REST]]"
Nota siguiente: "[[08 - Arsenal de herramientas para Web Services]]"
Area: "[[Web Services.base|Web Services]]"
---

SOAP/WSDL es tecnología *legacy*, pero <mark style="background: #FF5582A6;">legacy no es lo mismo que muerto — es "poco auditado"</mark>. REST/GraphQL/gRPC dominan lo nuevo, pero SOAP sigue moviendo flujos críticos en **banca, seguros, telecomunicaciones, gobierno, salud y ERP (SAP)** ([Levo.ai](https://www.levo.ai/resources/blogs/soap-api-security-testing)). Y ahí está la oportunidad: <mark style="background: #FFB86CA6;">la mayoría de escáneres automáticos no parsean bien SOAP</mark> (WSDL, WS-Security, canonicalización XML), así que estos endpoints quedan sin testear. Si encuentras un `?wsdl`, suele ser terreno virgen y de alto valor.

# Detectar un web service

Dónde buscar SOAP/WSDL en un objetivo:

- **Sufijos de query**: `?wsdl`, `?WSDL`, `?disco` (DISCO de .NET), `?singleWsdl` (WCF).
- **Extensiones/rutas**: `.asmx?wsdl` (ASP.NET), `.svc?wsdl` (WCF), `/axis2/services/` y `/services/listServices` (Apache Axis2).
- **Google dorking**: `inurl:?wsdl`, `filetype:wsdl` — los buscadores indexan WSDLs expuestos ([SecureLayer7](https://blog.securelayer7.net/owasp-top-10-pentesting-mitigating-soap-service-risks/)).
- **En el tráfico**: peticiones con `Content-Type: text/xml` (o `application/soap+xml`) y cabecera `SOAPAction` delatan un servicio SOAP aunque no veas el WSDL.

> [!info]+ UDDI está muerto
> El registro público UDDI (IBM/Microsoft/SAP) se **cerró en 2006**. La "fase UDDI" del material clásico es historia; como mucho, algún registro interno en grandes empresas. Trátalo como casilla a marcar, no como técnica. La enumeración real hoy es fuzzing de rutas + dorks + [[01 - WSDL - enumeración y descubrimiento|análisis del WSDL]].

# La superficie que los escáneres no ven

Lo que hace a SOAP jugoso es que su superficie es **XML-céntrica** y distinta de REST:

- <mark style="background: #ADCCFFA6;">**XXE**: el cuerpo SOAP es XML → cualquier parámetro es punto de inyección de entidades externas</mark> ([[14 - Introducción a XXE|XXE en Web Attacks]]). El vector #1. Y cuando el XML lo construye el servicio y tú solo controlas el valor de un parámetro, no puedes declarar un `DOCTYPE`: ahí la vía es [[18b - XInclude y XXE sin control del DOCTYPE\|XInclude]].
- **SOAPAction Spoofing**: bypass de autorización cuando el perímetro enruta por la cabecera y el backend ejecuta la operación del `Body` ([[03 - SOAP Action Spoofing]]).
- **XML Signature Wrapping (XSW)**: en WS-Security, la firma referencia *qué* se firma pero no *dónde* está en el árbol; se reubica el elemento firmado y se inyecta uno malicioso con el ID que la app procesa, manteniendo la firma válida → bypass de autenticación. Es el **mismo bug** que en [[13 - Ataque de envoltura de firma XML (XSW)|SAML]] (allí con diagrama, CVE-2025-23369 y SAML Raider), solo que aquí sobre WS-Security/SOAP en vez de SAML ([IBM: XSW](https://www.ibm.com/think/topics/xml-signature-wrapping)). Sigue vivo en 2026: **CVE-2026-54783** en CoreWCF (7,4 alta, junio de 2026) permite reenviar un mensaje firmado capturado y operar como la víctima **sin límite de reintentos**, y el `DetectReplays` del binding no lo para porque el atacante pone un `Timestamp` nuevo — desarrollado en [[02 - WS-Security - UsernameToken, firmas y XML Signature Wrapping]].
- **UsernameToken sin nonce/timestamp** → **replay attacks**, con el detalle de por qué el `PasswordDigest` tampoco ayuda en [[02 - WS-Security - UsernameToken, firmas y XML Signature Wrapping]].
- **Deserialización** en el serializador del framework, antes de llegar a tu código ([[06 - El SOAP vivo de 2026 - WCF, ASMX y la traducción a REST]]).

# Qué ve el defensor

La asimetría de telemetría es el argumento más fuerte del informe, y se parece a la de [[13 - gRPC - fundamentos, transporte y enumeración|gRPC]]: <mark style="background: #FF5582A6;">casi todo ocurre dentro de un `POST 200` a una única URL</mark>.

| Capa | Qué registra | Punto ciego |
| - | - | - |
| Log del servidor web | `POST /servicio.asmx` y un `200` | Todas las operaciones son la misma línea de log |
| WAF | Firmas sobre el cuerpo | Parsea mal el XML anidado y las entidades; no entiende el binario de `netTcpBinding` |
| El propio servicio | *Faults* en su log de aplicación | Solo si está configurado, y el logging del middleware legacy suele estar en `ERROR` |
| SIEM | Lo que le manden las capas anteriores | Sin una regla específica, un `POST 200` es ruido de fondo |

Los indicadores que sí delatan a un atacante, y que hay que pedir en la recomendación:

- **Ráfaga de *faults*** del mismo origen: es enumeración de operaciones o fuzzing de parámetros.
- **Discrepancia `SOAPAction` ↔ cuerpo**: cada caso es un intento de spoofing. Registrarla es la detección más barata y precisa de toda la nota.
- **`DOCTYPE` o `ENTITY` en el mensaje**: ningún cliente legítimo los manda. Una sola aparición es un intento de XXE.
- **Mensajes con `Nonce` repetido o `Created` fuera de ventana**: replay.
- **Volumen o tamaño anómalo** en el cuerpo: bombas de entidades y `system.multicall` masivos.

# Evasión

- **WAFs y XML**: muchos WAF inspeccionan mal los cuerpos XML/SOAP — payloads de XXE o inyección que bloquearían en un form pasan dentro de un `<soap:Body>`. Convertir una petición JSON a `Content-Type: text/xml` (con el [[08 - Arsenal de herramientas para Web Services|Content Type Converter de Burp]]) es una vía para colar XXE donde la app "no usaba XML".
- **Codificación del propio XML**: referencias de carácter (`&#x27;`), secciones `CDATA`, cambio de `encoding` en la declaración (`UTF-16`, `UTF-7` en parsers antiguos) y espacios dentro de las etiquetas. <mark style="background: #FFB8EBA6;">El filtro trabaja sobre la cadena y el parser entrega otra cosa</mark>; el detalle, en [[04 - Command Injection en Web Services]].
- **Mover la operación de sitio**: si la regla del WAF mira `SOAPAction`, pasa la operación por el parámetro `action` del `Content-Type` (SOAP 1.2) o por `wsa:Action` ([[03 - SOAP Action Spoofing]]).
- **Cambiar de binding**: si el `.svc` está protegido por HTTP, comprueba si el mismo servicio publica `net.tcp://`. Es el mismo código sin nada delante.
- **Rate-limit por cabecera**: como en cualquier API, cabeceras como `X-Forwarded-For`/`X-Forwarded-IP` a veces resetean el contador o pasan una allowlist mal implementada (`in_array($_SERVER['HTTP_X_FORWARDED_FOR'], $whitelist)`).
- **Fuzzing de operaciones ocultas**: el WSDL lista operaciones que la UI nunca llama (`getPatientSSN`, `admin_*`). Si falta autorización por operación, se invocan directamente — caso real documentado en salud ([SecureLayer7](https://blog.securelayer7.net/owasp-top-10-pentesting-mitigating-soap-service-risks/)).

# Qué recomendar al defensor

| Medida | Qué cierra |
| - | - |
| **Deshabilitar `DOCTYPE`** en todos los parsers XML del servicio | XXE, la clase entera y de un golpe |
| **Validar el mensaje contra el esquema** del WSDL antes de procesarlo | Cuerpos con hijos de más, tipos inesperados, spoofing |
| **Despachar por el cuerpo** y registrar la discrepancia con `SOAPAction` | Action spoofing, con detección incluida |
| **No publicar el WSDL** en producción; servirlo solo a consumidores autenticados | El mapa de operaciones internas |
| **WS-Security con firma de todo el mensaje**, nonce y ventana corta | Replay y XSW |
| **Retirar el serializador inseguro** (`NetDataContractSerializer`, `BinaryFormatter`, `ObjectInputStream` sin filtro) | RCE por deserialización |
| **Telemetría de aplicación**: operación invocada, identidad y resultado | Convierte `POST 200` en algo auditable |
| **Inventariar los servicios** y comprobar producto y versión | Los CVE del contenedor legacy |

> [!warning]+ La caza de SOAP en bug bounty
> No lo verás en scopes de startups o SaaS modernos. <mark style="background: #8000E1A6;">Aparece en programas *enterprise* de scope amplio</mark>: banca, gobierno, telecom, subdominios *legacy* de empresas adquiridas, *middleware* de back-office y *backends* de apps móviles que aún hablan SOAP. Cuando aparece suele estar mal protegido, precisamente porque el tooling automático no llega.

El procedimiento que ordena todo esto —qué se mira primero, qué rama seguir y cuándo parar— está en [[09 - Playbook de Web Services]]. El instrumental concreto, con su estado real, en [[08 - Arsenal de herramientas para Web Services]].
