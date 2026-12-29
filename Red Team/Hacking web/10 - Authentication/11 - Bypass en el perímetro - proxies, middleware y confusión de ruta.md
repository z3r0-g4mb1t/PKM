---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Authentication
Descripción: "Cuando quien autentica y quien sirve no interpretan igual la petición: ruta sin normalizar, cabeceras de confianza falsificables y los CVE que lo demuestran"
Fecha de actualización: 2026-12-29
Nota previa: "[[10 - Ataques a tokens de sesión]]"
Nota siguiente: "[[12 - Detección y telemetría en autenticación]]"
Area: "[[Authentication.base|Authentication]]"
---

Las notas anteriores atacan la autenticación **dentro** de la aplicación. Esta ataca la arquitectura: <mark style="background: #ADCCFFA6;">en casi todo despliegue moderno, quien decide si la petición está autenticada (un proxy inverso, un gateway, un middleware) **no es** quien la sirve</mark>. Y cuando los dos no interpretan la petición exactamente igual, la autenticación se evapora.

Es la clase de bypass más productiva de 2025–2026, y la que menos cubre el material formativo, que sigue centrado en el login.

> [!important]+ Una sola causa raíz, cuatro formas
> Todas las variantes de esta nota son el mismo bug: **dos componentes leen el mismo input y llegan a conclusiones distintas**. <mark style="background: #8000E1A6;">Es exactamente la clase de [[11 - CouchDB#CVE-2017-12635: dos parsers JSON, dos verdades|CVE-2017-12635]] y del [[13 - Ataque de envoltura de firma XML (XSW)|XSW de SAML]]</mark>, aplicada al enrutado en vez de al parseo de documentos. Cuando veas una arquitectura con un guardián y un ejecutor, la pregunta es siempre la misma: *¿interpretan igual?*

# 1 · Ruta sin normalizar: el guardián mira otra cosa

El proxy decide qué regla de autenticación aplicar **según la ruta**, pero reenvía la ruta **tal cual** al backend. Si el backend la normaliza y el proxy no, una variante de la ruta protegida elige una regla distinta y acaba sirviendo el mismo recurso.

```text
/admin/            → regla "requiere auth"       → 401
/./admin/          → no casa con /admin  → regla catch-all sin auth  → backend normaliza → 200
/%2e/admin/        → ídem
//admin/           → ídem (doble barra)
/x/../admin/       → ídem
/admin%2f          → ídem (barra codificada)
/admin/.           → ídem
/admin;foo/        → parámetro de ruta: Tomcat y Jetty lo descartan al enrutar
/admin/..;/admin/  → combinación de los dos anteriores
```

<mark style="background: #FF5582A6;">El caso más limpio y mejor documentado es Fabio</mark> ([`CVE-2026-104099`](https://github.com/advisories/GHSA-4hrh-34w3-5ww8), **critical**, nov-2026). El advisory explica la causa raíz con precisión quirúrgica: el proyecto **nunca** normaliza la ruta —una búsqueda de `path.Clean` en todo el repositorio devuelve cero resultados—, la selección de ruta usa `req.URL.Path` crudo, y tanto la ACL como el *basic auth* cuelgan de esa selección. Resultado: `/./admin/` no casa con la ruta protegida `/admin`, cae en el catch-all `/` que no lleva ni ACL ni auth, y se reenvía sin normalizar a un origen que sí normaliza y sirve el recurso.

El mismo advisory nombra los precedentes directos de la clase: **Traefik `CVE-2023-47106`** y **Envoy `CVE-2019-9901`**. Y Traefik volvió a caer en 2026 con [`CVE-2026-65600`](https://github.com/advisories/GHSA-cxjq-mrr5-89rv) (**critical**, ago-2026): el middleware `ReplacePathRegex` reenvía la ruta reescrita sin validarla, lo que permite atravesar la autenticación del gateway. Afecta a `<= 2.11.51`, `<= 3.6.22` y `3.7.0`–`3.7.6`.

## Variante: confusión de fragmento

Una vuelta de tuerca sobre lo mismo. En OAuth2 Proxy ([`CVE-2026-41059`](https://github.com/advisories/GHSA-pxq7-h93f-9jrg), *high*, abr-2026, versiones `>= 7.5.0, < 7.15.2`), <mark style="background: #FFB86CA6;">meter una almohadilla —`#` o su forma codificada `%23`— en la ruta hace que el proxy case una regla de la allow-list pública mientras el backend sirve un recurso protegido</mark>.

Las condiciones exactas, según el advisory: usar `skip_auth_routes` o `skip_auth_regex`, con patrones que un sufijo controlado por el atacante pueda **ensanchar** (`^/foo/.*/bar$` acaba exponiendo `/foo/secret`), contra un backend que interprete `#` como delimitador de fragmento. Los despliegues que solo permiten rutas públicas exactas no están afectados — <mark style="background: #FFB8EBA6;">el bug no está en el proxy tanto como en la regla comodín</mark>.

# 2 · Cabeceras de confianza falsificables

El proxy —o el propio framework— decide la autenticación leyendo una cabecera que **asume** puesta por infraestructura de confianza. Si el atacante puede ponerla, decide él.

| Cabecera | Quién la lee | Qué consigue |
| - | - | - |
| `x-middleware-subrequest` | Next.js | <mark style="background: #FF5582A6;">Salta el middleware entero, autenticación incluida</mark> |
| `X-Forwarded-Uri` | OAuth2 Proxy | La decisión de skip-auth se toma contra una URI inventada |
| `X-Original-URL`, `X-Rewrite-URL` | Symfony, algunos ingress | Reescribe la ruta que ve el framework tras el filtro del proxy |
| `X-Forwarded-For`, `X-Real-IP` | Allow-lists por IP | Aparentar venir de `127.0.0.1` o de la red de gestión |
| `X-Forwarded-Host` | Generación de URLs absolutas | [[07 - Reset de contraseña vulnerable\|Envenenamiento del enlace de reset]] |

> [!info]+ El `middleware` es solo una de las fronteras de estos frameworks
> Este bypass ataca la capa que decide **si la petición llega**. Pero en los frameworks SSR modernos hay una segunda frontera, la que separa código de servidor de código de cliente, y se rompe de otra forma: las *Server Actions* son alcanzables por `POST` directo sin pasar por la interfaz, y los datos cruzan al navegador como *props*. Sub-tema propio en [[00 - Introducción a los frameworks SSR modernos|frameworks SSR modernos]].

## `CVE-2025-29927`: el caso que puso la clase en el mapa

[`GHSA-f82v-jwr5-mffw`](https://github.com/advisories/GHSA-f82v-jwr5-mffw), **critical**, CVSS **9.1** (`AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:H/A:N`), publicado el 2025-03-21 por Allam Rachid (*zhero;*) y Allam Yasser (*inzo_*). El texto del advisory es de una brevedad brutal:

> *"It is possible to bypass authorization checks within a Next.js application, if the authorization check occurs in middleware."*

Es decir: <mark style="background: #8000E1A6;">cualquier aplicación Next.js que ponga su control de acceso en `middleware.ts` —el patrón que la propia documentación recomienda— quedó sin control de acceso</mark> con una cabecera. Parcheado en `15.2.3`, `14.2.25`, `13.5.9` y `12.3.5`; los despliegues en Vercel estaban protegidos automáticamente, y la mitigación sin parche es impedir que la cabecera `x-middleware-subrequest` llegue desde fuera.

> [!danger]+ Está en el catálogo KEV de CISA — explotación activa confirmada
> CISA lo añadió a *Known Exploited Vulnerabilities* el **2026-12-16**, bajo la directiva [BOD 26-04](https://www.cisa.gov/news-events/directives/bod-26-04-prioritizing-security-updates-based-risk), con fecha límite de remediación el **2026-12-19**: <mark style="background: #FF5582A6;">tres días</mark>, de los más agresivos del catálogo. `knownRansomwareCampaignUse` figura como *Unknown*.
>
> Dos consecuencias operativas. En **reporting**, deja de ser un hallazgo teórico: la severidad se argumenta con explotación confirmada en la vida real, no solo con el CVSS. Y en un engagement contra una entidad federal estadounidense, la ventana de parcheo obligatoria ya venció — encontrarlo abierto es además un incumplimiento, lo que sube la prioridad de la remediación en el informe.

La prueba, en una petición:

```http
GET /admin/dashboard HTTP/1.1
Host: target.htb
x-middleware-subrequest: middleware
```

## `CVE-2026-154809`: el mismo guardián, roto por un parámetro duplicado

[`GHSA-v3w4-h9c5-whmh`](https://github.com/vercel/next.js/security/advisories/GHSA-v3w4-h9c5-whmh), **medium**, CVSS 4.0 de **6.9** (`CVSS:4.0/AV:N/AC:L/AT:N/PR:N/UI:N/VC:L/VI:N/VA:N/SC:N/SI:N/SA:N`), publicado el 2026-12-15. Afecta a `>= 16.0.0, <= 16.5.1` (parche **16.5.2**) y a `>= 15.5.0, <= 15.5.29` (parche **15.5.31**).

Dieciocho meses después de `CVE-2025-29927`, la misma capa cae por otra vía — y esta vez no por una cabecera interna, sino por **HTTP Parameter Pollution**. El advisory lo describe así: una aplicación que aplica autorización en el `proxy` mediante **matchers condicionales por query** queda sin ella ante peticiones que *"repeat the same query parameter with different values"*.

<mark style="background: #ADCCFFA6;">La precondición exacta es una discrepancia de precedencia</mark>: hace falta un matcher con condiciones de query **y** un destino que lea un valor **distinto** del parámetro repetido que el que evaluó el matcher. El guardián comprueba una ocurrencia; el destino usa otra.

```http
GET /admin?role=user&role=admin HTTP/1.1
Host: target.htb
```

Es la misma primitiva de precedencia de duplicados que alimenta el [[04 - Técnicas avanzadas de Cache Poisoning|cache poisoning por parameter cloaking]], aplicada aquí contra la capa de autorización en vez de contra la clave de caché. <mark style="background: #FF5582A6;">Si el objetivo mete autorización en matchers por query, prueba siempre el parámetro duplicado en los dos órdenes</mark> — el que decide es cuál de las dos ocurrencias lee cada capa.

El advisory también marca quién **no** está afectado, y es la pista de la defensa: *"Applications that enforce authorization in the destination are not affected."*

> [!danger]+ `middleware` ya no se llama `middleware`
> La documentación oficial declara que <mark style="background: #8000E1A6;">*"the `middleware` file convention is deprecated and has been renamed to `proxy`"*</mark>. En un objetivo sobre Next.js 16 el fichero a buscar es **`proxy.ts`**, no `middleware.ts`, y los advisories ya escriben «middleware (proxy)».
>
> Más relevante para el pentest: la guía reversa el patrón que `CVE-2025-29927` rompió. Ahora dice literalmente *"Always verify authentication and authorization inside each Server Function rather than relying on Proxy alone"*, avisando de que un cambio de matcher o mover una Server Function de ruta **puede quitar la cobertura del proxy en silencio**. Y la guía de *data security* clasifica `proxy.ts` y `route.ts` como ficheros que *"have a lot of power"* y pide auditarlos aparte.
>
> Traducido a recon: <mark style="background: #FFB86CA6;">el control de acceso declarado en el perímetro es, por diseño del framework, un control que puede no cubrir todas las rutas</mark>. Enumerar qué rutas quedan fuera del matcher es tan productivo como buscar el bypass.

## `CVE-2026-76835`: el *default* que anula el parche anterior

El más instructivo de todos, porque enseña cómo una mitigación correcta se vuelve inerte por un valor por defecto. En OAuth2 Proxy ([`GHSA-vvqv-7vrf-88vh`](https://github.com/advisories/GHSA-vvqv-7vrf-88vh), **critical**, ago-2026, versiones `7.15.2`–`7.15.4`), la cadena que describe el advisory es:

1. `GetRequestURI` prefiere la cabecera `X-Forwarded-Uri` sobre la URI real **si** `CanTrustForwardedHeaders` devuelve `true`.
2. `CanTrustForwardedHeaders` concede esa confianza cuando la dirección del cliente está en el conjunto de proxies de confianza.
3. <mark style="background: #FF5582A6;">`buildTrustedProxyNetSet` recurre a `defaultTrustedProxyIPs`, que es **`0.0.0.0/0` y `::/0`**, siempre que el modo proxy inverso esté activo sin `trusted_proxy_ip` configurado</mark>.

Resultado: **todo cliente es un proxy de confianza**. La guarda que se añadió para `CVE-2026-40575` existe, pero no se activa nunca en la configuración por defecto. La lección operativa: al auditar un proxy, no basta con comprobar que la defensa está implementada — hay que comprobar con qué valores arranca.

## Variante: normalización de guion bajo

Un diferencial de **nombres de cabecera**, no de rutas. [`CVE-2025-64484`](https://github.com/advisories/GHSA-vjrc-mh2v-45x6) (*high*, nov-2025, OAuth2 Proxy `< 7.13.0`): el proxy elimina las cabeceras `X-Forwarded-*` que el cliente intente inyectar, pero **compara por nombre exacto**. Un atacante envía `X_Forwarded_For`, que el proxy no reconoce y deja pasar, y <mark style="background: #FFB86CA6;">frameworks WSGI (Django, Flask, FastAPI) y PHP normalizan el guion bajo a guion</mark>, de modo que el backend ve una cabecera `X-Forwarded-For` que viene del atacante.

El parche normaliza mayúsculas y guiones bajos antes de comparar. El patrón de prueba generaliza a cualquier arquitectura proxy + WSGI/PHP:

```http
X_Forwarded_For: 127.0.0.1
X_Forwarded_User: admin
X_Remote_User: admin
x_forwarded_for: 127.0.0.1
X-Forwarded-For : 127.0.0.1
```

# Qué probar, y dónde está el catálogo

> [!important]+ El catálogo de técnicas vive en Reconocimiento Web
> Las variantes concretas de ruta, las cabeceras de sobrescritura, las de IP de confianza, el *verb tampering* y la automatización con `nomore403` están enumeradas en [[31 - Bypass de 403 y 401]], que es la nota autoritativa del vault para esa matriz. Esta nota no la repite: aporta **de dónde sale la clase** y qué significa cada acierto.

Lo específico de la autenticación es el **orden** y la lectura de los resultados. Un endpoint que responde `401` o `403` se ataca así:

1. **Las cabeceras de confianza primero**, porque son siete peticiones, no exigen entender la arquitectura y un solo acierto es un *critical*. <mark style="background: #FF5582A6;">De la tabla de arriba, `x-middleware-subrequest` y `X-Forwarded-Uri` no aparecen en los catálogos genéricos de bypass de `403`</mark> y son las dos que corresponden a los CVE más recientes.
2. **La variante con guion bajo** (`X_Forwarded_For`) junto a la normal, siempre en la misma tanda: cuesta una petición más y cubre el diferencial de normalización del backend.
3. **Variantes de ruta** después, que son muchas más peticiones y disparan el WAF antes.
4. **Fragmento y sufijo** (`%23`, comodines ensanchables) solo si sabes que hay un proxy con allow-list de rutas, porque fuera de ese escenario no aplican.

La interpretación es lo que distingue este contexto del recon genérico: <mark style="background: #8000E1A6;">aquí el `200` no es "he alcanzado un recurso oculto", es "la autenticación de la aplicación no se aplica a esta petición"</mark>. Eso cambia tanto la severidad como lo que hay que comprobar después — si el bypass sirve para cualquier ruta protegida o solo para esa, y si el backend aplica alguna autorización propia tras el salto.


> [!tip]+ La variante que no va por la ruta: hacer que el guardián deje de mirar
> Todos los bypasses de arriba engañan al guardián sobre **qué** se está pidiendo. Hay una familia hermana que no toca la ruta: convence al proxy de que la conexión **ya no es HTTP**. Si consigues inyectar `Upgrade: websocket` y `Connection: Upgrade` en la *respuesta*, Envoy —y con él Istio— da el cambio de protocolo por bueno sin exigir el `101` que manda la RFC, deja de evaluar su `AuthorizationPolicy` y se limita a copiar bytes: <mark style="background: #FF5582A6;">a partir de ahí, cualquier petición que mandes por esa misma conexión TCP llega al backend sin autorizar</mark> (`CVE-2024-23326`). El desarrollo completo está en [[25 - De la cabecera al middleware - cache compartida y bypass de service mesh]].

# Defensa

| Medida | Qué cierra |
| - | - |
| **Normalizar la ruta antes de decidir** (`path.Clean` o equivalente), y reenviar la ruta normalizada | Bloque B entero |
| Configurar `trusted_proxy_ip` / `set_real_ip_from` **explícitamente**; nunca el default | `CVE-2026-76835` y la familia `X-Forwarded-*` |
| **Eliminar en el borde** toda cabecera de confianza que venga de fuera, comparando por nombre **normalizado** (mayúsculas y `_`→`-`) | `CVE-2025-64484`, `x-middleware-subrequest` |
| Allow-lists de rutas **exactas**, nunca con comodines entre segmentos | `CVE-2026-41059` |
| <mark style="background: #8000E1A6;">**Autorizar también en el backend**, no solo en el borde</mark> | Toda la clase |
| Pruebas de integración que envíen las variantes de la matriz contra la pila completa | Regresiones |

La última fila de la tabla es la única defensa estructural: <mark style="background: #FF5582A6;">mientras la autorización viva **solo** en el perímetro, cualquier discrepancia de interpretación la anula</mark>. El perímetro es una capa de reducción de superficie, no el control de acceso. Es el mismo principio que el [[17 - Prevención de NoSQL injection#5 · Mínimo privilegio: la capa que contiene el daño|mínimo privilegio en la base de datos]]: la capa que contiene el daño es la que está más cerca del dato.

Aplicado a una API, donde el borde es un `API gateway` que además **le cuenta al servicio quién es el usuario** por cabecera, la clase crece: a la confusión de ruta se le suma la inyección de esas cabeceras de confianza y el acceso directo al origen — [[12 - API gateways, BFF y el perímetro de la API]].

Qué rastro deja todo esto y cómo se busca del lado defensor: [[12 - Detección y telemetría en autenticación]].

> [!info]+ Fuentes
> - CVEs verificados contra la API de advisories de GitHub el 2026-12-17; las descripciones de causa raíz (incluido el `path.Clean` ausente de Fabio y la cadena `GetRequestURI` → `CanTrustForwardedHeaders` → `defaultTrustedProxyIPs` de OAuth2 Proxy) son citas de los propios advisories: [GHSA-4hrh-34w3-5ww8](https://github.com/advisories/GHSA-4hrh-34w3-5ww8) · [GHSA-vvqv-7vrf-88vh](https://github.com/advisories/GHSA-vvqv-7vrf-88vh) · [GHSA-pxq7-h93f-9jrg](https://github.com/advisories/GHSA-pxq7-h93f-9jrg) · [GHSA-vjrc-mh2v-45x6](https://github.com/advisories/GHSA-vjrc-mh2v-45x6) · [GHSA-cxjq-mrr5-89rv](https://github.com/advisories/GHSA-cxjq-mrr5-89rv) · [GHSA-f82v-jwr5-mffw](https://github.com/advisories/GHSA-f82v-jwr5-mffw)
> - [PortSwigger — Access control bypass con `X-Original-URL`](https://portswigger.net/web-security/access-control) · [`nomore403`](https://github.com/devploit/nomore403)
> - Un bypass de autorización en datasources de Grafana por doble barra circula en fuentes secundarias asociado a `CVE-2026-27880`; **esa atribución es incorrecta** (ese identificador corresponde a un fallo de memoria de OpenFeature), así que no se recoge aquí hasta verificar el identificador real.
