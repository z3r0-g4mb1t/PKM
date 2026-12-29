---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Recon
  - Fuzzing
  - Tipo/Introduccion
  - Tipo/Playbook
Descripción: "Mapa operativo de toda la fase de recon web: qué hacer siempre y, según lo que obtengas, por dónde seguir — un árbol de decisión enlazado para usar ante un objetivo real"
Fecha de actualización: 2026-12-29
Nota previa: "[[33 - Scope, programa y gestión de datos de recon]]"
Nota siguiente: "[[35 - Telemetría del recon - qué ve el defensor]]"
Area: "[[Reconocimiento Web.base|Reconocimiento Web]]"
---

Las notas de este sub-tema explican cada técnica a fondo. Esta es la **capa que faltaba**: el mapa que dice, ante una web real, <mark style="background: #ADCCFFA6;">qué hacer **siempre** y por dónde seguir **según lo que vas obteniendo**</mark>. Tenla abierta durante un bounty o un pentest — se lee en 5 minutos. El árbol visual y **clicable** vive en el lienzo [[Mapa de decisión del recon web.canvas|Mapa de decisión del recon web]]; debajo va el mismo flujo como diagrama + checklist enlazada.

![[Mapa de decisión del recon web.canvas]]

> [!tip]+ Cómo usar el lienzo
> - **Entra por la zona 0 y elige tu tipo de scope**: cada uno entra al flujo por una zona distinta — *wildcard* → zona 1 (amplitud máxima), apex/lista de hosts o rango IP/ASN → zona 3, una sola app → zona 4.
> - La **columna izquierda (cian)** de cada zona es lo que se hace siempre, de arriba abajo; a la derecha cuelgan los **desvíos**, y la flecha dice la condición que los dispara.
> - **Colores**: amarillo = decisión · naranja = acción condicional · verde = salida o puente a otra área del vault · rojo = trampa, fuera de scope o no-hacer · morado = transversal (scope, datos, defensas, recon continuo) · sin color = **hueco** (nota pendiente).
> - Cada nodo da **técnica + herramienta + flag clave + enlace**. El comando completo y el porqué viven en la nota enlazada: el lienzo te orienta, no te sustituye la lectura.
> - A la izquierda corren los transversales: leyenda, recon continuo, **defensas (síntoma → contramedida)** y los errores que hay que descartar antes de reportar.

> [!info]+ Cómo leer este mapa
> No es una receta lineal que se ejecuta de arriba abajo una sola vez. <mark style="background: #8000E1A6;">El recon es un **embudo** —de lo ancho y barato a lo estrecho y caro— y, a la vez, un **bucle**</mark>: cada host, subdominio o parámetro nuevo reinicia las etapas sobre un objetivo más pequeño. Dos tensiones lo gobiernan todo:
> - **Pasivo vs activo**: el pasivo (preguntar a terceros) no te delata pero es incompleto; el activo (tocar el objetivo) completa el mapa a cambio de ruido y detección.
> - **Amplitud vs profundidad**: la automatización encuentra lo evidente a escala; <mark style="background: #FFB86CA6;">los bugs que pagan salen del análisis manual</mark> de lo que la automatización marcó como prometedor.

# El flujo, de un vistazo

```mermaid
flowchart TD
  S["0 · Scope y reglas"] --> T{"¿Tipo de scope?"}
  T -->|wildcard| DOM["1 · Inteligencia de dominio<br/>RDAP · ASN · DNS · AXFR / DNSSEC"]
  T -->|"apex / lista · IP / ASN"| RES
  T -->|app única| CHAR
  DOM --> EXP["2 · Expansión<br/>pasivo → brute → permutación → TLS → vhosts"]
  EXP --> TK{"¿CNAME colgante?"}
  TK -->|sí| TKO["Subdomain takeover"]
  TK -->|no| RES["3 · Resolución y propiedad<br/>dnsx → cdncheck / asnmap"]
  RES --> OWN{"¿De quién es la IP?"}
  OWN -->|tercero| NO["No tocar"]
  OWN -->|"propia / CDN"| PROBE["naabu → httpx"]
  PROBE --> MANY{"¿cientos de hosts?"}
  MANY -->|sí| SHOT["Tría visual"]
  MANY -->|no| CHAR
  SHOT --> CHAR["4 · Caracterización<br/>fingerprint · WAF · crawling · JS · histórico"]
  CHAR --> WAF{"¿CDN / WAF delante?"}
  WAF -->|sí| ORIG["Origen real"]
  WAF -->|no| DISC
  ORIG --> DISC["5 · Descubrimiento forzado<br/>dirs · params · API · vhosts"]
  DISC --> CODE{"¿Qué devuelve la ruta?"}
  CODE -->|"403 / 401"| BYP["Bypass 40x"]
  CODE -->|"429 / bloqueo"| DEF["Defensas: ritmo o huella"]
  CODE -->|"200 · 301 · 405 · 500"| SCAN
  BYP --> SCAN["6 · nuclei dirigido"]
  SCAN --> VAL["7 · Validación + PoC mínimo"]
  VAL --> EXPL["→ Reporte o explotación"]
```

# Señales

Tabla de consulta: lo que devuelve el objetivo → qué significa. <mark style="background: #ADCCFFA6;">El remedio de las de defensa está en § Cuando hay defensas; esto es el índice para no tener que leer el mapa entero</mark>.

| Lo que ves | Qué significa | A dónde va |
| - | - | - |
| Cualquier subdominio aleatorio resuelve, y al **mismo** destino | **wildcard DNS**: la expansión por fuerza bruta no vale sin filtro | autocalibra antes de creerte nada → [[21 - Filtrado de la salida de fuzzing\|21]] |
| `200` con el **mismo tamaño** para rutas inventadas | **soft-404** | `ffuf -ac`, y `-acs advanced` si el tamaño varía → [[21 - Filtrado de la salida de fuzzing\|21]] |
| `200` con tamaño **variable** para rutas inventadas | soft-404 **dinámico** (lleva la ruta en el cuerpo) | calibración por palabras/líneas o `--filter-similar-to` → [[21 - Filtrado de la salida de fuzzing\|21]] |
| `NOERROR` sin registros, frente a `NXDOMAIN` | el nombre **existe** en la zona aunque no resuelva | pista de inventario, no de host vivo |
| `429 Too Many Requests` | ritmo | baja y mete *jitter*, o rota salida → [[27 - Evasión en recon y fuzzing\|27]] |
| `403` / `406` **a tus payloads**, no a peticiones normales | WAF por huella de petición | cambia la **huella**, no el volumen → [[27 - Evasión en recon y fuzzing\|27]] |
| `403` a **todo**, también a lo normal | bloqueo por IP o por reputación | <mark style="background: #FF5582A6;">estás baneado</mark>: para, no «evadas más» |
| Mismo `Server`, mismo hash de favicon o misma cabecera rara en una IP directa que en el hostname del CDN | **origen real** encontrado | hazlo irrelevante en vez de evadir → [[28 - Origen real tras WAF, CDN y balanceadores\|28]] |
| El mismo exploit funciona **de forma intermitente** | varios backends, uno parcheado y otro no | no es falso positivo → [[28 - Origen real tras WAF, CDN y balanceadores\|28]] |
| `AXFR` devuelve la zona completa | transferencia abierta | inventario regalado → [[21 - Filtrado de la salida de fuzzing\|filtrado]] no hace falta aquí |
| SAN del certificado con nombres internos | hosts que el DNS público no expone | expansión por TLS |
| `301` al apex para cualquier ruta | *catch-all*: el servidor no distingue | calibra o cambia de vector; fuzzear así no dice nada |
| La IP de origen está en un ASN de *hosting* compartido o de un SaaS | puede **no ser del cliente** | verifica titularidad antes de tocar → [[25 - Cloud asset recon\|25]] |

> [!danger]+ Sin control, no hay oráculo
> El recon es el área donde más barato sale el control y más caro sale no tenerlo. <mark style="background: #FF5582A6;">Antes de la primera conclusión: una ruta inventada y un subdominio inventado</mark>. Si la ruta inventada devuelve `200` tienes soft-404; si el subdominio inventado resuelve tienes wildcard. Las dos cosas invalidan toda la salida que venga después, y las dos se descubren con una petición cada una.

# 0 · El scope manda (antes de nada)

Nada activo hasta tener claro **qué puedes tocar**. Un `port scan`, un brute-force de subdominios o un `nuclei` contra un activo fuera de alcance viola el contrato o las reglas del programa — y te puede costar el pago o el acceso. Lee el scope, distingue `*.wildcard` de un apex concreto, anota las exclusiones, y comprueba la titularidad de IPs/buckets antes de creerlos del objetivo. Detalle y organización de datos en [[33 - Scope, programa y gestión de datos de recon]].

El **tipo de scope decide por dónde entras** al flujo:

| Scope | Qué cambia | Entras por |
| - | - | - |
| *Wildcard* (`*.target.com`) | El recon es el juego: amplitud máxima | 1 · Inteligencia de dominio |
| Apex o lista de hosts | Solo lo listado; un subdominio nuevo **no** está en scope salvo que el programa lo diga | 3 · Resolución, sobre la lista |
| Rango IP / ASN (pentest externo) | De IPs a nombres: `dnsx -ptr`, `tlsx -san` | 3 · Puertos |
| Una app o URL | Profundidad, no amplitud; recon autenticado | 4 · Caracterización |

# Siempre, en todo objetivo (las invariantes)

Esto se hace en **todos** los objetivos, pase lo que pase:

- [ ] **Scope fijado y releído** — wildcard vs apex vs exclusiones claras → [[33 - Scope, programa y gestión de datos de recon|scope]]
- [ ] **Tráfico identificado y ritmo bajo** — `X-Bug-Bounty` si el programa lo pide, User-Agent propio, `httpx -rl`/`ffuf -rate` desde el principio → [[27 - Evasión en recon y fuzzing]]
- [ ] **WHOIS/RDAP + DNS** (`A`/`AAAA`/`MX`/`NS`/`TXT`/`CNAME`) + **ASN** del objetivo → [[01 - WHOIS]] · [[02 - DNS - fundamentos]] · [[03 - Enumeración DNS con dig]]
- [ ] **AXFR** probado en cada `NS` — barato, y a veces vuelca la zona entera → [[04 - Transferencias de zona DNS]]
- [ ] Subdominios **pasivo antes que activo**: CT logs + `subfinder -all` / `amass enum -d` (pasivo por defecto en v5) → [[07 - Certificate Transparency logs]] · [[05 - Enumeración de subdominios]]
- [ ] **Resolver** (`dnsx`) y **sondear HTTP** (`httpx`) la lista — no se fuzzean hosts muertos → [[06 - Fuerza bruta de subdominios]]
- [ ] **Partir por titularidad antes de escanear puertos** (`cdncheck`/`asnmap`): rango propio → escaneo completo; CDN → solo 80/443; tercero → no se toca → [[03 - asnmap y cdncheck - superficie por ASN y detección de CDN]]
- [ ] **Fingerprint + detectar WAF** (`wafw00f`) desde el minuto uno → [[09 - Fingerprinting web]]
- [ ] **Lo que el sitio regala** antes de fuzzear: `robots.txt`, `sitemap.xml`, `/.well-known/`, URLs históricas (`gau`/`waymore`) → [[10 - Crawling web]] · [[13 - Web Archives]]
- [ ] **Guardarlo y versionarlo todo** (`anew`, diffing) para recon continuo → [[14 - Automatización del recon]] · [[33 - Scope, programa y gestión de datos de recon|datos]]
- [ ] **Autocalibrar el fuzzing** (`ffuf -ac`) para no ahogarte en *soft-404* → [[21 - Filtrado de la salida de fuzzing]]

# Según lo que obtengas (las ramas)

La parte que de verdad te orienta ante la web real. Si ves la señal de la izquierda, haz lo de la derecha.

## Inteligencia de dominio y expansión

- **`AXFR` responde** → vuelca la zona entera; tienes todo el inventario sin adivinar nada → [[04 - Transferencias de zona DNS]].
- **`AXFR` cerrado pero zona firmada con DNSSEC** → con `NSEC` la recorres entera (`ldns-walk`); con `NSEC3` recoges los hashes y los crackeas offline (`nsec3map` + `hashcat -m 8300`) → [[04 - Transferencias de zona DNS]].
- **Scope de organización** (varios dominios raíz) → recon horizontal: filiales, adquisiciones y certificados por organización; cada raíz nueva, contra el scope → [[03 - Cadena de suministro, filiales y M&A]].
- **Un nombre aleatorio resuelve** (*wildcard* DNS) → filtra con `dnsx -wd`/`puredns` antes de fiarte de nada, o te ahogas en falsos positivos → [[02 - alterx y dnsx - permutación y resolución masiva]].
- **Registros `TXT`/`SPF`/`DMARC`** → delatan qué SaaS y proveedores de correo usa (phishing dirigido); además <mark style="background: #FFB8EBA6;">el correo rara vez pasa por el CDN</mark>, así que el `MX` suele apuntar al rango real → [[02 - DNS - fundamentos]] · [[28 - Origen real tras WAF, CDN y balanceadores|origen vía MX]].
- **`CNAME` colgante** hacia un servicio externo dado de baja → posible **subdomain takeover**; <mark style="background: #FF5582A6;">verifica el fingerprint del proveedor (`can-i-take-over-xyz`) antes de reportar</mark> — no todo CNAME colgante es reclamable → [[05 - Enumeración de subdominios]].
- **Empresa con rango IP/ASN propio** (banca, telco, on-prem) → escanea el CIDR entero. **En cloud el ASN es del proveedor** (AWS/GCP/Azure), no del objetivo: no sirve, pivota por certificado/favicon → [[01 - WHOIS]] · [[25 - Cloud asset recon]].
- **Ya tienes subdominios** → **permútalos** (`gotator`/`dnsgen`/`ripgen`) y re-resuelve con `puredns`; el bucle *descubrir→permutar→resolver* saca hosts que ninguna wordlist genérica trae → [[06 - Fuerza bruta de subdominios]].

## Caracterización

- **Cientos/miles de hosts vivos** → **screenshot a escala** (`gowitness`) y tría por lo que llama la atención: paneles, logins, errores, páginas por defecto, *staging* → [[32 - Recon visual a escala]].
- **SPA o mucho JavaScript** → extrae rutas de API y secretos del JS (`jsluice`, *source maps*); es superficie que <mark style="background: #FFB86CA6;">ningún crawler de HTML ve</mark> → [[29 - Recon de JavaScript]].
- **`software + versión` identificados** → `searchsploit` / base de `CVE` / `nuclei -as`; prioriza lo viejo y olvidado → [[09 - Fingerprinting web]] · [[26 - Escaneo dirigido con nuclei]].
- **WAF detectado** → ajusta ritmo y huella de la petición desde ya; no concluyas "no es vulnerable" cuando en realidad el WAF bloquea → [[27 - Evasión en recon y fuzzing]].
- **Puertos no-HTTP abiertos** (SSH, SMB, BBDD…) → sal del recon web y enumera el servicio → [[03 - Enumeración de servicios y versiones]] · [[Footprinting.base|Footprinting]].
- **`/.well-known/openid-configuration`** → te sirven endpoints, `jwks_uri` y algoritmos de OAuth/OIDC en un JSON → [[15 - OpenID Connect (OIDC) - de OAuth a la identidad federada]].
- **Login o cuentas de prueba** → media superficie vive tras la autenticación: crawlea con sesión y compara roles (nota pendiente: [[36 - Recon autenticado y mapeo de la aplicación]]).

## Descubrimiento forzado (fuzzing)

- **`403`/`401` en una ruta jugosa** → no la descartes: la ruta **existe**. Intenta bypass (normalización de path, cabeceras, verbos) → [[31 - Bypass de 403 y 401]].
- **`405 Method Not Allowed`** → el endpoint existe y usas el método equivocado; fuzzea el **método** HTTP → [[24 - Fuzzing de APIs]].
- **Directorio nuevo** → fuzzéalo por dentro (recursión **acotada**) y busca backups del fichero que ya conoces (`.bak`/`.old`/`~`/`.swp`) → [[18 - Fuzzing recursivo]] · [[17 - Fuzzing de directorios y archivos]].
- **Parámetro que cambia la respuesta** (tamaño/palabras/tiempo) → punto de inyección o de lógica; pásalo a explotación → [[19 - Fuzzing de parámetros y valores]].
- **`/swagger.json` · `/graphql` con introspección · `.git/` · `.js.map`** → código y endpoints servidos en bandeja, sin adivinar → [[23 - APIs web e identificación de endpoints]] · [[17 - Fuzzing de directorios y archivos]].
- **Cabecera o parámetro *unkeyed* que cambia la respuesta** (`param-miner`) → candidato a envenenamiento de caché → [[01 - Introducción a Web Cache Poisoning]].
- **GraphQL con la introspección desactivada** → identifica el motor (`graphw00f`) y reconstruye el esquema con `clairvoyance` → [[00 - Introducción a GraphQL]].
- **Objetivo ya muy fuzzeado por otros** → construye una **wordlist a medida** del propio target (Wayback + JS + `cewl`) para encontrar lo que las listas genéricas no cubren → [[30 - Wordlists a medida]].

## Cuando hay defensas (WAF / CDN / rate-limit)

- **Antes de evadir, mira las reglas**: si el programa no permite ritmo alto ni evasión, baja el ritmo y acepta que tarde — un baneo te deja sin objetivo y saltarte las reglas, sin pago.
- **`429 Too Many Requests`** → baja ritmo y añade *jitter*, o rota IP (`OmniProx`, `axiom`; `fireprox` está abandonado y choca con la política de uso aceptable de AWS) → [[27 - Evasión en recon y fuzzing]].
- **`403`/`406` del WAF a tus payloads** → cambia la **huella** de la petición (User-Agent realista, codificación), no el volumen → [[27 - Evasión en recon y fuzzing]].
- **Todo pasa por Cloudflare/Akamai** → busca el **origen real** (histórico DNS, certificado, favicon, `MX`, `SSRF`) y hazlo irrelevante — no hay payload que evadir si llegas directo → [[28 - Origen real tras WAF, CDN y balanceadores]].

> [!info]+ Huecos del mapa (notas pendientes)
> Dos pasos reales del recon que el vault todavía no desarrolla; en el lienzo salen **sin color**:
> - [[36 - Recon autenticado y mapeo de la aplicación]] — crawling con sesión, matriz de roles y mapeo de funcionalidad tras el login.
> - [[37 - Recon de aplicaciones móviles]] — APK/IPA como fuente de endpoints, hosts y secretos que la web no expone (de momento, [[12 - Proxying de apps móviles]]).

# Errores que queman

> [!danger]+ Lo que te cuesta el informe, el pago o el acceso
> - **`soft-404` / `wildcard` DNS tomados por hallazgo** → autocalibra y fija *baseline* → [[21 - Filtrado de la salida de fuzzing]] · [[22 - Validación de hallazgos]].
> - **Cantar un `404`/`403` como vulnerabilidad** → valida a mano antes de reportar; un falso positivo quema tu credibilidad → [[22 - Validación de hallazgos]].
> - **Tocar fuera de scope** — la IP de origen puede ser de un *hosting* compartido o un tercero, y un bucket puede ser de un SaaS: verifica `whois`/ASN/titularidad → [[28 - Origen real tras WAF, CDN y balanceadores]] · [[25 - Cloud asset recon]].
> - **Fuzzing a 100k req/s contra producción** → baneo y `429` a todo; baja hilos y mete *jitter* → [[27 - Evasión en recon y fuzzing]].
> - **Concluir "no es vulnerable" cuando bloquea el WAF** → confirma el WAF y ajusta la huella → [[09 - Fingerprinting web]] · [[27 - Evasión en recon y fuzzing]].
> - **Olvidar el backend múltiple** → un exploit que funciona de forma intermitente puede ser un balanceador con un nodo parcheado y otro no, no un falso positivo → [[28 - Origen real tras WAF, CDN y balanceadores]].

# Qué del recon es ya un hallazgo

La mayor parte del recon es inventario y no se reporta por sí mismo, pero tres cosas sí son hallazgo cerrado en cuanto aparecen: un **subdominio reclamable** (takeover), una **credencial o clave filtrada** en un artefacto público, y un **panel de administración o entorno de staging accesible** sin autenticación. Esos no esperan a la fase de explotación: se documentan al encontrarlos, con la evidencia mínima y sin escalar. Formato y severidad: `Red Team/Pentesting/11 - Documentación y reporting/06 - Cómo redactar un hallazgo.md`.

# Criterio de abandono

El recon no «termina»: se **agota por tramos** y se vuelve cuando algo nuevo lo reabre. Las señales de cierre de cada tramo:

- <mark style="background: #FF5582A6;">Dos pasadas de expansión sin un host nuevo</mark> → el tramo de amplitud está agotado. Pasa a **profundidad** sobre lo que ya tienes: es donde salen los bugs que pagan, no en el subdominio 400.
- El fuzzing de directorios devuelve solo soft-404 ya calibrados y nada más, con dos diccionarios distintos → cierra el descubrimiento forzado de ese host. No pruebes un tercer diccionario antes de mirar el JS y los parámetros.
- `403` a todo, incluidas peticiones normales → **estás baneado**. No es un problema de evasión: para, documenta la hora y, si el programa lo permite, vuelve desde otra salida más tarde.
- Todo el tráfico muere en el CDN y el origen no aparece por histórico, certificado, favicon ni `MX` → aparca el origen y trabaja la app a través del CDN. Volver cuando aparezca una `SSRF`, que es el vector que lo revela.
- El scope es una sola app y ya tienes el mapa de endpoints y parámetros → el recon **ha cumplido**: su producto es ese mapa, y la siguiente parada es § De aquí a la explotación, no otra pasada.
- Lo que queda exige recon autenticado o análisis de la app móvil → son los dos huecos declarados del mapa: se anota y se sigue, no se improvisa.

> [!info]+ Notas que sostienen cada paso
> [[33 - Scope, programa y gestión de datos de recon|33 · scope y datos]] · [[09 - Fingerprinting web|09 · fingerprinting]] · [[21 - Filtrado de la salida de fuzzing|21 · filtrado y autocalibración]] · [[22 - Validación de hallazgos|22 · validación]] · [[25 - Cloud asset recon|25 · cloud]] · [[27 - Evasión en recon y fuzzing|27 · evasión y ritmo]] · [[28 - Origen real tras WAF, CDN y balanceadores|28 · origen real]] · [[35 - Telemetría del recon - qué ve el defensor|35 · telemetría]] · [[Mapa de decisión del recon web.canvas|el lienzo clicable]].

# De aquí a la explotación

El recon no es un fin: convierte un objetivo opaco en un **mapa de endpoints y parámetros**. Según lo que te dio, salta a la técnica:

| Lo que el recon reveló | Técnica |
| - | - |
| Parámetro reflejado / que vuelve en la página | [[00 - Introducción a XSS\|XSS]] |
| Parámetro en consulta a BBDD / error SQL | [[00 - Introducción a SQL Injection\|SQLi]] |
| `id`/objeto en URL o API (`/users/123`) | [[00 - Introducción a los Web Attacks\|IDOR]] · [[00 - Introducción a las API Attacks\|BOLA]] |
| Parámetro con ruta de fichero | [[00 - Introducción a File Inclusion\|LFI/RFI]] |
| Parámetro con URL / función que sale a la red | [[00 - Introducción a los ataques server-side\|SSRF]] |
| Parámetro que llega a un comando del sistema | [[00 - Introducción a Command Injection\|Command Injection]] · [[14 - Playbook de Command Injection\|playbook]] |
| Aritmética que se evalúa (`{{7*7}}`→`49`) | [[00 - Motores de plantillas e introducción a SSTI\|SSTI]] · [[10 - Playbook de SSTI\|playbook]] |
| Backend XML, error de parser XPath, login contra un `.xml` | [[00 - Introducción a XPath Injection\|XPath Injection]] · [[10 - Playbook de XPath Injection\|playbook]] |
| Login o buscador contra un directorio (AD, OpenLDAP) | [[00 - Introducción a LDAP Injection\|LDAP Injection]] · [[08 - Playbook de LDAP Injection\|playbook]] |
| La app **genera un PDF** con datos que tú controlas | [[00 - Introducción a HTML injection en generadores de PDF\|PDF Injection]] · [[07 - Playbook de PDF Injection\|playbook]] |
| Extensión `.shtml`/`.shtm`/`.stm`, o Apache con `XBitHack` | [[00 - Inyección SSI (Server-Side Includes)\|SSI]] · [[03 - Playbook de SSI Injection\|playbook]] |
| Transformación o export XML (`.xsl`, `?format=xml`) | [[00 - Inyección XSLT\|XSLT]] · [[04 - Playbook de XSLT Injection\|playbook]] |
| Subida de ficheros | [[00 - Introducción a los File Upload Attacks\|File Upload]] |
| Login / reset / JWT / OAuth | [[00 - Introducción a la autenticación\|Autenticación]] |
| `redirect`/`url`/`next` | [[00 - Introducción a Open Redirect\|Open Redirect]] |
| `/graphql` con introspección | [[00 - Introducción a GraphQL\|GraphQL]] |
| Flujo de compra / estado / cantidad | [[00 - Introducción a la lógica de negocio\|Lógica de negocio]] |

Y cuando una pieza suelta no basta, <mark style="background: #FFB86CA6;">el valor está en **encadenar** varias</mark> (p. ej. `SSRF` → metadata cloud, `open redirect` → robo de token OAuth, parámetro oculto → *mass assignment*). Para el porqué de cada etapa, vuelve al [[00 - Reconocimiento web|inicio del tema]]; para saber qué de todo esto queda registrado del otro lado, [[35 - Telemetría del recon - qué ve el defensor|la telemetría que deja el recon]].
