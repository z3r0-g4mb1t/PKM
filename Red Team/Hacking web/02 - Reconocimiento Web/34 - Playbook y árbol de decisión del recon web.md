---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Recon
  - Fuzzing
  - Tipo/Introduccion
Descripción: "Mapa operativo de toda la fase de recon web: qué hacer siempre y, según lo que obtengas, por dónde seguir — un árbol de decisión enlazado para usar ante un objetivo real"
Fecha de actualización: 2026-12-03
Nota previa: "[[33 - Scope, programa y gestión de datos de recon]]"
Nota siguiente:
Area: "[[Reconocimiento Web.base|Reconocimiento Web]]"
---
---

Las notas de este sub-tema explican cada técnica a fondo. Esta es la **capa que faltaba**: el mapa que dice, ante una web real, <mark style="background: #ADCCFFA6;">qué hacer **siempre** y por dónde seguir **según lo que vas obteniendo**</mark>. Tenla abierta durante un bounty o un pentest — se lee en 5 minutos. El árbol visual y **clicable** vive en el lienzo [[Mapa de decisión del recon web.canvas|Mapa de decisión del recon web]]; debajo va el mismo flujo como diagrama + checklist enlazada.

![[Mapa de decisión del recon web.canvas]]

> [!info]+ Cómo leer este mapa
> No es una receta lineal que se ejecuta de arriba abajo una sola vez. <mark style="background: #8000E1A6;">El recon es un **embudo** —de lo ancho y barato a lo estrecho y caro— y, a la vez, un **bucle**</mark>: cada host, subdominio o parámetro nuevo reinicia las etapas sobre un objetivo más pequeño. Dos tensiones lo gobiernan todo:
> - **Pasivo vs activo**: el pasivo (preguntar a terceros) no te delata pero es incompleto; el activo (tocar el objetivo) completa el mapa a cambio de ruido y detección.
> - **Amplitud vs profundidad**: la automatización encuentra lo evidente a escala; <mark style="background: #FFB86CA6;">los bugs que pagan salen del análisis manual</mark> de lo que la automatización marcó como prometedor.

# El flujo, de un vistazo

```mermaid
flowchart TD
  S["0 · Scope y semilla"] --> DOM["1 · Inteligencia de dominio<br/>WHOIS/RDAP · DNS · ASN"]
  DOM --> AXFR{"¿AXFR abierto?"}
  AXFR -->|sí| WIN["Jackpot: la zona entera"]
  AXFR -->|no| EXP["2 · Expansión de superficie<br/>subs · vhosts · cloud"]
  WIN --> EXP
  EXP --> RES["3 · Resolución + sondeo<br/>dnsx y luego httpx"]
  RES --> MANY{"¿cientos de hosts?"}
  MANY -->|sí| SHOT["Screenshot a escala"]
  MANY -->|no| CHAR["4 · Caracterización<br/>fingerprint · WAF · JS"]
  SHOT --> CHAR
  CHAR --> WAF{"¿CDN / WAF delante?"}
  WAF -->|sí| ORIG["Origen real + evasión"]
  WAF -->|no| DISC["5 · Descubrimiento forzado<br/>dirs · params · vhosts · API"]
  ORIG --> DISC
  DISC --> C40{"¿403/401 en ruta útil?"}
  C40 -->|sí| BYP["Bypass 40x"]
  C40 -->|no| SCAN["6 · Escaneo dirigido<br/>nuclei"]
  BYP --> SCAN
  SCAN --> VAL["7 · Validación<br/>PoC de impacto mínimo"]
  VAL --> EXPL["→ Explotación"]
```

# 0 · El scope manda (antes de nada)

Nada activo hasta tener claro **qué puedes tocar**. Un `port scan`, un brute-force de subdominios o un `nuclei` contra un activo fuera de alcance viola el contrato o las reglas del programa — y te puede costar el pago o el acceso. Lee el scope, distingue `*.wildcard` de un apex concreto, anota las exclusiones, y comprueba la titularidad de IPs/buckets antes de creerlos del objetivo. Detalle y organización de datos en [[33 - Scope, programa y gestión de datos de recon]].

# Siempre, en todo objetivo (las invariantes)

Esto se hace en **todos** los objetivos, pase lo que pase:

- [ ] **Scope fijado y releído** — wildcard vs apex vs exclusiones claras → [[33 - Scope, programa y gestión de datos de recon|scope]]
- [ ] **WHOIS/RDAP + DNS** (`A`/`AAAA`/`MX`/`NS`/`TXT`/`CNAME`) + **ASN** del objetivo → [[01 - WHOIS]] · [[02 - DNS - fundamentos]] · [[03 - Enumeración DNS con dig]]
- [ ] **AXFR** probado en cada `NS` — barato, y a veces vuelca la zona entera → [[04 - Transferencias de zona DNS]]
- [ ] Subdominios **pasivo antes que activo**: CT logs + `subfinder`/`amass` → [[07 - Certificate Transparency logs]] · [[05 - Enumeración de subdominios]]
- [ ] **Resolver** (`dnsx`) y **sondear HTTP** (`httpx`) la lista — no se fuzzean hosts muertos → [[06 - Fuerza bruta de subdominios]]
- [ ] **Fingerprint + detectar WAF** (`wafw00f`) desde el minuto uno → [[09 - Fingerprinting web]]
- [ ] **Guardarlo y versionarlo todo** (`anew`, diffing) para recon continuo → [[14 - Automatización del recon]] · [[33 - Scope, programa y gestión de datos de recon|datos]]
- [ ] **Autocalibrar el fuzzing** (`ffuf -ac`) para no ahogarte en *soft-404* → [[21 - Filtrado de la salida de fuzzing]]

# Según lo que obtengas (las ramas)

La parte que de verdad te orienta ante la web real. Si ves la señal de la izquierda, haz lo de la derecha.

## Inteligencia de dominio y expansión

- **`AXFR` responde** → vuelca la zona entera; tienes todo el inventario sin adivinar nada → [[04 - Transferencias de zona DNS]].
- **Registros `TXT`/`SPF`/`DMARC`** → delatan qué SaaS y proveedores de correo usa (phishing dirigido); además <mark style="background: #FFB8EBA6;">el correo rara vez pasa por el CDN</mark>, así que el `MX` suele apuntar al rango real → [[02 - DNS - fundamentos]] · [[28 - Origen real tras WAF, CDN y balanceadores|origen vía MX]].
- **`CNAME` colgante** hacia un servicio externo dado de baja → posible **subdomain takeover**; <mark style="background: #FF5582A6;">verifica el fingerprint del proveedor (`can-i-take-over-xyz`) antes de reportar</mark> — no todo CNAME colgante es reclamable → [[05 - Enumeración de subdominios]].
- **Empresa con rango IP/ASN propio** (banca, telco, on-prem) → escanea el CIDR entero. **En cloud el ASN es del proveedor** (AWS/GCP/Azure), no del objetivo: no sirve, pivota por certificado/favicon → [[01 - WHOIS]] · [[25 - Cloud asset recon]].
- **Ya tienes subdominios** → **permútalos** (`gotator`/`dnsgen`/`ripgen`) y re-resuelve con `puredns`; el bucle *descubrir→permutar→resolver* saca hosts que ninguna wordlist genérica trae → [[06 - Fuerza bruta de subdominios]].

## Caracterización

- **Cientos/miles de hosts vivos** → **screenshot a escala** (`gowitness`) y tría por lo que llama la atención: paneles, logins, errores, páginas por defecto, *staging* → [[32 - Recon visual a escala]].
- **SPA o mucho JavaScript** → extrae rutas de API y secretos del JS (`jsluice`, *source maps*); es superficie que <mark style="background: #FFB86CA6;">ningún crawler de HTML ve</mark> → [[29 - Recon de JavaScript]].
- **`software + versión` identificados** → `searchsploit` / base de `CVE` / `nuclei -as`; prioriza lo viejo y olvidado → [[09 - Fingerprinting web]] · [[26 - Escaneo dirigido con nuclei]].
- **WAF detectado** → ajusta ritmo y huella de la petición desde ya; no concluyas "no es vulnerable" cuando en realidad el WAF bloquea → [[27 - Evasión en recon y fuzzing]].

## Descubrimiento forzado (fuzzing)

- **`403`/`401` en una ruta jugosa** → no la descartes: la ruta **existe**. Intenta bypass (normalización de path, cabeceras, verbos) → [[31 - Bypass de 403 y 401]].
- **`405 Method Not Allowed`** → el endpoint existe y usas el método equivocado; fuzzea el **método** HTTP → [[24 - Fuzzing de APIs]].
- **Directorio nuevo** → fuzzéalo por dentro (recursión **acotada**) y busca backups del fichero que ya conoces (`.bak`/`.old`/`~`/`.swp`) → [[18 - Fuzzing recursivo]] · [[17 - Fuzzing de directorios y archivos]].
- **Parámetro que cambia la respuesta** (tamaño/palabras/tiempo) → punto de inyección o de lógica; pásalo a explotación → [[19 - Fuzzing de parámetros y valores]].
- **`/swagger.json` · `/graphql` con introspección · `.git/` · `.js.map`** → código y endpoints servidos en bandeja, sin adivinar → [[23 - APIs web e identificación de endpoints]] · [[17 - Fuzzing de directorios y archivos]].
- **Objetivo ya muy fuzzeado por otros** → construye una **wordlist a medida** del propio target (Wayback + JS + `cewl`) para encontrar lo que las listas genéricas no cubren → [[30 - Wordlists a medida]].

## Cuando hay defensas (WAF / CDN / rate-limit)

- **`429 Too Many Requests`** → baja ritmo y añade *jitter*, o rota IP (`fireprox`/`OmniProx`) / cabeceras `X-Forwarded-For` → [[27 - Evasión en recon y fuzzing]].
- **`403`/`406` del WAF a tus payloads** → cambia la **huella** de la petición (User-Agent realista, codificación), no el volumen → [[27 - Evasión en recon y fuzzing]].
- **Todo pasa por Cloudflare/Akamai** → busca el **origen real** (histórico DNS, certificado, favicon, `MX`, `SSRF`) y hazlo irrelevante — no hay payload que evadir si llegas directo → [[28 - Origen real tras WAF, CDN y balanceadores]].

# Errores que queman

> [!danger]+ Lo que te cuesta el informe, el pago o el acceso
> - **`soft-404` / `wildcard` DNS tomados por hallazgo** → autocalibra y fija *baseline* → [[21 - Filtrado de la salida de fuzzing]] · [[22 - Validación de hallazgos]].
> - **Cantar un `404`/`403` como vulnerabilidad** → valida a mano antes de reportar; un falso positivo quema tu credibilidad → [[22 - Validación de hallazgos]].
> - **Tocar fuera de scope** — la IP de origen puede ser de un *hosting* compartido o un tercero, y un bucket puede ser de un SaaS: verifica `whois`/ASN/titularidad → [[28 - Origen real tras WAF, CDN y balanceadores]] · [[25 - Cloud asset recon]].
> - **Fuzzing a 100k req/s contra producción** → baneo y `429` a todo; baja hilos y mete *jitter* → [[27 - Evasión en recon y fuzzing]].
> - **Concluir "no es vulnerable" cuando bloquea el WAF** → confirma el WAF y ajusta la huella → [[09 - Fingerprinting web]] · [[27 - Evasión en recon y fuzzing]].
> - **Olvidar el backend múltiple** → un exploit que funciona de forma intermitente puede ser un balanceador con un nodo parcheado y otro no, no un falso positivo → [[28 - Origen real tras WAF, CDN y balanceadores]].

# De aquí a la explotación

El recon no es un fin: convierte un objetivo opaco en un **mapa de endpoints y parámetros**. Según lo que te dio, salta a la técnica:

| Lo que el recon reveló | Técnica |
| - | - |
| Parámetro reflejado / que vuelve en la página | [[00 - Introducción a XSS\|XSS]] |
| Parámetro en consulta a BBDD / error SQL | [[00 - Introducción a SQL Injection\|SQLi]] |
| `id`/objeto en URL o API (`/users/123`) | [[00 - Introducción a los Web Attacks\|IDOR]] · [[00 - Introducción a las API Attacks\|BOLA]] |
| Parámetro con ruta de fichero | [[00 - Introducción a File Inclusion\|LFI/RFI]] |
| Parámetro con URL / función que sale a la red | [[00 - Introducción a los ataques server-side\|SSRF]] |
| Parámetro que llega a un comando del sistema | [[00 - Introducción a Command Injection\|Command Injection]] |
| Subida de ficheros | [[00 - Introducción a los File Upload Attacks\|File Upload]] |
| Login / reset / JWT / OAuth | [[00 - Introducción a la autenticación\|Autenticación]] |
| `redirect`/`url`/`next` | [[00 - Introducción a Open Redirect\|Open Redirect]] |
| `/graphql` con introspección | [[00 - Introducción a GraphQL\|GraphQL]] |
| Flujo de compra / estado / cantidad | [[00 - Introducción a la lógica de negocio\|Lógica de negocio]] |

Y cuando una pieza suelta no basta, <mark style="background: #FFB86CA6;">el valor está en **encadenar** varias</mark> (p. ej. `SSRF` → metadata cloud, `open redirect` → robo de token OAuth, parámetro oculto → *mass assignment*). Para el porqué de cada etapa, vuelve al [[00 - Reconocimiento web|inicio del tema]].
