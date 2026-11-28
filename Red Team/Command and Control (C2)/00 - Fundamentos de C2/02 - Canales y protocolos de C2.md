---
tags:
  - C2
  - Red-Team
  - Pentesting/Post-Explotacion
Descripción: "Los canales por los que un implante habla con su servidor — HTTPS, DNS, mTLS, WireGuard, SMB, TCP — divididos en egress y P2P, con su superficie de detección"
Fecha de actualización: 2026-11-23
Nota previa: "[[01 - Beacon vs sesión interactiva]]"
Nota siguiente: "[[03 - Staging - stagers, stageless y las etapas]]"
Area: "[[Fundamentos de C2.base|Fundamentos de C2]]"
---
---

El *canal C2* es el medio por el que el implante y el servidor intercambian tareas y resultados. Elegirlo bien es la diferencia entre un implante que llama a casa sin que nadie lo note y uno que un proxy corporativo bloquea en el primer check-in. Se dividen en dos familias según adónde van.

# Canales de egress — salir a Internet

Son los que usa el implante del host comprometido para alcanzar tu infraestructura a través del perímetro.

- <mark style="background: #ADCCFFA6;">**HTTP(S)** es el canal por defecto en casi toda operación</mark>: se mezcla con el tráfico web legítimo, atraviesa proxies corporativos y es trivial de poner detrás de un redirector o un CDN. Su debilidad es la inspección TLS y el *fingerprinting* del handshake (JA3/JA4) y del certificado.
- **DNS** es el canal de último recurso: lentísimo (los datos viajan troceados en subdominios y respuestas), pero <mark style="background: #FFB86CA6;">sale de redes donde solo el DNS tiene salida</mark> porque el resolver interno reenvía las consultas de tu dominio a tu servidor autoritativo. Hoy está muy vigilado: volumen anómalo de TXT, entropía alta en los subdominios y longitudes raras lo delatan.
- **mTLS** (TLS mutuamente autenticado) es el canal nativo de Sliver: cifrado fuerte con certificados por ambos lados, imposible de interceptar sin la clave. Su contrapartida: <mark style="background: #FF5582A6;">el handshake tiene un JARM/JA3S reconocible</mark> y escucha en un puerto propio que no se parece a tráfico web.
- **WireGuard** (también en Sliver) tuneliza el C2 dentro de una VPN WireGuard, dando una red virtual limpia entre implante y servidor. Rápido y cifrado, pero UDP y un puerto no estándar — fácil de bloquear en perímetros restrictivos.
- Variantes como **DoH/DoT** (DNS sobre HTTPS/TLS) o **ICMP** existen en algunos frameworks, pero son nicho.

# Canales P2P — entre implantes internos

No todo host comprometido puede (ni debe) hablar directamente con Internet. Los canales *peer-to-peer* encadenan implantes para que **un solo host con egress** saque a todos los demás.

- **SMB / named pipes** (solo Windows): un implante *hijo* en un host sin salida se comunica con un implante *padre* a través de un *named pipe* sobre SMB (puerto 445, que ya fluye en cualquier red Windows). Es el canal clásico del movimiento lateral. Su IOC es el **nombre del pipe** — los nombres por defecto de cada framework están firmados.
- **TCP**: un enlace directo implante-a-implante por un puerto arbitrario, para topologías internas donde SMB no encaja.

Estos canales son la base del [[18 - Pivoting P2P - TCP y named pipe|pivoting]] y se cruzan con [[07 - Pivoting y túneles.base|Pivoting y túneles]] del área de Pentesting.

# Cómo se elige

<mark style="background: #8000E1A6;">La regla es: enumera primero qué egress permite la red y adapta el canal a eso, no al revés</mark>. Si solo sale HTTPS por el proxy con inspección, necesitas un perfil HTTP creíble y quizá un dominio categorizado. Si no sale nada salvo DNS, pagas la lentitud del canal DNS. En hosts internos sin salida, P2P hacia un host pivote.

Los frameworks serios permiten **compilar varios canales en el mismo implante** y definir una estrategia de *fallback*. Sliver, por ejemplo, intenta por defecto una estrategia **secuencial** por orden de rendimiento (`mTLS → WireGuard → HTTP(S) → DNS`), cayendo al siguiente si el anterior falla, y admite estrategia **aleatoria** con `--strategy r`. Así un bloqueo puntual de un canal no mata el implante.

# La superficie de detección, por canal

Cada canal deja una huella distinta, y conocerla es lo que separa operar de que te cacen:

| Canal | Qué lo delata |
| - | - |
| HTTPS | `JA3`/`JA4` del cliente, JARM del servidor, URIs/User-Agent del perfil, beaconing temporal |
| DNS | Volumen de consultas, entropía/longitud de subdominios, tipos raros (TXT/NULL) |
| mTLS | JARM/JA3S del listener, puerto no web, certificado |
| WireGuard | UDP a puerto no estándar, *handshake* WG reconocible |
| SMB (P2P) | Nombre del *named pipe*, conexiones 445 laterales inusuales |

El tratamiento a fondo de esto —y de `JA4+`/JARM como técnica de caza— está en [[10 - Cómo se detecta un C2]] y se apoya en [[06 - tlsx - inteligencia desde TLS|tlsx]]. La personalización de cada transporte en Sliver vive en [[05 - Transportes C2 - mTLS y WireGuard]], [[06 - Transporte C2 - HTTP(S) y el perfil http-c2]] y [[07 - Transporte C2 - DNS y canaries]].

> [!info]+ Fuentes
> [Sliver Docs — Getting Started (connection strategy)](https://sliver.sh/docs?name=Getting+Started); [FoxIO — JA4+ network fingerprinting](https://github.com/FoxIO-LLC/ja4); [Immersive Labs — *Detecting and decrypting Sliver C2*](https://www.immersivelabs.com/blog/detecting-and-decrypting-sliver-c2-a-threat-hunters-guide/). Consultadas 2026-11-23.
