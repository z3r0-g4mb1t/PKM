---
tags:
  - Proyectos
  - Go
  - Pentesting
  - Tipo/Proyecto
Descripción: "Proxy y resolver que rechaza en línea cualquier destino fuera del alcance firmado — el cinturón de seguridad contra el incidente más caro de un engagement"
Fecha de actualización: 2026-12-28
Nota previa: ""
Nota siguiente: "[[01 - Registro de operación a prueba de manipulación]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 1
Esfuerzo: 1-2 semanas
Lenguaje: Go
---

**Nombre propuesto**: `scopeguard`

El alcance de un engagement vive en un PDF firmado y en la cabeza del operador. Las herramientas no saben nada de él: `nmap` acepta el CIDR que le escribas, `ffuf` sigue el `Location` a donde le lleve, y una wordlist de subdominios resuelve alegremente al CDN de un tercero que nadie autorizó. <mark style="background: #FFB86CA6;">Tocar un sistema fuera de alcance es el incidente que termina un engagement</mark>, y en España encaja directamente en el `art. 197 bis CP` — la autorización del cliente no cubre a la infraestructura del vecino. En bug bounty el coste es distinto pero igual de real: un reporte contra un activo fuera del programa se cierra como *out of scope* y, si molestó a alguien, cuesta la cuenta.

Este es el proyecto más sencillo del catálogo y probablemente el que más veces te va a salvar.

# El problema que resuelve

El fallo nunca es malicioso, es de dedo: un `/16` donde iba un `/24`, un rango heredado de un engagement anterior, un `robots.txt` que apunta a un dominio corporativo distinto. Los controles actuales son **procedimentales** (leerse el RoE, tener cuidado) y por eso fallan bajo presión. Lo que falta es un control **técnico en línea**: algo que esté entre tus herramientas y la red, y que <mark style="background: #ADCCFFA6;">no deje salir un solo paquete hacia un destino que no esté en el alcance declarado</mark>.

# Alcance del proyecto

Un demonio que expone tres superficies —**proxy SOCKS5**, **proxy HTTP/CONNECT** y **resolver DNS**— y valida cada destino contra un fichero de alcance declarativo antes de reenviar nada. Las herramientas se configuran una vez contra él y se olvidan del tema.

El fichero de alcance es el corazón del diseño: un YAML versionable que se genera del RoE y se guarda con las evidencias del engagement.

```yaml
engagement: ACME-2026-Q3
ventana:
  desde: 2026-08-10T09:00:00+02:00
  hasta: 2026-08-24T20:00:00+02:00
incluir:
  - 10.20.0.0/16
  - "*.acme-corp.com"
  - 203.0.113.0/24
excluir:                      # gana siempre sobre incluir
  - 10.20.99.0/24             # entorno de producción de nóminas
  - "vpn.acme-corp.com"
puertos_prohibidos: [3389]    # RDP fuera del alcance por RoE
```

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| --- | --- |
| Validación en dos tiempos (nombre → IP resuelta) | Un dominio autorizado puede resolver a una IP de terceros; validar solo el nombre no basta |
| Precedencia estricta de `excluir` | Las exclusiones del RoE son las que tienen consecuencias legales; nunca deben poder solaparse por un `incluir` más ancho |
| Ventana temporal | Fuera del horario autorizado, todo denegado. Evita el clásico "se me quedó el escáner corriendo el fin de semana" |
| Modo `--dry-run` y modo `--enforce` | Arrancar auditando (ver qué se saldría) antes de bloquear, sin romper el flujo de trabajo el primer día |
| Registro de denegaciones | Cada intento bloqueado, con timestamp y proceso origen. Es la prueba documental de diligencia si el cliente pregunta |
| Aviso de rangos de terceros | Cruzar el alcance contra los rangos publicados de AWS, Azure, GCP y Cloudflare y avisar: <mark style="background: #FF5582A6;">una IP elástica del cliente sigue siendo infraestructura del proveedor</mark>, y probarla suele requerir su autorización aparte |

# Funcionalidades secundarias

- **Generación del alcance desde el programa de bug bounty**: consumir el JSON de alcance de HackerOne o Bugcrowd y emitir el YAML, en vez de transcribirlo a mano. La transcripción manual del alcance es, precisamente, el paso donde se cuela el error de dedo.
- **`scopeguard explain <destino>`**: por qué un destino concreto pasa o no pasa, con la regla exacta que decidió y el orden de evaluación. Es la diferencia entre un control que el operador respeta y uno que acaba desactivando porque «no entiende por qué me bloquea».
- **Expiración programada**: al llegar el final de la ventana, el guardián pasa a `deny-all` y lo anuncia por su log, en vez de limitarse a rechazar en silencio.
- **Export del registro de denegaciones** a Markdown firmado, directo a la sección de diligencia del informe.
- **Perfil de preflight**: antes de empezar, verificar que las herramientas del arsenal están efectivamente configuradas contra el guardián y no apuntando a la red directa. Un guardián que nadie usa es decoración.

# Casos de uso y actores

**Actores:**

- **Pentester en engagement con alcance acotado**, que es el caso canónico: un rango concreto, exclusiones con consecuencias legales y una ventana horaria.
- **Bug hunter** sobre un programa con alcance amplio y lleno de *wildcards*, donde el riesgo no es el dedo sino la ambigüedad del `*.ejemplo.com` que resuelve al SaaS de un tercero.
- **Lead de un equipo de varios operadores**, donde el alcance tiene que ser el mismo para todos y no la interpretación de cada uno.
- **Operador de un agente autónomo de pentesting**, el caso nuevo: el *scope drift* de un agente LLM se ataca exactamente así, interceptando HTTP y DNS y rechazando lo no aprobado.

**Casos de uso:**

- Lanzar un `nmap` con un `/16` que contiene una exclusión del RoE y que solo toque lo autorizado, sin tener que reescribir el comando.
- Correr un `ffuf` que sigue redirecciones sin que una de ellas lleve al dominio corporativo que no está en el contrato.
- Demostrar diligencia: el cliente pregunta si se tocó un sistema y hay un registro de denegaciones que lo responde.
- Arrancar un engagement en `--dry-run` durante el primer día para descubrir cuántas veces la pipeline *habría* salido del alcance, que suele ser el dato más incómodo del proyecto.

# Qué existe ya y dónde se queda corto

No hay una herramienta consolidada para esto — es un hueco real, no una idea que otros ya cubrieron. Lo que existe son piezas sueltas:

- Los **matchers de scope de bug bounty** (los que consumen el JSON de programas de HackerOne o Bugcrowd) resuelven la parte de *decidir* si algo está en alcance, pero son bibliotecas de filtrado offline: no interceptan tráfico.
- **Burp Suite** tiene *Target scope* y sabe restringir su propia actividad, pero solo cubre lo que pasa por Burp. `nmap`, `netexec`, `nuclei` o un script propio se lo saltan por completo.
- El nicho donde más se ha escrito últimamente es el de los **agentes de pentesting con IA**, donde el *scope drift* (que el agente se vaya del objetivo por su cuenta) se ataca precisamente así: interceptando HTTP y DNS y rechazando lo no aprobado. Es la misma idea aplicada a un operador distinto — y una extensión natural del proyecto.

# Lo que la defensa de 2026 te va a romper

Aquí «la defensa» no es el equipo azul del cliente: es el **stack de privacidad de internet**, que durante los últimos tres años se ha dedicado sistemáticamente a cegar a los intermediarios de red. Y un guardián de alcance *es* un intermediario de red. Cuatro cosas rompen el diseño de proxy + resolver tal y como está planteado:

- **ECH cifra el `ClientHello` entero, SNI incluido** (ya **RFC 9849**, Proposed Standard de marzo de 2026). Si la validación del proxy se apoya en leer el nombre del destino en el handshake, con ECH deja de verlo. El despliegue real sigue concentrado —una medición de IFIP Networking 2026 lo cifra en torno al millón de despliegues activos, el 99,99 % de ellos bajo Cloudflare—, pero el diseño correcto no depende del SNI: <mark style="background: #8000E1A6;">la decisión se toma sobre el destino que la herramienta pidió en el `CONNECT` o en el SOCKS5, no sobre lo que se pueda espiar del TLS</mark>. Esto es una virtud del diseño actual; hay que escribirla y no perderla.
- **DoH y DoT dentro de la propia herramienta esquivan el resolver.** Este es el grande, y la nota original no lo veía. El control depende de que el resolver del guardián sea el **único** que las herramientas usan — pero `nuclei` y `httpx` aceptan resolvers propios por flag, un `chromedp` arrastra el DoH de Chrome, y cualquier cliente Go que use una librería DoH ignora `/etc/resolv.conf` sin avisar. <mark style="background: #FF5582A6;">Un solo binario con DoH propio convierte el control en un adorno</mark>, y el fallo es silencioso: no hay denegación que registrar, simplemente el tráfico no pasó por ahí.
- **QUIC y HTTP/3 son UDP, y un proxy clásico no los lleva.** `CONNECT` tuneliza TCP; SOCKS5 tiene `UDP ASSOCIATE` pero su soporte es irregular en clientes y proxies. Hay dos comportamientos posibles y uno es benigno: Chromium **deshabilita QUIC** cuando se configura un SOCKS5 sin túnel UDP, y Firefox simplemente falla — en ambos casos la herramienta degrada a TCP y el guardián sigue viéndolo. El caso malo es el cliente que ante un proxy que no lleva UDP **conecta directo en silencio**, que es lo reportado del cliente SOCKS5 del sistema de Apple. La respuesta moderna es `CONNECT-UDP` (MASQUE), pero su adopción es incipiente; de momento, la decisión correcta es **denegar UDP por defecto y decirlo**, no fingir que se cubre.
- **Los rangos cloud rotan más rápido que el contrato.** Ya estaba en la nota y sigue siendo cierto, con un matiz que se ha agravado: la verificación de propiedad de una IP elástica tiene que hacerse en el momento del test, no al firmar.

> [!danger]+ El escalón que cierra el agujero del DoH
> Un proxy solo controla a quien decide usarlo. Si el requisito es de verdad *«no sale un paquete fuera del alcance»*, el control tiene que estar por debajo de la aplicación. En Linux eso es un programa eBPF de tipo `BPF_PROG_TYPE_CGROUP_SOCK_ADDR` enganchado a `cgroup/connect4` y `connect6`: se ejecuta en el `connect(2)` de cualquier proceso del cgroup, ve la dirección de destino real **después** de que la aplicación haya resuelto como le dé la gana, y devolver `0` bloquea la conexión. Las herramientas se lanzan dentro de un cgroup dedicado y <mark style="background: #FFB8EBA6;">ya no hay resolver propio que valga</mark>. En Windows el equivalente es la Windows Filtering Platform, que exige API en modo usuario o un driver de filtro — bastante más caro. Por eso el proxy sigue siendo la línea base portable y el hook de cgroup es el modo `--strict` opcional, no al revés.

# Por qué Go

Es el caso de libro del tramo Go: un **demonio de red** que tiene que estar levantado toda la jornada, atender conexiones concurrentes de media docena de herramientas y **vivir en la máquina desde la que se opera**, que a menudo es un *jump box* del cliente donde no vas a instalar un intérprete. El binario estático único no es comodidad, es requisito.

Además, `net/netip` da exactamente el tipo que este problema necesita —direcciones comparables, agnósticas de familia y sin asignaciones— y `go4.org/netipx` construye sobre él las operaciones de conjunto (unión, resta de prefijos, rangos arbitrarios) que son literalmente la semántica de `incluir` menos `excluir`. En Python eso se monta con `ipaddress` y bastante código a mano; aquí es la librería.

# Arquitectura

El núcleo es una **función pura**: dado un alcance y un destino, pasa o no pasa, con la razón. Todo lo demás —las tres superficies de entrada, el reloj, el log— entra por una interfaz, y eso es lo que permite probar la precedencia de reglas y la expiración de la ventana sin levantar un socket.

```mermaid
flowchart TB
  subgraph herr["Herramientas del operador"]
    T1["nmap · netexec"]
    T2["ffuf · nuclei · httpx"]
    T3["navegador · Burp"]
  end
  T1 & T2 & T3 --> ING
  subgraph ING["Superficies de entrada · adaptadores"]
    S1["Resolver DNS<br/>única fuente de resolución"]
    S2["SOCKS5<br/>RFC 1928"]
    S3["HTTP CONNECT"]
  end
  ING --> EV
  subgraph nucleo["Núcleo puro · sin red, sin reloj real"]
    EV["Evaluador de alcance<br/>Decidir(Alcance, Destino, Instante) Veredicto"]
    SET["IPSet: incluir − excluir<br/>netipx"]
    WIN["Ventana temporal<br/>Clock inyectado"]
    EV --- SET
    EV --- WIN
  end
  EV -->|"permitir"| FWD["Reenvío al destino"]
  EV -->|"denegar"| DENY["NXDOMAIN · SOCKS5 rechazo<br/>+ registro de denegación"]
  DENY --> LOG["slog JSON<br/>evidencia de diligencia"]
  FEED["Feeds cloud<br/>AWS · Azure · GCP · Cloudflare"] -.enriquece.-> EV
  STRICT["Modo --strict<br/>cgroup/connect4 eBPF"] -.segunda línea.-> FWD
```

La pieza que hay que diseñar bien es la **validación en dos tiempos**, y es donde vive el único bug interesante del proyecto: el resolver decide sobre el nombre, el proxy decide sobre la IP, y entre ambos no puede haber una resolución que el guardián no controle. La implementación que funciona es que el resolver **cachee su propia respuesta con el TTL** y el proxy consulte esa caché en vez de resolver otra vez.

# Stack de implementación (Go)

| Capa | Elección | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Direcciones y prefijos | `net/netip` | `netip.Addr`/`Prefix` son comparables, agnósticos de familia y sin asignaciones; IPv6 deja de ser un caso especial | `net.IP`/`net.IPNet` — slices de bytes, comparación por `Equal`, y el fallo de IPv6 es silencioso |
| Conjuntos de alcance | `go4.org/netipx` | `IPSetBuilder` con `AddPrefix`/`RemovePrefix` **es** la semántica `incluir − excluir`, con rangos arbitrarios y normalización | Lista de prefijos recorrida a mano — la precedencia de exclusión se implementa mal una vez de cada tres |
| Resolver DNS | `github.com/miekg/dns` | Estándar de facto; da control sobre el TTL de la respuesta, que es lo que cierra el TOCTOU | `net.Resolver` — no sirve para *servir* DNS, solo para consultarlo |
| SOCKS5 | Implementación propia sobre `net` | RFC 1928 son unos cientos de líneas y el guardián **necesita** engancharse justo en el paso de resolución de la dirección, que cualquier librería esconde | Librería de SOCKS5 genérica — oculta el hook que es el núcleo del proyecto |
| Modo `--strict` | `github.com/cilium/ebpf` | eBPF puro-Go, sin cgo: carga y engancha el programa `cgroup/connect4` desde el mismo binario | `bcc`/`libbpf` por cgo — rompe el binario único, que es la promesa del proyecto |
| Reloj | Interfaz `Clock` + `testing/synctest` | La ventana temporal es lógica de dominio y se prueba con reloj virtual, en microsegundos y sin *flakes* | `time.Now()` directo — obliga a `Sleep` en los tests y la cobertura de la ventana acaba desactivada |
| Config del alcance | `gopkg.in/yaml.v3` con validación estricta | Campos desconocidos = error. Un `excluír` mal escrito que se ignore en silencio es el peor fallo posible aquí | Parseo laxo — convierte una errata en una exclusión que no existe |
| Feeds cloud | `ip-ranges.json` (AWS), Service Tags (Azure), `cloud.json` (GCP), `/ips-v4` (Cloudflare) | Publicados por el proveedor, versionados y con fecha; se cachean y se declara la antigüedad | Base de datos de geolocalización — ni autoritativa ni actual |
| Trazas | `log/slog` JSON | El registro de denegaciones es evidencia ante el cliente, no depuración | `fmt.Printf` — no parseable, no exportable al informe |
| CLI | `spf13/cobra` | Subcomandos (`run`, `explain`, `verify`, `preflight`) y `--help` útil | Flags a mano — crece mal en cuanto hay cuatro modos |

# Plan de implementación por fases

1. **Núcleo de alcance y su suite (días 1-3).** El evaluador puro sobre `netipx`: precedencia de `excluir`, *wildcards* de dominio, puertos prohibidos y ventana temporal con `synctest`. Sin una sola línea de red. Al final de esta fase, `scopeguard explain` ya funciona sobre un YAML.
2. **Resolver DNS como única fuente de verdad (días 4-6).** Servidor `miekg/dns` que responde `NXDOMAIN` a lo que esté fuera, cachea con TTL y expone esa caché al resto del proceso. Es la fase que cierra el TOCTOU y por tanto la que convierte el proyecto en un control.
3. **SOCKS5 y CONNECT con validación en dos tiempos (días 7-10).** Las dos superficies de proxy consultando la caché del resolver, nunca resolviendo por su cuenta. UDP denegado explícitamente y registrado como tal.
4. **`--dry-run`, registro y feeds cloud (días 11-13).** Modo auditoría, registro de denegaciones legible por un cliente no técnico, aviso de rangos de terceros con fecha del feed.
5. **Endurecimiento y entregable (días 14+).** Modo `--strict` con el hook de cgroup en Linux, `preflight` para comprobar que el arsenal apunta al guardián, y el laboratorio reproducible con el test de bypass.

# Cosas a tener en cuenta

> [!warning]+ El TOCTOU del DNS es el fallo de diseño evidente
> Si validas el nombre y luego dejas que la herramienta resuelva por su cuenta, el control no existe: entre tu comprobación y la conexión real hay una resolución que no controlas. **El resolver tiene que estar dentro del guardián** y ser el único que las herramientas usan, devolviendo `NXDOMAIN` para lo que esté fuera de alcance. Es la diferencia entre un control y un adorno.

- **No es un control de seguridad, es un control de errores.** Un operador con permisos locales se lo salta en dos comandos, y está bien que así sea. Diseñar contra un atacante interno aquí es perder el tiempo y complicar la herramienta; el adversario es tu propio despiste a las 3 de la mañana.
- **IPv6 no es opcional.** Un objetivo con registro `AAAA` se sale del control si solo filtras IPv4, y es un fallo silencioso. En Go, usa `net/netip` (`netip.Addr`, `netip.Prefix`) en lugar del viejo `net.IP`/`net.IPNet`: es agnóstico de familia, comparable y sin asignaciones.
- **La resolución hay que cachearla con el TTL correcto**, porque un objetivo con DNS round-robin puede resolver a una IP autorizada y a otra que no lo esté. Ante ambigüedad, denegar y avisar — nunca "una de las dos vale".
- **Los rangos cloud caducan.** La IP elástica que hoy es del cliente mañana es de otro. Si el alcance se define por IP en cloud, la verificación de propiedad debe hacerse en el momento del test, no al firmar el contrato.
- **Fallar cerrado, pero decirlo.** Si el guardián no puede evaluar —feed cloud caído, YAML ilegible, reloj sin sincronizar— deniega y lo grita. Un control que ante la duda deja pasar no es un control; uno que deniega en silencio es un control que el operador acaba apagando.

# Dónde se tuerce

- **Se construye el proxy antes que el evaluador.** Es el orden tentador y el equivocado: el proxy es infraestructura y el evaluador es el proyecto. Si la fase 1 no deja `explain` funcionando sobre un YAML con reglas solapadas, lo que viene después es un túnel sin criterio.
- **Se añade interceptación TLS.** «Ya que paso el tráfico, lo inspecciono». Ahí deja de ser `scopeguard` y empieza a ser un Burp peor, con gestión de CA propia y un mes de trabajo adicional. La sección de fuera de alcance existe por esto.
- **Nadie lo usa.** El modo de fallo real de esta herramienta no es técnico: es que configurar seis herramientas contra el proxy es fricción, y a la tercera el operador tira directo. Por eso `preflight` y `explain` no son adornos — son lo que decide si la herramienta sobrevive al segundo engagement.

# Fuera de alcance

No es un proxy de interceptación (para eso está Burp), no reescribe tráfico y no hace `TLS MITM`. Solo decide *pasa* o *no pasa*. No es un firewall de host de propósito general ni pretende resistir a un operador que quiera saltárselo. Mantener ese alcance es lo que lo hace terminable en dos semanas.

# El entregable

**Criterio de terminado.** Un `nmap` con un `/16` que contiene rangos excluidos se ejecuta a través del guardián y **solo** toca lo autorizado, con cada denegación registrada y atribuida a su regla; el log es legible por un cliente no técnico; existe un test que demuestra que el bypass por resolución externa está cerrado; y el modo `--strict` caza además a un cliente con DoH embebido, mientras que el modo proxy lo declara explícitamente como no cubierto en vez de fallar en silencio.

**La métrica de impacto.** <mark style="background: #FF5582A6;">El número de conexiones que `--dry-run` habría dejado salir del alcance durante una pasada real de una pipeline de recon estándar</mark> (`subfinder → httpx → nuclei`) sobre un programa con *wildcards*. Es un dato propio, incómodo y concreto, y es exactamente el argumento del proyecto: si la pipeline que usa todo el mundo se sale del alcance N veces por pasada, el control procedimental no estaba funcionando. Si la cifra sale cero, el laboratorio está mal montado.

**El laboratorio.** Un `docker compose` con tres redes —alcance, exclusión del RoE y tercero— con un objetivo levantado en cada una, un servidor DNS que resuelve el dominio del cliente a las tres, y la pipeline de recon dentro de un contenedor. Los casos difíciles se plantan a propósito y van versionados: un nombre autorizado que resuelve a una IP excluida, un `CNAME` que salta al rango del tercero, un registro `AAAA` sin `A`, un round-robin que devuelve una IP buena y una mala, y un cliente con DoH propio.

**La demo.** No el `/16` mal escrito, que es obvio. Treinta segundos mostrando la herramienta con resolver propio que se salta el proxy sin dejar rastro, y el mismo caso bajo `--strict`, donde el hook de cgroup la bloquea en el `connect(2)` y la atribuye al proceso. El README abre con el problema: *el alcance de tu engagement vive en un PDF y tus herramientas no lo han leído*.

# Conexiones en el vault

El alcance y sus consecuencias legales están en [[03 - Pre-engagement I - contratos, NDA y scoping]] y [[01 - Marco legal y regulatorio del pentesting]]; las reglas de compromiso que traducen a `excluir` viven en [[04 - Pre-engagement II - RoE y kick-off]]. El registro de denegaciones alimenta el [[01 - Registro de operación a prueba de manipulación]], el siguiente proyecto, y ambos se integran en el [[14 - Orquestador de operación]], donde el guardián pasa a ser el servicio central. El filtro de alcance que consume el [[09 - Priorizador de superficie de ataque]] es este mismo. El contrato de ingeniería que firma el proyecto está en el [[35 - Estándar de ingeniería del catálogo Go]].

> [!info]+ Fuentes
> - PTES, [Pre-engagement Interactions](https://pentest-standard.readthedocs.io/en/latest/preengagement_interactions.html) — definición formal del alcance y las exclusiones (consultado 2026-08-04).
> - Aikido Security, [How Aikido Secures AI Pentesting Agents and Prevents Scope Drift](https://www.aikido.dev/blog/ai-pentesting-agent-security) — el patrón de interceptar HTTP y DNS para acotar un operador autónomo (2026).
> - Documentación de Go, paquete [`net/netip`](https://pkg.go.dev/net/netip) — tipos de dirección modernos frente a `net.IP`; y [`go4.org/netipx`](https://pkg.go.dev/go4.org/netipx) para las operaciones de conjunto.
> - IETF, [RFC 9849 — *TLS Encrypted Client Hello*](https://datatracker.ietf.org/doc/rfc9849/) (Proposed Standard, marzo 2026) — el cifrado del `ClientHello` completo y la pérdida de visibilidad del SNI para cualquier intermediario (consultado 2026-12-28).
> - ebpf.io, [`BPF_PROG_TYPE_CGROUP_SOCK_ADDR`](https://docs.ebpf.io/linux/program-type/BPF_PROG_TYPE_CGROUP_SOCK_ADDR/) — el hook `cgroup/connect4`/`connect6`, su semántica de retorno y el alcance por cgroup, que es la base del modo `--strict`.
> - Mozilla, [bug 1882018](https://bugzilla.mozilla.org/show_bug.cgi?id=1882018) y Apple Developer Forums, [*SOCKS5 proxies are never applied to QUIC*](https://developer.apple.com/forums/thread/850031) — los dos comportamientos posibles de un cliente QUIC ante un proxy sin túnel UDP: fallar, o conectar directo en silencio.
