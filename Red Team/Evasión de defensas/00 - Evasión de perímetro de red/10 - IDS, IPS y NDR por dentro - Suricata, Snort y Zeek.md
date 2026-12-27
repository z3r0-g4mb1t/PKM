---
tags:
  - Evasion
  - Pentesting/Enumeracion
  - Tipo/Defensa
Descripción: "Anatomía de una regla de Suricata, qué registra Zeek y por qué las evasiones clásicas de fragmentación murieron con la normalización de flujo"
Fecha de actualización: 2026-12-26
Nota previa: "[[09 - WAF por dentro - motores, reglas y anomaly scoring]]"
Nota siguiente: "[[11 - Arsenal de evasión de perímetro]]"
Area: "[[Evasión de perímetro.base|Evasión de perímetro]]"
---

Las tres siglas se usan como sinónimos y no lo son. La diferencia determina si tu tráfico **se bloquea**, **se registra** o **se correlaciona tres días después**:

| | **IDS** | **IPS** | **NDR** |
| --- | --- | --- | --- |
| Colocación | Fuera de línea (SPAN/TAP) | **En línea** | Fuera de línea, consume metadatos |
| Acción | Alerta | <mark style="background: #FFB86CA6;">Descarta la conexión</mark> | Puntúa y correlaciona |
| Base | Firmas | Firmas | Comportamiento, línea base, ML |
| Qué te enseña su presencia | Alguien mira después | Algo se corta ahora | Tu patrón se compara con el normal |

<mark style="background: #ADCCFFA6;">Un IPS te corta la conexión y te lo dice; un IDS te deja operar y guarda la prueba; un NDR no mira tu paquete sino tu **forma**</mark>. El tercero es el que más ha crecido y el que menos se enseña.

# Anatomía de una regla de Suricata

Esto es lo que hay que saber leer, porque es lo que decide si tu C2 se detecta. Ejemplo **didáctico** —no una SID real— de una regla típica contra un *beacon*:

```text
alert http $HOME_NET any -> $EXTERNAL_NET any ( \
    msg:"EJEMPLO Beacon HTTP con cookie larga en base64"; \
    flow:established,to_server; \
    http.method; content:"GET"; \
    http.uri; content:"/submit.php"; endswith; \
    http.header; content:"Cookie|3a 20|"; \
    pcre:"/^Cookie\x3a\x20[A-Za-z0-9+\/=]{100,}\r?$/Hmi"; \
    threshold:type limit, track by_src, count 1, seconds 300; \
    classtype:trojan-activity; sid:9000001; rev:1; )
```

| Elemento | Qué hace | Qué significa para ti |
| --- | --- | --- |
| `alert http` | Acción + protocolo **parseado**, no puerto | La regla aplica aunque uses el 8443 |
| `$HOME_NET → $EXTERNAL_NET` | Dirección del flujo | El tráfico saliente es el vigilado |
| `flow:established,to_server` | Solo conexiones completas | Los escaneos de media apertura caen en otras reglas |
| `http.method`, `http.uri`, `http.header` | ***Sticky buffers***: buffers ya normalizados por el parser de protocolo | <mark style="background: #8000E1A6;">La clave de todo: la regla **no compara bytes crudos**</mark> |
| `content:"…"` | Coincidencia literal en el buffer activo | Es lo que cambias con un perfil de C2 |
| `pcre:"…"` | Regex sobre el buffer (`/H` = cabecera HTTP) | Captura *forma*, no cadena concreta |
| `threshold` | Limita alertas repetidas | Explica por qué no ves 2000 alertas idénticas |
| `sid` / `rev` | Identificador y versión | Lo que el cliente cita en su informe |

> [!important]+ Los *sticky buffers* mataron las evasiones de los 2000
> Que la regla se evalúe contra `http.uri` —un buffer que el motor ha reconstruido tras reensamblar el flujo TCP, desfragmentar IP y normalizar la URI— implica que <mark style="background: #FF5582A6;">fragmentar paquetes, manipular TTL, solapar segmentos o partir la petición ya no cambia **nada**</mark>: el motor normaliza antes de comparar. Las opciones `-f`, `--mtu` y `--data-length` de Nmap son útiles contra filtros de paquetes sin estado, no contra Suricata 8 o Snort 3 ([[04 - Fragmentación y evasión a nivel IP y TCP|nota 04]]).
>
> Lo que **sí** sigue existiendo es el límite de reensamblado (`stream.reassembly.depth`): pasado cierto volumen, el motor deja de inspeccionar el flujo. Es un parámetro de configuración, no una técnica.

Estado del ecosistema: **Suricata 8.0.0** se publicó el 8 de julio de 2025 y la rama 8.0.x es la actual; la 7 quedó en fin de vida. **Snort 3** es la rama viva de Snort. Ambos consumen conjuntos como Emerging Threats y las reglas de Talos.

# Zeek: el que no detecta, registra

Zeek se confunde con un IDS y es otra cosa: <mark style="background: #ADCCFFA6;">un **analizador de protocolos** que convierte el tráfico en registros estructurados</mark>. No tiene firmas; produce datos para que la detección ocurra en el SIEM.

| Log | Qué contiene | Qué te delata |
| --- | --- | --- |
| `conn.log` | Cada conexión: duración, bytes en ambos sentidos, estado | <mark style="background: #FFB86CA6;">La **forma** de tu canal: periodicidad y relación de bytes</mark> |
| `dns.log` | Consultas y respuestas | Túneles DNS, dominios de alta entropía |
| `http.log` | Método, host, URI, agente, tipos MIME | Rutas y agentes de tu C2 |
| `ssl.log` | SNI, versión, cifrados, **JA3/JA4** | Tu huella de cliente TLS |
| `x509.log` | Certificados completos | Certificados autofirmados y sujetos por defecto |
| `files.log` | Ficheros vistos, con hash | Descarga del *stager* |
| `notice.log` | Lo que las políticas marcan | Lo que un analista mira primero |

> [!warning]+ Contra Zeek no hay evasión, hay coherencia
> No existe un «bypass de Zeek»: registra lo que ocurre. <mark style="background: #8000E1A6;">Lo que se evade son las **analíticas construidas encima**</mark>, y eso se consigue haciendo que tus registros sean indistinguibles de los legítimos: una huella TLS de navegador real, un SNI con reputación, intervalos con *jitter* amplio, y relaciones de bytes plausibles. Es el mismo principio de coexistencia del bloque de endpoint, aplicado a la red.

# Análisis de tráfico cifrado

El argumento de «va por TLS, no lo ven» lleva años siendo falso. Sin descifrar nada, un NDR obtiene:

| Señal | Qué revela |
| --- | --- |
| **JA3 / JA4 / JA4+** | Huella del cliente TLS: la suite de cifrados y extensiones delata la librería, no el navegador que dices ser |
| **JARM** | Huella del **servidor**: identifica servidores de C2 conocidos por su respuesta TLS |
| **HASSH** | Equivalente para SSH |
| **SNI y certificado** | Destino y su reputación/categoría, en claro |
| **Forma del flujo** | Periodicidad, tamaño de paquete, relación de bytes: el *beaconing* se ve sin leer un byte de contenido |
| **Secuencia de resolución** | Qué DNS precedió a qué conexión |

<mark style="background: #FF5582A6;">La tríada que más implantes caza: huella TLS que no casa con el agente declarado + destino sin categoría + intervalo regular</mark>. Las tres se arreglan con configuración, no con técnica: perfil de C2 que imite una librería real, redirector en un dominio categorizado y envejecido, y *jitter* del 30–50 % sobre un *sleep* largo.

> [!info]+ Esta nota describe el sensor; la 05 describe cómo se evade
> El *qué ve* el análisis de tráfico cifrado está aquí; el **cómo te fundes** con él —`uTLS` para emitir un `ClientHello` de Chrome, el estado real del *domain fronting* y de ECH, el C2 sobre SaaS permitido— está desarrollado en [[05 - DPI, inspección TLS y blending de tráfico|la nota 05]]. Son complementarias y conviene leerlas juntas: esta te dice qué indicador existe, aquella qué hacer con él.

# Las clases de evasión, ordenadas por durabilidad

| Clase | Técnica | Durabilidad |
| --- | --- | --- |
| **Mimetizarse** | Protocolo legítimo, huella real, destino categorizado, ritmo humano | <mark style="background: #ADCCFFA6;">Alta: es el modelo, no un fallo</mark> |
| **Canal legítimo** | Servicios cloud de confianza como *domain fronting* o C2 sobre SaaS | Alta, mientras la categoría aguante |
| **Nivel de regla** | Cambiar URIs, cabeceras y agentes del perfil por defecto | Media: obligatoria, pero solo evita lo firmado |
| **Umbral y volumen** | Operar por debajo del `threshold`, *low-and-slow* | Media ([[07 - Low-and-slow y evasión de umbrales\|nota 07]]) |
| **Cifrado** | Asumir que TLS oculta | <mark style="background: #FFB8EBA6;">Falso: oculta el contenido, no los metadatos</mark> |
| **Fragmentación / TTL / solapamiento** | Las técnicas clásicas | **Nula** contra motores modernos |

> [!info]+ El mismo motor, desde el otro lado
> Cómo se opera un IDS/IPS —colocación, medición de visibilidad, *tuning* y triaje de alertas— está en [[IDS-IPS]]. Leer el lado defensivo es rentable para el ofensivo: explica **por qué** la mayoría de los despliegues no afina sus reglas, que es la razón de fondo de que las firmas públicas detecten tan poco.

> [!danger]+ Los perfiles por defecto están firmados, todos
> Las configuraciones de serie de Cobalt Strike, Sliver, Havoc, Mythic y Metasploit tienen reglas públicas en Emerging Threats, y a menudo también firmas de **JARM** del servidor. Operar con el *malleable profile* de ejemplo, el certificado autofirmado por defecto o el `User-Agent` de fábrica es la forma más rápida de que te detecten, y no se arregla con ninguna técnica de esta nota. Un perfil propio y un redirector son requisito previo, no refinamiento.

# Qué puedes averiguar desde fuera

Casi nada directamente, y eso también es información. Se infiere del **comportamiento**: conexiones que se cortan con RST a mitad de una petición concreta (IPS en línea), bloqueos que persisten minutos tras un escaneo (reputación), destinos que dejan de responder solo para tu origen. Durante un ejercicio autorizado, lo honesto y lo útil es **preguntar al cliente qué tiene** y dedicar el tiempo a comprobar si *funciona*: un IDS mal colocado que no ve el tráfico este-oeste, o un NDR sin línea base, son hallazgos mejores que un bypass.

Fuentes: [Suricata — *Rules documentation*](https://docs.suricata.io/en/latest/rules/index.html) y [*Suricata 8.0.0 release*](https://suricata.io/2025/07/08/suricata-8-0-0-released/) · [Snort 3 — *Rule writing*](https://docs.snort.org/rules/) · [Zeek — *Log files*](https://docs.zeek.org/en/master/logs/index.html) · [Salesforce — *JA3*](https://github.com/salesforce/ja3) y [FoxIO — *JA4+*](https://github.com/FoxIO-LLC/ja4) · [Salesforce — *JARM*](https://github.com/salesforce/jarm) · [Emerging Threats ruleset](https://rules.emergingthreats.net/) · [MITRE ATT&CK — T1071 *Application Layer Protocol*](https://attack.mitre.org/techniques/T1071/).
