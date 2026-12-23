---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Web-Attacks
  - Tipo/Introduccion
Descripción: "Las tres clases de fallo en que el servidor delega al cliente una decisión que debía tomar él: el método, el objeto o lo que el parser va a buscar"
Fecha de actualización: 2026-12-21
Nota previa: ""
Nota siguiente: "[[01 - Introducción a HTTP Verb Tampering]]"
Area: "[[Web Attacks.base|Web Attacks]]"
---
Verb Tampering, IDOR y XXE parecen tres temas sin relación: un método HTTP, un identificador numérico y un parser XML. Lo que los une es más profundo que la carpeta que los agrupa, y entenderlo cambia cómo los buscas.

<mark style="background: #ADCCFFA6;">En los tres casos el servidor delega al cliente una decisión que debía tomar él mismo</mark>:

| Ataque | Lo que el cliente decide | Lo que el servidor debió decidir |
| - | - | - |
| [[Verb Tampering.base\|HTTP Verb Tampering]] | Con qué **método** llega la petición | Qué autorización aplica a cada método, sin excepciones |
| [[IDOR.base\|IDOR]] | Sobre qué **objeto** se opera | Si ese objeto pertenece a esta sesión |
| [[XXE.base\|XXE]] | Qué recurso **va a buscar el parser** | Que el parser no busque nada en absoluto |

No son fallos de sanitización. No hay un `sink` al que llegue una cadena que había que escapar, y por eso <mark style="background: #FFB86CA6;">los escáneres automáticos los detectan mal</mark>: un escáner sabe reconocer `' OR 1=1` en una respuesta, pero no sabe que el documento `?id=1338` que le devuelve el servidor con un `200 OK` perfectamente normal no debería ser legible por el usuario autenticado. **Para saber que una respuesta correcta está mal hace falta saber quién eres y qué te corresponde** — y eso solo lo tiene el humano que probó la aplicación con dos cuentas.

Esa es la razón de fondo por la que esta familia es la más rentable en bug bounty: la automatización no la cubre.

# Las tres clases, en concreto

<mark style="background: #FFB8EBA6;">**HTTP Verb Tampering**</mark> explota que la autorización se aplicó a una lista de métodos en vez de a un recurso. Si una regla protege `GET` y `POST` pero el servidor responde a `HEAD`, `PUT` u `OPTIONS`, el control <mark style="background: #FFB86CA6;">se salta por completo sin tocar un solo parámetro</mark>. El clásico de `.htaccess` con `<Limit GET POST>` ha muerto en aplicaciones con routing explícito, pero la clase renació por otra vía: las cabeceras de *method override* (`X-HTTP-Method-Override`) y el spoofing por parámetro (`_method`) que Rails, Laravel y Symfony siguen soportando por compatibilidad con formularios HTML. El [[Verb Tampering.base|sub-tema completo]] arranca en [[01 - Introducción a HTTP Verb Tampering]].

<mark style="background: #FFB8EBA6;">**IDOR**</mark> (*Insecure Direct Object Reference*) es la falta de comprobación de propiedad sobre una referencia que el cliente controla: `?uid=1`, `/documents/Invoice_1.pdf`, un UUID en un cuerpo JSON. Cambias el identificador y accedes a lo ajeno. <mark style="background: #FF5582A6;">Es, con diferencia, la clase más reportada y mejor pagada del conjunto</mark>, porque la explotación es trivial, el impacto escala a fuga masiva de datos y la superficie crece con cada endpoint nuevo. En el mundo de las APIs se llama `BOLA` ([[01 - Broken Object Level Authorization (API1)|API1:2023]]) y tiene un primo de función, `BFLA`. Empieza por [[06 - Introducción a IDOR]].

<mark style="background: #FFB8EBA6;">**XXE**</mark> (*XML External Entity*) es un parser XML que resuelve entidades definidas por el atacante. El impacto va de leer ficheros locales a <mark style="background: #FFB86CA6;">`SSRF` contra la red interna, robo de credenciales y, en casos concretos, `RCE`</mark>. Leer el código fuente o la configuración convierte una caja negra en un [[Whitebox Pentesting.base|whitebox]] parcial, que es el motivo de que valga la pena perseguirlo incluso cuando "solo" lees ficheros. Empieza por [[14 - Introducción a XXE]].

# Lo que OWASP cambió en 2025 y por qué importa aquí

Hay una actualización que reordena este tema. En el [OWASP Top 10:2025](https://owasp.org/Top10/2025/A01_2025-Broken_Access_Control/), **Broken Access Control sigue siendo A01** —el riesgo número uno—, y la categoría absorbió una que antes iba aparte:

| Cambio | Consecuencia para estas notas |
| - | - |
| `A10:2021 SSRF` **se fusiona dentro de A01:2025** (CWE-918) | Un XXE que pivota a SSRF y un IDOR caen ahora en la **misma** categoría OWASP |
| La categoría cubre **40 CWEs**, el máximo permitido por categoría | Incluye CWE-284, CWE-285, CWE-862, CWE-863 y CWE-918 |
| Incidencia máxima 20,15 %, media ~3,74 % | Y OWASP reporta que **el 100 % de las aplicaciones analizadas** presentaba alguna forma de control de acceso roto |

<mark style="background: #8000E1A6;">El razonamiento de OWASP para fusionar SSRF es exactamente la tesis de esta nota</mark>: un SSRF es, en el fondo, el servidor dejando que el cliente decida a qué recurso acceder. La misma raíz que un IDOR, con el recurso en la red en vez de en la base de datos.

Sobre el 100 %: es una medida de **presencia**, no de densidad —dice que toda aplicación analizada tenía al menos un fallo de la categoría, no que el 100 % de los endpoints esté roto—. Interpretada bien, es la cifra más útil del informe para un cazador: <mark style="background: #FF5582A6;">si estás auditando una aplicación y no has encontrado ningún fallo de control de acceso, el dato de base dice que no has buscado bien</mark>.

# Cuándo buscar cada uno

Durante el [[00 - Reconocimiento web|reconocimiento]], estas señales deciden a qué sub-tema ir:

| Lo que observas | Clase a perseguir |
| - | - |
| Identificadores secuenciales o predecibles en URLs, JSON o nombres de fichero | IDOR |
| Dos roles de usuario y una interfaz que oculta botones por rol | IDOR por función (`BFLA`) |
| Un `OPTIONS` que responde con un `Allow:` generoso, o un `405` donde esperabas `403` | Verb Tampering |
| `_method` en formularios, o `X-HTTP-Method-Override` aceptado | Verb Tampering moderno |
| Cualquier `Content-Type: application/xml`, `text/xml`, `application/soap+xml` | XXE |
| Subida de `SVG`, `DOCX`, `XLSX`, `PPTX` o una importación de datos | XXE vía OOXML/SVG |
| SAML en el flujo de login | XXE y firma XML ([[11 - Introducción a SAML]]) |

> [!important]+ El requisito previo que no es opcional
> Para cazar esta familia necesitas **dos cuentas** en la aplicación —idealmente de roles distintos— y un proxy que te deje comparar sus peticiones lado a lado. Sin la segunda cuenta no puedes distinguir "el servidor me deja ver esto" de "el servidor debería dejarme ver esto", que es toda la diferencia. <mark style="background: #FF5582A6;">Pedir una segunda cuenta de prueba es la primera acción del engagement</mark>, antes de cualquier escaneo; en un programa de bug bounty, comprobar si el scope la permite.

> [!warning]+ El material original es de 2021
> Las notas parten del módulo *Web Attacks* de HTB, con más de cuatro años. He modernizado cada sub-tema, y dos matices cambian la prioridad con la que buscas:
> - **XXE es hoy menos frecuente**: `libxml2` (PHP), `DocumentBuilderFactory` con `FEATURE_SECURE_PROCESSING` (Java) y los parsers de .NET modernos <mark style="background: #FFB8EBA6;">deshabilitan las entidades externas por defecto</mark>. Sigue vivo en SOAP, SAML, OOXML, SVG y en cualquier configuración que reactive el `DTD` a mano.
> - **IDOR es más frecuente que nunca** por la explosión de APIs REST y GraphQL: cada endpoint nuevo es una comprobación de propiedad que alguien pudo olvidar.
>
> Dicho de otro modo: el reparto de esfuerzo que proponía el módulo de 2021 ya no es el correcto. Hoy, en una aplicación moderna, el tiempo se invierte en IDOR.

# Encaje con el resto del área

IDOR reaparece en [[01 - Broken Object Level Authorization (API1)|API Attacks]] como `BOLA`, en [[02 - IDOR en GraphQL|GraphQL]] y en segundo orden en [[01 - Second-Order IDOR (whitebox)|ataques de segundo orden]]. XXE comparte motor con [[00 - Inyección XSLT|XSLT injection]] y encadena de forma natural con [[00 - Introducción a los ataques server-side|SSRF]] —ahora en la misma categoría OWASP—. Verb Tampering es primo de los [[06 - Introducción a HTTP Request Smuggling|desync attacks]] (ambos explotan que dos componentes interpretan la misma petición de forma distinta) y se usa a menudo como llave para habilitar otra inyección saltándose el filtro que la bloqueaba, incluida la [[00 - Introducción a Command Injection|command injection]].

Los tres sub-temas siguen el mismo esquema: **detectar → explotar → detección y evasión → herramientas → prevenir**.

> [!info]+ Fuentes de referencia
> - [OWASP Top 10:2025 — A01 Broken Access Control](https://owasp.org/Top10/2025/A01_2025-Broken_Access_Control/) — rango, los 40 CWEs y la fusión de SSRF.
> - [OWASP — XML External Entity (XXE) Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/XML_External_Entity_Prevention_Cheat_Sheet.html)
> - [PortSwigger — Access control](https://portswigger.net/web-security/access-control) · [XXE injection](https://portswigger.net/web-security/xxe)
> - HTB Academy — *Web Attacks* (módulo base de estas notas, 2021)
