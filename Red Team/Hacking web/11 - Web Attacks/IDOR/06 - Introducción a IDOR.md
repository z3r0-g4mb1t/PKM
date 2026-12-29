---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - IDOR
  - Tipo/Introduccion
Descripción: "La referencia expuesta no es el bug: el bug es que falta la comprobación de propiedad, y por qué esa comprobación es estructuralmente difícil de desplegar entera"
Fecha de actualización: 2026-12-29
Nota previa: "[[05 - Herramientas para HTTP Verb Tampering]]"
Nota siguiente: "[[07 - Identificación de IDORs]]"
Area: "[[IDOR.base|IDOR]]"
---
<mark style="background: #ADCCFFA6;">Un `IDOR` (*Insecure Direct Object Reference*) es una referencia a un objeto que el cliente controla y el servidor honra sin comprobar si le pertenece</mark>. Pides `download.php?file_id=124` en lugar de tu `123` y recibes el fichero de otro.

La parte importante está en la segunda mitad de la frase. <mark style="background: #FF5582A6;">Exponer la referencia no es el bug</mark>: `/users/4815/profile` es una URL perfectamente razonable y la mitad de la web funciona así. El bug es la comprobación ausente, y entender eso cambia qué buscas: no identificadores bonitos, sino endpoints donde nadie se acordó de preguntar "¿esto es tuyo?".

> [!example]+ Caso real — Twitter Mopub API Token Theft · $5.040 · [H1 #95552](https://hackerone.com/reports/95552)
> Un endpoint de Mopub filtraba el `api_key` y el `build_secret` de cualquier cuenta, protegido solo por un `organization_id` de 24 dígitos supuestamente inadivinable… pero ese ID aparecía en URLs públicas de crash-reports (`crashes.to/…`), que Akhil Reni enumeró con un Google dork. Días después descubrió que el `build_secret` filtrado servía para **loguearse en la cuenta** → account takeover.
>
> Dos lecciones que se repiten: <mark style="background: #FFB8EBA6;">un identificador "inadivinable" solo es seguro si de verdad no se filtra en ningún sitio</mark>, y el bounty lo pagó el ATO, no la fuga del token — persigue el impacto completo antes de cerrar la investigación ([[11 - Encadenamiento de IDOR|encadenamiento]]).

# Por qué esta clase no se extingue

Un XSS se arregla escapando una salida; una SQLi, parametrizando una consulta. Son correcciones **locales**: tocas el sink y se acabó.

<mark style="background: #FFB86CA6;">El control de acceso no tiene sink</mark>. Hay que comprobar la propiedad en cada endpoint, para cada tipo de objeto, en cada operación, y una sola omisión reabre la clase entera. Un backend con 200 endpoints y 30 tipos de objeto tiene miles de sitios donde la comprobación debe existir.

```mermaid
flowchart TD
    A["Petición con uid=2"] --> B{"¿Dónde vive la<br/>comprobación de propiedad?"}
    B -->|"Dispersa: en cada handler"| C["200 sitios donde<br/>alguien pudo olvidarla"]
    B -->|"Centralizada: middleware<br/>o la propia consulta"| D["Un sitio.<br/>Difícil de saltarse"]
    C --> E[("IDOR en el endpoint<br/>que nadie revisó")]
    D --> F["WHERE id=? AND owner_id=session"]
    style C fill:#ffe0e0
    style D fill:#e0ffe0
```

<mark style="background: #8000E1A6;">La corrección robusta es meter la propiedad en la propia consulta</mark> —`WHERE id = ? AND owner_id = :session_user`— porque entonces no hay un `if` que alguien pueda olvidar: un objeto ajeno simplemente no existe para esa sesión. Saber esto te dice dónde mirar en una revisión de código: cualquier consulta que filtre **solo** por el ID.

Y explica el dato de campo: OWASP reporta que <mark style="background: #FF5582A6;">el 100 % de las aplicaciones analizadas presentaba alguna forma de control de acceso roto</mark>. No es una cifra de densidad —dice que toda aplicación tenía al menos un fallo—, pero como línea de base es contundente: si auditas una aplicación y no encuentras ninguno, el problema está en tu cobertura.

# La taxonomía que importa

El material clásico trata el IDOR como una cosa única. Dos ejes lo organizan mejor, y cada celda se busca de forma distinta:

| | **Object-level**: acceder al objeto | **Function-level**: invocar la función |
| - | - | - |
| **Horizontal**: otro usuario de tu nivel | `?uid=2` devuelve el perfil ajeno → [[01 - Broken Object Level Authorization (API1)\|BOLA / API1]] | Usar una acción que existe para tu rol, sobre un objeto ajeno |
| **Vertical**: escalar de privilegio | Acceder a un objeto que solo existe para administración | Llamar a `promoteUser()` sin ser admin → [[05 - Broken Function Level Authorization (API5)\|BFLA / API5]] |

La distinción práctica: <mark style="background: #FFB8EBA6;">el object-level se busca cambiando el identificador; el function-level, cambiando el endpoint o el método</mark>. Son dos barridos distintos y mucha gente solo hace el primero.

# Impacto, ordenado por lo que paga

| Variante | Qué consigues | Severidad típica |
| - | - | - |
| Lectura de datos no sensibles | Nombres, avatares, metadatos públicos de facto | <mark style="background: #FFB8EBA6;">Suele cerrarse como informativo</mark> |
| Lectura de datos personales o de negocio | PII, facturas, mensajes, documentos | Medio–alto, y escala con el volumen |
| Escritura o borrado | Modificar o destruir objetos ajenos | Alto |
| Escritura sobre el objeto de identidad | Cambiar email, teléfono o contraseña de otro → **ATO** | <mark style="background: #FFB86CA6;">Crítico</mark> |
| Invocación de función privilegiada | Asignar roles, aprobar pagos, exportar la base | Crítico |

> [!warning]+ Qué convierte un IDOR en N/A, y cómo evitarlo
> Las tres razones por las que se cierran los informes de IDOR, y la forma de adelantarse a cada una:
> 1. **"El identificador no es adivinable"** (un UUID v4 que no se filtra). <mark style="background: #FF5582A6;">Demuestra de dónde sale el ID</mark>: una respuesta de API, un listado público, un correo, un `Referer`, un sitemap. Sin una fuente del identificador, el informe es teórico.
> 2. **"Ese dato no es sensible."** Decídelo antes de escribir: si el objeto filtrado es un nombre público, busca otro endpoint del mismo patrón que devuelva algo que importe.
> 3. **"Hace falta ser colaborador del recurso."** Comprueba si el permiso sobrevive a la revocación, o si el rol más bajo ya basta.
>
> El informe fuerte tiene siempre dos piezas: **la fuente del identificador** y **el dato concreto que leíste o cambiaste**, con las dos cuentas identificadas.

# Lo que cambió en 2025

En el [OWASP Top 10:2025](https://owasp.org/Top10/2025/A01_2025-Broken_Access_Control/), **Broken Access Control sigue siendo A01** y la categoría absorbió `SSRF` (antes `A10:2021`), que ahora se mapea a CWE-918 dentro de ella. Cubre 40 CWEs —el máximo permitido—, entre ellos CWE-284 (*Improper Access Control*), CWE-285 (*Improper Authorization*), CWE-862 (*Missing Authorization*) y CWE-863 (*Incorrect Authorization*).

<mark style="background: #8000E1A6;">La fusión de SSRF confirma la lectura conceptual de esta sección</mark>: un SSRF es el servidor dejando que el cliente elija a qué recurso acceder, con el recurso en la red en vez de en la base de datos. Misma raíz, mismo remedio.

Para el informe, eso tiene un efecto práctico: el CWE que eliges cambia cómo se triará. `CWE-639` (*Authorization Bypass Through User-Controlled Key*) es el específico de IDOR; `CWE-862` encaja mejor cuando **no hay ninguna** comprobación, y `CWE-863` cuando la hay pero está mal.

# Dónde vive hoy

- En APIs es **`BOLA`** ([[01 - Broken Object Level Authorization (API1)|API1:2023]]), la vulnerabilidad número uno del OWASP API Top 10. Mismo bug, otro nombre.
- En [[05 - BOLA e IDOR en GraphQL|GraphQL]] aparece al resolver nodos por `id`, y el aliasing y el batching permiten pedir cientos de objetos en una sola petición —lo que además esquiva el rate limiting—.
- El [[01 - Second-Order IDOR (whitebox)|IDOR de segundo orden]] guarda la referencia y la usa después, así que la respuesta inmediata no delata nada.
- <mark style="background: #FFB8EBA6;">Cambiar IDs secuenciales por `UUID` **no** arregla un IDOR</mark>: lo hace menos enumerable. Si el identificador se filtra —y casi siempre se filtra en algún endpoint—, sigue explotable. La defensa es la comprobación, no la opacidad del identificador.

El siguiente paso es sistematizar la búsqueda: [[07 - Identificación de IDORs]].

> [!info]+ Fuentes de referencia
> - [OWASP Top 10:2025 — A01 Broken Access Control](https://owasp.org/Top10/2025/A01_2025-Broken_Access_Control/) — los 40 CWEs, la fusión de SSRF y la cifra de prevalencia.
> - [PortSwigger — Insecure direct object references](https://portswigger.net/web-security/access-control/idor)
> - [OWASP — IDOR Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Insecure_Direct_Object_Reference_Prevention_Cheat_Sheet.html)
> - [HackerOne #95552 — Twitter Mopub](https://hackerone.com/reports/95552) (Akhil Reni) — el caso del identificador "inadivinable" filtrado.
> - HTB Academy — *Web Attacks* (módulo base, 2021)

> [!info]+ El procedimiento completo
> El procedimiento operativo —cómo se reconoce un identificador abusable y cómo se demuestra el impacto— está en [[13b - Playbook de IDOR]].
