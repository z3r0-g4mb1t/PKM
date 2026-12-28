---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - IDOR
Descripción: "El mapa de superficie donde se esconden hoy, el método del diff entre dos cuentas, y de dónde se cosechan los UUID que hacen reportable el hallazgo"
Fecha de actualización: 2026-12-28
Nota previa: "[[06 - Introducción a IDOR]]"
Nota siguiente: "[[08 - Enumeración masiva de IDOR]]"
Area: "[[IDOR.base|IDOR]]"
---
Buscar IDOR cambiando `?uid=1` por `?uid=2` encuentra los que ya encontró todo el mundo. <mark style="background: #ADCCFFA6;">El método que funciona es el **diff entre dos cuentas**</mark>: capturar el mismo flujo con dos sesiones, comparar qué identificadores aparecen, y comprobar uno por uno si la sesión A puede operar sobre los objetos de B.

Sin dos cuentas no puedes distinguir "el servidor me deja" de "el servidor debería dejarme", así que ese es el requisito previo, no un refinamiento.

# El procedimiento

1. **Dos sesiones, el mismo recorrido.** Navega la aplicación entera como usuario A, luego igual como B, con el proxy registrando todo. Si hay roles distintos, mejor.
2. **Inventariar los identificadores.** Todo valor que identifique un objeto: query string, ruta, cuerpo JSON, cookies, cabeceras y mensajes WebSocket.
3. **Clasificar por enumerabilidad.** Secuencial, predecible (timestamp, nombre, correlativo con hueco), o aleatorio. Esto decide si el ataque es un barrido o una cosecha de identificadores.
4. **Sustituir el de B en la petición de A.** Una variable por petición.
5. **Comprobar las cuatro operaciones**, no solo la lectura: `GET`, modificación, borrado y las acciones con nombre propio (compartir, exportar, invitar).
6. **Quitar el parámetro.** Un filtro ausente a veces significa "sin filtro" → todos los registros.

<mark style="background: #FF5582A6;">El paso 6 es el más rentable por lo barato que es</mark>: `?uid_filter=1` devuelve lo tuyo, `?uid_filter=` o sin el parámetro puede devolver la tabla entera. Pruébalo en cada endpoint de listado antes de montar cualquier barrido.

# Dónde se esconden hoy

El material de 2021 mira la query string. La superficie real en 2026 es más ancha, y las filas de abajo están ordenadas por lo que rinde en bug bounty:

| Superficie | Qué buscar | Por qué se olvida |
| - | - | - |
| **Aislamiento multi-tenant** | `org_id`, `tenant_id`, `workspace_id`, `account_id` en rutas o cuerpos | La comprobación de usuario existe; la de **organización**, no. Y el impacto es cruzar clientes |
| **Endpoints de lote** | `ids=[1,2,3]`, `GET /users?ids=...`, mutaciones en array | La validación suele hacerse sobre el primer elemento, o sobre ninguno |
| **GraphQL `node(id:)`** | Resolver global por ID, aliasing, batching | Un resolver que salta la capa de autorización de los demás campos |
| **URLs pre-firmadas de S3** | `X-Amz-Signature` y el *key* del objeto | La firma autoriza **la petición**, no al usuario: si la genera por un ID que controlas, firma el objeto ajeno |
| **Generadores de informes y exportaciones** | `report_id`, rangos de fechas, `format=csv` | Código secundario, escrito una vez, nunca revisado |
| **WebSocket** | Mensajes con `id` de objeto tras el handshake | <mark style="background: #FFB86CA6;">La autorización se hace al conectar y no por mensaje</mark> |
| **Versiones viejas de la API** | `/v1/` cuando el front usa `/v2/` | La `v1` sigue viva para clientes móviles y no recibió el parche |
| **Webhooks y callbacks** | `delivery_id`, `event_id` | Autenticados por secreto compartido, sin noción de propietario |
| **Enlaces de notificación** | Tokens en correos de invitación o de compartición | Pensados como un solo uso, válidos para siempre |
| **Ficheros subidos** | Ruta predecible en el almacenamiento | El control está en la vista, no en el servidor de ficheros |

<mark style="background: #8000E1A6;">Las dos primeras filas son donde apuntaría primero en un SaaS moderno</mark>: casi todo el mundo acordó comprobar que el objeto pertenece al **usuario**, y mucha menos gente comprobó que pertenece a su **organización**. El fallo cruza clientes, que es el peor impacto posible para el negocio.

# La cosecha de identificadores: lo que hace reportable un UUID

Si el ID es un UUID v4, el barrido es inviable —y da igual, porque <mark style="background: #ADCCFFA6;">el ataque no es adivinar el identificador, es encontrar dónde la aplicación te lo regala</mark>. Es también lo que convierte un informe teórico en uno pagado.

| Fuente | Cómo se explota |
| - | - |
| Respuestas de API con más campos de los que la UI muestra | El objeto serializado completo incluye IDs de objetos relacionados |
| Listados, buscadores y autocompletados | Devuelven el ID junto al nombre |
| Funciones de compartir o invitar | Te dan el ID del objeto y a menudo el del otro usuario |
| `Referer` y URLs filtradas a terceros | Analítica, CDN, enlaces en correos |
| Logs de errores y páginas de depuración | Trazas con parámetros completos |
| Sitemaps, `robots.txt`, feeds, `.json` de estado | Identificadores publicados por diseño |
| Google dorks sobre dominios satélite | El caso de Mopub de la [[06 - Introducción a IDOR\|nota anterior]] |
| Metadatos de ficheros subidos | Un PDF o una imagen que conserva el ID en el nombre o en el EXIF |

El patrón de informe que funciona: *"como usuario A, el endpoint X me devuelve el `document_id` de un documento de B; con ese ID, el endpoint Y me devuelve su contenido"*. <mark style="background: #FF5582A6;">Dos peticiones, cero adivinación</mark>.

# Análisis del front-end

Los frameworks JavaScript cargan **todas** las llamadas en el bundle y solo invocan las que corresponden al rol. Si no eres administrador, las funciones de administración están ocultas en la UI pero <mark style="background: #FFB86CA6;">siguen descritas en el código, con su endpoint y sus parámetros</mark>:

```javascript
function changeUserPassword() {
    $.ajax({
        url: "change_password.php",
        type: "post",
        dataType: "json",
        data: { uid: user.uid, password: user.password, is_admin: is_admin },
        success: function(result) { /* ... */ }
    });
}
```

Esa función quizá no se llame nunca desde tu sesión, pero te regala el endpoint, los nombres de parámetro (`uid`, `is_admin`) y la forma exacta de replicarla. Es el camino al `function-level` de la taxonomía.

Para extraerlo a escala: `katana -jc`, `xnLinkFinder`, `getJS` y el análisis de JS de Burp. El detalle de la metodología está en [[29 - Recon de JavaScript|recon de JavaScript]].

```shell-session
$ katana -u https://target -jc -kf all -d 3 -silent | grep -iE "api|/v[0-9]/|uid|user_id|account"
```

# Referencias codificadas o hasheadas

Una referencia opaca no es una referencia protegida.

```shell-session
$ echo -n "ZmlsZV8xMjMucGRm" | base64 -d
file_123.pdf
$ echo -n "file_124.pdf" | base64
ZmlsZV8xMjQucGRm
```

Con hashes, el valor hasheado suele ser **predecible**. `download.php?filename=c81e728d9d4c2f636f067f89cc14862c` parece seguro hasta que reconoces que es `md5("2")`.

> [!important]+ Cómo atacar un hash sin ver el código
> 1. Identifica el algoritmo por longitud y charset (32 hex → MD5; 40 → SHA-1; 64 → SHA-256). `hashid` lo automatiza.
> 2. Genera candidatos de lo que podría estar hasheado: el ID numérico, el nombre de fichero, el correo, el ID + una sal corta.
> 3. Hashea tus propios objetos —cuyos valores conoces— y <mark style="background: #FF5582A6;">compara con el hash que te dio la aplicación</mark>. Si coincide, ya sabes la receta y la aplicas a objetos ajenos.
>
> El paso 3 es la clave: usas tu propia cuenta como oráculo para deducir el esquema, sin tocar datos ajenos hasta tenerlo resuelto.

Si el front-end calcula el hash, el código te lo dice directamente:

```javascript
data: { filename: CryptoJS.MD5('file_1.pdf').toString() }
```

<mark style="background: #FFB8EBA6;">Hashear o codificar la referencia no es control de acceso</mark>: es oscuridad, y la oscuridad se resuelve leyendo el bundle.

# Automatizar la comparación de roles

La forma profesional del diff entre cuentas es automatizarlo: **Autorize** y **Auth Analyzer** (extensiones de Burp) repiten cada petición que haces con la cookie de otro usuario y marcan si el control de acceso falló. Navegas una vez como administrador y la extensión comprueba, petición a petición, si el usuario raso puede hacer lo mismo. Detalle en [[13 - Herramientas para IDOR]].

Localizada la referencia, toca convertirla en impacto: [[08 - Enumeración masiva de IDOR]].

> [!example]+ Proyecto del catálogo
> El [[21 - Diferenciador de autorización multi-identidad]] automatiza esta identificación sin necesitar un OpenAPI: conduce la aplicación bajo varias identidades a la vez, siembra y rastrea los IDs de objeto que cada una crea, y replaya cruzado.

> [!info]+ Fuentes de referencia
> - [PortSwigger — Finding and exploiting IDORs](https://portswigger.net/web-security/access-control/idor)
> - [OWASP WSTG — Testing for IDOR (WSTG-ATHZ-04)](https://owasp.org/www-project-web-security-testing-guide/v42/4-Web_Application_Security_Testing/05-Authorization_Testing/04-Testing_for_Insecure_Direct_Object_References)
> - [OWASP API Security Top 10 — API1:2023 BOLA](https://owasp.org/API-Security/editions/2023/en/0xa1-broken-object-level-authorization/)
> - [HackTricks — IDOR](https://book.hacktricks.xyz/pentesting-web/idor)
> - HTB Academy — *Web Attacks* (módulo base, 2021)
