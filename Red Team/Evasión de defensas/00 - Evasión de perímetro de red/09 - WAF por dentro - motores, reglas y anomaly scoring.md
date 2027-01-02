---
tags:
  - Evasion
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Tipo/Defensa
Descripción: "Cómo decide un WAF que te bloquea: modelo de seguridad negativa, paranoia levels y anomaly scoring del CRS, y las tres grietas estructurales del modelo"
Fecha de actualización: 2026-12-26
Nota previa: "[[08 - Cómo te ve el defensor]]"
Nota siguiente: "[[10 - IDS, IPS y NDR por dentro - Suricata, Snort y Zeek]]"
Area: "[[Evasión de perímetro.base|Evasión de perímetro]]"
---

Casi todo lo que se escribe sobre evadir WAF son listas de *payloads*. Sirven de poco sin entender **cómo decide** el motor, porque la mayoría de los bypass publicados no esquivan una firma: <mark style="background: #ADCCFFA6;">se mantienen por debajo de un **umbral numérico**</mark>, y eso solo se puede explotar si sabes que el umbral existe.

# Dónde se coloca y qué ve

| Modo | Ejemplo | Lo que implica para ti |
| --- | --- | --- |
| **Reverse proxy / CDN** | Cloudflare, Akamai, AWS WAF + CloudFront | <mark style="background: #FF5582A6;">Si encuentras la IP de origen, el WAF deja de existir</mark> |
| **Módulo en el servidor** | ModSecurity en Apache/Nginx | No hay origen que saltarse; sí hay diferencial de *parser* |
| **Agente en la aplicación** (RASP) | Instrumentación del runtime | Ve la ejecución, no solo la petición: lo más duro |

La distinción es lo primero que hay que determinar, porque **cambia la clase de bypass disponible**: contra un proxy se busca el origen; contra un módulo se busca el diferencial.

# Los dos modelos de decisión

- **Seguridad negativa** (lista de lo malo): reglas y firmas que describen ataques. Es el 95 % de lo desplegado. Debilidad intrínseca: solo bloquea lo que alguien escribió antes.
- **Seguridad positiva** (lista de lo bueno): esquema de la API — qué rutas, métodos, parámetros y tipos son válidos. Mucho más fuerte y mucho más caro de mantener; aparece sobre todo en gateways de API con OpenAPI.

Las capas de ML y *bot management* de los productos comerciales se superponen a lo anterior y puntúan reputación, huella TLS (JA3/JA4) y comportamiento. No sustituyen a las reglas: las complementan.

# El CRS y el anomaly scoring, explicado de verdad

El **OWASP Core Rule Set** es el conjunto de reglas de referencia (ModSecurity, Coraza, y base de varios managed rulesets comerciales). Su mecánica es la que hay que interiorizar:

```mermaid
flowchart LR
  REQ["Petición"] --> T["Transformaciones<br/>urlDecode, lowercase,<br/>removeNulls, compressWhitespace…"]
  T --> R["Evaluación de reglas<br/>(fase de detección)"]
  R -->|"cada acierto suma"| SC["tx.anomaly_score"]
  SC --> D{"¿score ≥ umbral?"}
  D -->|"sí"| BLOCK["Bloqueo"]
  D -->|"no"| PASS["Pasa a la aplicación"]
  classDef hot fill:#FFB86CA6,stroke:#333;
  class SC,D hot
```

Cuatro piezas:

1. **Transformaciones.** Antes de comparar, cada variable pasa por una cadena de normalizaciones (`t:urlDecodeUni`, `t:lowercase`, `t:removeNulls`, `t:compressWhitespace`, `t:htmlEntityDecode`…). <mark style="background: #8000E1A6;">Evadir una firma es encontrar una codificación que **la aplicación entiende** y que **ninguna transformación de la cadena normaliza** hacia la forma firmada</mark>. Esa es la definición precisa del juego.
2. **Reglas que puntúan, no que bloquean.** Cada regla que acierta **suma** a `tx.anomaly_score` según su severidad, y no decide nada por sí sola.
3. **Umbral.** Al final de la fase, se compara el acumulado contra el umbral. Los valores por defecto del CRS son **5 entrante** y **4 saliente**.
4. **Paranoia Level.** PL1 a PL4 controla *qué* reglas se cargan: PL1 son las de altísima confianza; PL3–PL4 añaden reglas agresivas con muchos falsos positivos. <mark style="background: #FFB8EBA6;">El valor por defecto es **PL1**, y la mayoría de despliegues no lo sube</mark>.

Todo esto vive en un único fichero, `crs-setup.conf`, y conviene saber leerlo porque a veces está en el repositorio de infraestructura del cliente:

```apache
# Umbrales: la regla 900110 es donde se tocan (y donde se estropean)
SecAction "id:900110,phase:1,nolog,pass,t:none,\
  setvar:tx.inbound_anomaly_score_threshold=5,\
  setvar:tx.outbound_anomaly_score_threshold=4"

# Puntos por severidad
SecAction "id:900100,phase:1,nolog,pass,t:none,\
  setvar:tx.critical_anomaly_score=5,\
  setvar:tx.error_anomaly_score=4,\
  setvar:tx.warning_anomaly_score=3,\
  setvar:tx.notice_anomaly_score=2"
```

En CRS 4 esas variables son **las mismas que en CRS 3**; lo que cambió es cómo se acumulan e informan internamente. Y el propio proyecto avisa de que subir los umbrales por encima del valor por defecto *«permite que un número sustancial de ataques evadan el CRS»* — literalmente, la documentación oficial describe tu vía de entrada.

| Severidad de la regla | Puntos que suma |
| --- | --- |
| CRITICAL | **5** |
| ERROR | 4 |
| WARNING | 3 |
| NOTICE | 2 |

> [!important]+ La aritmética que decide tu payload
> Con los valores por defecto, **una sola regla CRITICAL te bloquea** (5 ≥ 5). Dos WARNING también (3+3=6). Pero <mark style="background: #FFB86CA6;">un payload que solo dispara un NOTICE y un WARNING suma 5 y bloquea; si solo dispara dos NOTICE, suma 4 y **pasa**</mark>.
>
> De ahí la técnica operativa real: no buscas «el payload que evade el WAF», buscas **descomponer** el ataque en fragmentos que individualmente puntúen poco. Y por eso un WAF con umbral subido a 10 «para reducir falsos positivos» —una recomendación habitual de los integradores— está regalando el modelo entero. Eso es un hallazgo de informe de severidad alta, redactado con los números concretos.
>
> Referencia: [OWASP CRS — *Anomaly scoring*](https://coreruleset.org/docs/2-how-crs-works/2-1-anomaly_scoring/) y [*Paranoia levels*](https://coreruleset.org/docs/concepts/paranoia_levels/).

## El ecosistema en 2026

ModSecurity v2 sigue vivo por inercia (la rama 2.9.x recibe mantenimiento), **libmodsecurity v3** es la rama 3.0.x, y **Coraza** es la reimplementación en Go compatible con el lenguaje de reglas, que es a donde se está moviendo el ecosistema (Caddy, Traefik, Envoy). El CRS 4.x introdujo además un canal **LTS**: la 4.25.0 fue la primera versión LTS, publicada en marzo de 2026.

# Las tres grietas estructurales

## 1 · La IP de origen (la que de verdad funciona)

Un WAF en modo proxy solo protege el tráfico que pasa por él. <mark style="background: #FF5582A6;">Si el servidor de origen acepta conexiones directas desde Internet, el WAF es decorativo</mark>. Vías para encontrarlo, por rendimiento:

| Vía | Cómo |
| --- | --- |
| **Certificate Transparency** | `crt.sh` por el dominio: subdominios olvidados que no están tras el CDN |
| **DNS histórico** | Registros A anteriores a la adopción del CDN (SecurityTrails, ViewDNS) |
| **Hash de favicon** | Shodan/Censys `http.favicon.hash:<murmur3>` localiza el host real |
| **Cabeceras de correo** | Un correo transaccional revela la IP del servidor de aplicación |
| **Subdominios no-proxy** | `mail.`, `ftp.`, `dev.`, `staging.` suelen estar fuera del proxy |
| **Errores de la app** | Mensajes que filtran hostname o IP interna |

Y la comprobación final: `curl -H "Host: victima.com" https://<ip-candidata>/ -k`. Si responde la aplicación, el bypass está hecho. **Mitigación que debes recomendar**: firewall de origen que solo acepte los rangos del CDN, o mTLS entre CDN y origen.

## 2 · Diferencial de *parser*

La clase con más recorrido de investigación: <mark style="background: #8000E1A6;">el WAF y la aplicación interpretan la **misma petición** de forma distinta</mark>, de modo que el WAF inspecciona algo que no es lo que la app ejecuta.

- **Content-Type.** El WAF parsea `application/json` pero la app acepta `text/plain` y lo deserializa igualmente; o al revés.
- **Charset.** Declarar `charset=ibm037` u otra codificación exótica que el WAF no decodifica y el framework sí.
- **HTTP Parameter Pollution.** `?id=1&id=2` — algunos *stacks* leen el primero, otros el último, otros concatenan; el WAF inspecciona uno solo.
- **Multipart.** Límites malformados, `Content-Disposition` duplicados, cabeceras con saltos de línea no canónicos.
- **Codificación anidada.** Doble URL-encode, Unicode de ancho completo, entidades HTML, cuando la cadena de transformaciones solo decodifica un nivel.
- **Límite de inspección.** Casi todos los WAF dejan de inspeccionar el cuerpo pasado cierto tamaño (`SecRequestBodyLimit` y equivalentes). Un cuerpo grande con el *payload* al final no se mira.

## 3 · Lo que el WAF ni siquiera mira

Fuera de alcance por diseño: lógica de negocio, IDOR, control de acceso roto, condiciones de carrera, fallos de autenticación. <mark style="background: #ADCCFFA6;">Son las vulnerabilidades que más pagan en bug bounty y un WAF no puede detectarlas</mark>, porque todas las peticiones son sintácticamente legítimas. Si el objetivo tiene un WAF duro, ese es el sitio donde mirar.

# Método de trabajo contra un WAF

Este método, integrado con el resto del perímetro, en [[12 - Playbook de la evasión de perímetro]].

```shell-session
$ wafw00f -a https://objetivo.com          # identificación del producto
$ nuclei -u https://objetivo.com -t http/technologies/waf-detect.yaml
```

1. **Identifica el producto y el modo** (proxy vs módulo).
2. **Calibra el umbral**: envía *payloads* de severidad creciente y observa dónde empieza a bloquear. Un bloqueo con un `' OR 1=1--` pero no con `' OR 1=1` te dice qué regla salta.
3. **Bisecciona el *payload***, igual que con [[17 - Scanners de firmas y YARA|ThreatCheck]] en endpoint: parte el *payload* por la mitad y averigua qué fragmento concreto puntúa.
4. **Busca el origen** en paralelo. Es asíncrono y, si aparece, invalida los pasos 2 y 3.
5. **Vigila el *rate limiting***, que normalmente no depende del *scoring*: muchas peticiones bloqueadas disparan un bloqueo de IP por reputación que te deja fuera durante horas. Ver [[06 - Rotación de origen e infraestructura sacrificable|nota 06]].

> [!warning]+ El WAF también es un sensor
> Cada bloqueo es un evento con tu IP, tu *User-Agent*, tu huella TLS y el *payload* completo. En un entorno con SOC, <mark style="background: #FF5582A6;">cien bloqueos del CRS son cien líneas de evidencia de que alguien está probando inyecciones desde tu infraestructura</mark>. Una campaña de fuzzing contra un WAF no es sigilosa por mucho que al final encuentres el bypass — y ese registro es exactamente lo que el cliente usará para evaluar si su detección funcionó.

Fuentes: [OWASP Core Rule Set — *How CRS works*](https://coreruleset.org/docs/2-how-crs-works/2-1-anomaly_scoring/), [*Paranoia levels*](https://coreruleset.org/docs/concepts/paranoia_levels/) y [*Installation / crs-setup*](https://coreruleset.org/docs/deployment/extended_install/) · [OWASP ModSecurity](https://github.com/owasp-modsecurity/ModSecurity) · [OWASP Coraza](https://coraza.io/docs/) · [PortSwigger — *Web Application Firewall bypasses*](https://portswigger.net/web-security) · [EnableSecurity — *wafw00f*](https://github.com/EnableSecurity/wafw00f) · [Cloudflare — *WAF managed rules*](https://developers.cloudflare.com/waf/managed-rules/) · [AWS — *WAF web ACL evaluation*](https://docs.aws.amazon.com/waf/latest/developerguide/web-acl.html).
