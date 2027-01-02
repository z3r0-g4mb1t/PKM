---
tags:
  - Evasion
  - Escaneo/Redes
  - Pentesting/Enumeracion
  - Tipo/Playbook
Descripción: "El procedimiento de principio a fin para cruzar un perímetro moderno: perfilar antes de sondear, leer el silencio sin engañarse y elegir la capa correcta"
Fecha de actualización: 2027-01-02
Nota previa: "[[11 - Arsenal de evasión de perímetro]]"
Nota siguiente:
Area: "[[Evasión de perímetro.base|Evasión de perímetro]]"
---

Este bloque tiene un orden que casi nadie respeta, y el desorden es caro: <mark style="background: #ADCCFFA6;">el error más común del reconocimiento es **escanear primero y descubrir después que había un IPS**</mark>. Para entonces ya estás bloqueado, ya estás en el log y ya has quemado la IP. Lo que sigue es la secuencia que evita eso, y el criterio para decidir en cada bifurcación qué clase de evasión tiene sentido — o si tiene sentido alguna.

> [!important]+ Las tres reglas de este procedimiento
> **1 · Perfilar va antes de sondear, y preguntar va antes de perfilar.** En un pentest no ciego, <mark style="background: #8000E1A6;">la vía más eficiente para perfilar el perímetro es pedirlo</mark>: qué hay desplegado, si el IPS bloquea, si tu IP está en lista blanca, a quién avisar si te cortan. No es hacer trampa: es no gastar el presupuesto del cliente en averiguar por sondeo algo que él ya sabe.
>
> **2 · Deformar el paquete está muerto; mandar menos y parecerse a lo normal sigue vivo.** Las defensas pasaron de inspeccionar **forma** a inspeccionar **comportamiento**, y el comportamiento solo se disimula comportándose de otra manera. Toda la caja clásica —fragmentar, *decoys*, `--badsum`, flags huérfanos— se reconvirtió en **instrumental de diagnóstico**: sirve para saber qué tienes delante, no para atravesarlo.
>
> **3 · Ten un control positivo antes de interpretar un silencio.** Un puerto que sabes que responde, sondeado periódicamente. <mark style="background: #FF5582A6;">Si el control deja de responder no has descubierto una política restrictiva: te han cortado, y todo lo medido desde ese momento es basura</mark>.

```mermaid
flowchart TD
    A["Recon pasivo: Shodan, CT,<br/>cdncheck, JARM, ofertas de empleo"] --> B{"¿Web<br/>detrás de CDN/WAF?"}
    B -->|"Sí"| C["Buscar el ORIGEN real<br/>antes de tocar el WAF"]
    C -->|"Encontrado"| D["El WAF deja de existir:<br/>curl -H Host: contra la IP"]
    C -->|"No"| E["Calibrar el umbral<br/>y biseccionar payload"]
    B -->|"No / además"| F["Leer el camino:<br/>traceroute, drop vs reject"]
    F --> G{"¿Hay IPS<br/>en bloqueo?"}
    G -->|"Sospecha"| H["Provocar desde origen<br/>SACRIFICABLE y comprobar<br/>el acceso desde el otro"]
    G -->|"No"| I["Política de filtrado:<br/>-sA, firewalk, sondas de flags"]
    H -->|"Pierde acceso<br/>solo el sacrificable"| J["IPS confirmado:<br/>low-and-slow + narrow<br/>+ orígenes rotados"]
    H -->|"Ninguno pierde"| I
    I --> K["Contraste -sS vs -sA:<br/>¿reglas abiertas sin servicio?"]
    K --> L{"¿Dual-stack?"}
    L -->|"Sí"| M["IPv6: la política casi<br/>nunca replica la de IPv4"]
    L -->|"No"| N["¿Puerto de origen<br/>de confianza? 53, 20, 88"]
    J --> O["Ya dentro: probar EGRESS<br/>antes de necesitarlo"]
    M --> O
    N --> O
    O --> P{"¿Hay proxy/SWG<br/>obligatorio?"}
    P -->|"No"| Q["Elegir canal por<br/>'qué es esperable en este host'"]
    P -->|"Sí"| R["El canal se elige por<br/>'a qué SaaS permitido<br/>me puedo parecer'"]
    Q --> S["Blending: uTLS, dominio<br/>envejecido, jitter"]
    R --> S
```

# Señales

| Señal literal | Qué significa | Acción |
| - | - | - |
| `ICMP Administratively Prohibited` (tipo 3, código 13) | <mark style="background: #FF5582A6;">Confirmación explícita: hay una ACL y te la está diciendo</mark> | Es regalo y hallazgo a la vez: el perímetro revela la existencia y ubicación de sus ACL. Va al informe |
| Silencio total, sin `RST` ni ICMP | *Drop* silencioso: perímetro cuidado | Asume que el logging también es serio. No confundas «cuidado» con «ausente» |
| `-sS` dice `filtered` y `-sA` dice `unfiltered` | <mark style="background: #8000E1A6;">El firewall lo **permite** pero no hay servicio detrás</mark> | El hallazgo que buscas: regla abierta sin nada. Es la puerta que estará ahí cuando controles un host de ese segmento |
| Respuesta a `nmap --badsum` | Una pila real descarta un checksum inválido; esto no lo hizo | Prueba que hay un **inspector** en el camino, no un host. No evade nada: identifica |
| FIN/NULL/Xmas reportan «todo cerrado» contra Windows | La pila de Windows responde `RST` esté abierto o cerrado | <mark style="background: #FFB8EBA6;">No es «no encontré nada»: es un resultado positivo y falso</mark>. Identifica el SO antes de interpretar |
| Los saltos del traceroute cambian entre ejecuciones | ECMP o balanceo | El conteo de saltos deja de ser fiable, y con él el firewalking |
| El objetivo es el salto siguiente al filtro | No hay router detrás que expire el TTL | El firewalking **no va a funcionar**; no insistas, no es un fallo tuyo |
| Tu control positivo deja de responder | Te han bloqueado, hace algo de tiempo | Todo lo medido desde ese momento es ruido. Cambia de origen y **repite**, no interpretes |
| `cf-ray` · `x-akamai-*` · `x-sucuri-id` en las cabeceras | Cloudflare · Akamai · Sucuri | Determina qué evasión tiene sentido y cuál es perder el tiempo. Cuesta una petición |
| `curl portquiz.net:443` «funciona» | Puede estar hablando con el **proxy corporativo**, no contigo | <mark style="background: #FF5582A6;">Salir no es lo mismo que llegar</mark>: verifica que el byte aparece en **tu** listener, no que la conexión se establece |
| No hay *default route* a Internet desde el host interno | Egress con proxy obligatorio (Zscaler, Netskope, Prisma) | Un *reverse shell* a una IP cruda no sale. El canal tiene que hablar HTTP/S **a través del proxy**, `CONNECT` y autenticación NTLM/Kerberos incluidas |
| El dominio de tu redirector está «sin categorizar» | El SWG lo bloquea o lo marca solo por eso | <mark style="background: #FFB86CA6;">La reputación es un activo operativo</mark>: el dominio se registra con semanas de antelación y se hace categorizar |
| `tx.inbound_anomaly_score_threshold=5` en `crs-setup.conf` | Valor por defecto del CRS (saliente, 4) | Una sola regla CRITICAL (5) bloquea. **Dos NOTICE suman 4 y pasan**. No buscas «el payload que evade»: buscas descomponer el ataque en fragmentos que puntúen poco |
| El umbral está subido a 10 «para reducir falsos positivos» | Recomendación habitual de integradores | <mark style="background: #FF5582A6;">Hallazgo de severidad alta</mark>: la documentación oficial del CRS dice que subirlo *«permite que un número sustancial de ataques evadan el CRS»*. Redáctalo con los números |
| El despliegue está en Paranoia Level 1 | El valor por defecto, y casi nadie lo sube | PL1 son solo las reglas de altísima confianza: la superficie real es mucho menor que la teórica |
| El cuerpo grande de la petición pasa sin inspección | `SecRequestBodyLimit` y equivalentes | Casi todos los WAF dejan de mirar pasado cierto tamaño: *payload* al final de un cuerpo voluminoso |
| La regla cita `http.uri`, `http.header` | ***Sticky buffers***: el motor ya reensambló y normalizó | <mark style="background: #8000E1A6;">Es lo que mató las evasiones de los 2000</mark>: fragmentar, solapar o jugar con el TTL no cambia **nada** antes de esa comparación |
| `threshold: type threshold, track by_src, count N, seconds S` | Alerta **solo** al llegar a N en S segundos | Ahí vive el *low-and-slow*. Y `track by_src` es la razón de ser de la rotación: N conexiones desde 10 IPs son N/10 por contador |
| `threshold: type limit` (no `threshold`) | Agrupa las alertas pero **sigue detectando** | No te libras bajando el ritmo: se registra igual. Distinguir los dos tipos cambia la estrategia |
| `stream.reassembly.depth` alcanzado | Pasado cierto volumen el motor deja de inspeccionar el flujo | Es un parámetro de configuración, no una técnica: no se fuerza, se aprovecha si está bajo |
| Tu servidor de C2 tiene JARM conocido | Diez `ClientHello` a medida identifican la **pila TLS del servidor** | Cobalt Strike, Sliver, Havoc, Mythic y Metasploit por defecto están catalogados. <mark style="background: #FF5582A6;">Un perfil propio y un redirector son requisito previo, no refinamiento</mark> |
| Tu JA3/JA4 es el de la librería TLS de Go o de `python-requests` | Mandas un paquete perfectamente cifrado y cantas por **cómo** lo cifras | `uTLS` con `ClientHello` de Chrome o Firefox. Rotar la IP sin rotar esto no sirve de nada |
| El SWG intercepta pero tu máquina no tiene su CA | La interceptación necesita la CA en el *trust store* | <mark style="background: #FFB8EBA6;">Un pentester desde su propia máquina **no** sufre el MITM del SWG, pero sí el App-ID y el fingerprinting</mark>. Sitúa desde dónde operas antes de diseñar el canal |
| La app hace *pinning* o la categoría está excluida (banca, salud) | La inspección TLS se excluye por *pinning* y por privacidad | Esas categorías son un hueco estructural del despliegue |
| Tu túnel SSH/SOCKS por el 443 salta al instante | El NGFW lo marca como **discrepancia protocolo-puerto** | Salir por 443 ya no basta: tiene que **parecer** HTTPS. App-ID pregunta «¿qué eres?», no «¿por dónde vas?» |
| Montaste *domain fronting* y no enruta | Está mayormente muerto desde que CloudFront (2018), Google y Cloudflare forzaron `SNI == Host` | Su sucesor es **ECH**, que cifra el `ClientHello` incluida la SNI — pero depende del lado servidor, no lo activas tú |
| Escaneaste `-p-` y saltó una alerta inmediata y limpia | Pisaste un **honeypot** o un *canary token* | Nadie legítimo lo toca, así que un solo paquete es detección de alta confianza y sin falsos positivos |
| GuardDuty no ha generado `PortProbeUnprotectedPort` | El hallazgo <mark style="background: #FFB86CA6;">exige que tu IP figure como escáner conocido</mark> | Con infraestructura limpia no salta. No concluyas de su ausencia que no te han visto: los flow logs están ahí igual |
| Llevas horas a `-T0` en un pentest anunciado con plazo | Estás comprando un sigilo que nadie te pidió | Es malgastar el presupuesto. Escanea a ritmo normal y dedica el tiempo a explotar |

> [!danger]+ Control de alcance
> Tres puntos de este procedimiento necesitan permiso explícito y por escrito, y ninguno es obvio. **Provocar al IPS genera una alerta real en el SOC del cliente**: en un engagement anunciado no pasa nada, pero en un red team no anunciado es exactamente lo contrario de lo que quieres y puede activar la respuesta a incidentes y terminar el ejercicio. **Probar el egress implica sacar datos de la red del cliente hacia infraestructura tuya**; aunque sean datos de prueba, va autorizado y acotado en el RoE, y en bug bounty la exfiltración suele estar explícitamente prohibida. Y <mark style="background: #FF5582A6;">evadir sin permiso rompe el contrato aunque técnicamente puedas</mark>: si el cliente contrató un test **no evasivo**, la evasión no es un extra gratis. Sondear el perímetro de una organización sin autorización encaja en el **art. 197 bis CP**, y la evasión de controles agrava la lectura porque acredita intención. Detalle del marco en [[12 - Niveles de evasividad y testing dirigido por amenazas (TLPT)]] y [[01 - Reglas, legalidad y conducta]].

# Fase 0 · Todo lo que se puede saber sin tocar

Antes de generar un paquete, el recon pasivo ya responde media pregunta: qué puertos ve Shodan (si ve pocos, hay filtrado), si hay CDN y de quién, qué agrupa el JARM (delata balanceadores y terminadores), qué nombres tipo `vpn.`, `fw.`, `proxy.` aparecen en Certificate Transparency, y qué proveedor de correo hay detrás de los MX —que a menudo es el mismo del filtrado—.

Y la fuente que más rinde por unidad de esfuerzo no es técnica: <mark style="background: #8000E1A6;">una oferta de empleo del cliente nombrando su fabricante de firewall vale más que tres horas de sondeo</mark>, y no genera ni un paquete. «Buscamos ingeniero con experiencia en Palo Alto y CrowdStrike» es inteligencia de primer nivel.

# Fase 1 · Perfilar lo que hay delante

Si el objetivo es web, lo primero es saber si hay WAF, porque cambia toda la fase siguiente. `wafw00f` lo identifica con peticiones benignas, y las cabeceras hablan solas.

Después, leer el camino: dónde muere la traza (el último salto que responde suele ser el filtro), cuántos saltos hay detrás, qué dicen los PTR de los routers. Y la señal más barata de todas, **distinguir *drop* de *reject***: un `RST` puede ser puerto cerrado o firewall que rechaza; el silencio es filtrado deliberado; un ICMP que se identifica te está dando el mapa.

Inferir el IPS es la única parte deliberadamente ruidosa, y tiene una forma correcta: dos orígenes, uno **sacrificable** y otro que quieras conservar; provocas desde el sacrificable; compruebas desde el otro. <mark style="background: #FFB86CA6;">Si el sacrificable pierde el acceso y el otro no, hay IPS y bloquea por IP</mark> — y lo has averiguado quemando la IP que estabas dispuesto a quemar.

# Fase 2 · Reconstruir la política, no el inventario de puertos

Saber **qué** filtra el perímetro es distinto de saber qué puertos están abiertos. La ACL es una política, existe con independencia de los servicios, y conocerla vale para toda la fase posterior: dice por dónde podrás entrar, salir y moverte cuando tengas un punto de apoyo.

Tres sondas, en este orden y contrastadas entre sí, porque ninguna es concluyente sola: el **ACK scan** responde «¿filtrado o solo cerrado?»; el **firewalking** responde «¿qué dispositivo del camino lo filtra?» —convierte «hay filtrado» en «el salto 5 filtra 21-23 y el 7 filtra 25», que ya es arquitectura—; las **sondas de flags** responden «¿el filtro lleva estado?».

La respuesta a la tercera decide el resto del bloque: si las sondas huérfanas mueren en silencio mientras un `SYN` normal llega, el filtro es **con estado** y toda la familia de técnicas de deformación de paquete queda descartada de entrada.

> [!important]+ El silencio tiene cuatro causas y solo una es «bloqueado»
> El firewall lo descarta · el paquete **se perdió** y no hubo reintento (el fallo clásico de los escáneres con timeouts cortos) · **te bloquearon hace diez minutos** y todo lo posterior es silencio midas lo que midas · el **método no aplica** en ese camino. De ahí el control positivo de la regla 3, y el corolario: **repite las mediciones con otro origen y en otro momento**. Una política se confirma cuando dos orígenes independientes ven lo mismo.

# Fase 3 · Las dos vías que la gente olvida

**IPv6.** En una red *dual-stack* es muy frecuente que la política IPv6 no replique la de IPv4: las reglas se escribieron para IPv4 hace años, IPv6 se habilitó después y nadie duplicó la ACL. El resultado es un perímetro cuidadosamente cerrado por un lado y bastante abierto por el otro. <mark style="background: #ADCCFFA6;">No es exótico: es de las diferencias de política más rentables que quedan</mark>, y encontrarla es además un hallazgo excelente.

**Puerto de origen de confianza.** Sigue funcionando en firewalls con reglas perezosas que confían en el tráfico «de vuelta» de DNS (53), FTP-data (20) o Kerberos (88). Es lo único de la era clásica que aún cuela — y no por deformar el paquete, sino por explotar una regla mal escrita que sigue siendo mal escrita.

# Fase 4 · El egress, que se prueba antes de necesitarlo

Todo lo anterior mira hacia dentro. Esta fase mira hacia fuera, y es la que decide si tu shell conecta, si tu *beacon* llama a casa y si tu túnel funciona. El problema es tuyo, no del defensor: <mark style="background: #8000E1A6;">una vez ejecutas código en un host interno, el paquete que devuelve el control tiene que atravesar el perímetro de salida</mark>. Si está bien cerrado, tu RCE se queda mudo.

Casi todos los perímetros están duros por fuera y blandos por dentro, porque bloquear salidas rompe cosas legítimas y genera *tickets*. Ese descuido es tu vía de retorno — pero se comprueba, no se asume, y se comprueba **extremo a extremo**.

La jerarquía de canales no es la lista de puertos abiertos: 443 primero (casi siempre abierto y opaco salvo inspección), 53 después (sale aunque todo lo demás esté cerrado, porque resolver es obligatorio), 80, ICMP, y puertos altos directos como el más ruidoso. Pero <mark style="background: #FFB86CA6;">la regla real es salir por el puerto que más se parece al tráfico normal **de ese host**</mark>: un servidor web saliendo por 443 no llama la atención; una base de datos abriendo una sesión a una IP nueva por 8443, sí. El canal ideal no es el que está abierto, sino el que además es esperable en ese origen.

Y conviene decirlo explícitamente porque cambia la prioridad: <mark style="background: #FF5582A6;">el egress es **la casa del defensor**</mark>. Un escaneo entrante se pierde entre el ruido de Internet; una conexión saliente a un destino nuevo, periódica, con un fingerprint TLS que no es de navegador, destaca sobre una línea base conocida.

# Fase 5 · Contra el WAF: primero el origen

Un WAF en modo proxy solo protege el tráfico que pasa por él. Si el servidor de origen acepta conexiones directas desde Internet, **el WAF es decorativo** — y esa búsqueda va en paralelo a todo lo demás porque, si aparece, invalida el resto del trabajo contra el WAF.

Las vías, por rendimiento: Certificate Transparency (subdominios olvidados fuera del CDN), DNS histórico (registros A anteriores a la adopción), hash de favicon en Shodan/Censys, cabeceras de un correo transaccional, subdominios no-proxy (`mail.`, `dev.`, `staging.`) y errores de la aplicación que filtran hostname. La comprobación final es un `curl` con la cabecera `Host` contra la IP candidata: si responde la aplicación, el bypass está hecho.

Si no hay origen expuesto, el orden es calibrar el umbral —payloads de severidad creciente hasta ver dónde empieza a bloquear— y **biseccionar** el payload para saber qué fragmento concreto puntúa. Y si el WAF es duro, el sitio donde mirar es **lo que el WAF ni siquiera mira**: lógica de negocio, IDOR, control de acceso roto, condiciones de carrera. Todas esas peticiones son sintácticamente legítimas, y son las que más pagan.

> [!warning]+ El WAF también es un sensor
> Cada bloqueo es un evento con tu IP, tu User-Agent, tu huella TLS y el *payload* completo. <mark style="background: #FF5582A6;">Cien bloqueos del CRS son cien líneas de evidencia</mark> de que alguien prueba inyecciones desde tu infraestructura. Una campaña de fuzzing contra un WAF no es sigilosa por mucho que al final encuentres el bypass. Y vigila el *rate limiting*, que normalmente **no** depende del scoring: muchas peticiones bloqueadas disparan un bloqueo por reputación que te deja fuera horas.

# Fase 6 · Operar por debajo del umbral, y desde varios sitios

El *low-and-slow* es lo único de la era clásica que sigue funcionando, y funciona por una razón estructural: la detección por umbral es un problema de **tasa**, y a un detector de tasa se le gana bajando la tasa. Pero tiene un límite que produce falsa confianza: <mark style="background: #FF5582A6;">un NDR conductual no es un umbral</mark>, y un escaneo lento sigue creando la anomalía «este host ha hablado con 200 destinos con los que nunca habló», aunque tarde tres días.

Por eso la regla completa no es «lento», es **poco, contra poco, desde varios sitios y sabiendo ya qué buscas**: estrecho (lo que dispara al NDR es la cantidad de destinos nuevos, no la velocidad), distribuido, y precedido de recon pasivo para reducir las sondas activas al mínimo.

Las dos palancas se combinan **multiplicativamente**: esperar más baja la tasa, repartir el origen divide el contador `by_src`. Una sonda cada 15 segundos desde 8 orígenes rotados equivale, para ese contador, a una sonda cada dos minutos.

La infraestructura que lo sostiene es una arquitectura, no un truco: recon separado del C2 (el escaneo es lo primero que se detecta; si comparten IP, quemas el C2 al escanear), **redirectores** delante de todo lo que importa, y la asunción de que cada pieza externa acabará quemada. <mark style="background: #8000E1A6;">Lo que se quema es siempre la capa más externa y más barata</mark>.

# Fase 7 · Parecerse a lo legítimo

Contra DPI, inspección TLS y fingerprinting, la única evasión que queda es fundirse, en las tres dimensiones a la vez: **fingerprint de cliente** (`uTLS` construye un `ClientHello` idéntico al de un navegador), **destino** (dominio envejecido y categorizado, ECH donde exista) y **ritmo** (*jitter* amplio sobre un *sleep* largo, para romper la periodicidad que el SOC busca).

Contra Zeek, en concreto, **no hay evasión: hay coherencia**. No registra firmas, registra lo que ocurre; lo que se evade son las analíticas construidas encima, y eso se consigue haciendo que tus registros sean indistinguibles de los legítimos. La tríada que más implantes caza es <mark style="background: #FFB86CA6;">huella TLS que no casa con el agente declarado + destino sin categoría + intervalo regular</mark>, y las tres se arreglan con configuración, no con técnica.

El marco que ordena la decisión es la **Pirámide del Dolor leída desde el atacante**: si te detectan por IP o dominio, rotas en minutos; si te detectan por fingerprint o perfil, cuesta reconfigurar; si te detectan por TTP y comportamiento, tendrías que cambiar tu forma de trabajar. La conclusión que gobierna el bloque entero: **mantén al defensor detectándote por lo barato de rotar y no le regales nunca un indicador estable de la cima**.

Y una corrección de encuadre que cambia el cálculo: <mark style="background: #8000E1A6;">aunque nadie mire en el momento, los logs se retienen</mark>. Los flow logs, el NetFlow y el SIEM guardan meses, y en la nube la evidencia queda por defecto. Un *low-and-slow* que evadió la alerta en vivo sigue en los datos cuando el cliente mire atrás. **Asume análisis retrospectivo.**

## Límites de alcance

Este playbook cubre el perímetro **de red**. Atravesarlo te deja **delante** del EDR, no detrás: la evasión de endpoint es otro problema con otras herramientas, y empieza en [[00 - Anatomía de un EDR]]. Los túneles concretos (SOCKS, DNS, ICMP) y el pivoting posterior están en [[00 - Introducción al pivoting y los túneles]]; la velocidad y profundidad del escaneo, en [[12 - Arsenal de descubrimiento y escaneo]]; la evasión de WAF a nivel de payload en fuzzing web, en [[27 - Evasión en recon y fuzzing]].

# Criterio de abandono

1. **El ejercicio no es evasivo.** Criterio contractual y el primero de todos: si el cliente contrató un test anunciado con plazo, el sigilo es gasto sin entregable. Escanea a ritmo normal y dedica el tiempo a explotar.
2. **Encontraste el origen detrás del WAF.** Cierra la rama de calibración y bisección: ya no hay WAF que evadir.
3. **El filtro lleva estado.** Toda la caja de deformación de paquete queda descartada de entrada. No la recorras «por si acaso».
4. **El objetivo es el salto siguiente al filtro.** El firewalking no puede funcionar: no hay quien expire el TTL. No es un fallo de configuración tuyo.
5. **Tu control positivo cayó.** Para, cambia de origen y **repite**: cualquier conclusión sacada de ese tramo es inválida.
6. **El egress está cerrado de verdad y solo queda DNS.** Cambia de técnica antes que de intensidad: el túnel DNS es lento y ruidoso, pero sale de sitios de los que nada más sale.
7. **El WAF es duro y el origen no aparece.** Deja de pelear con el motor y busca lo que no mira: lógica de negocio, IDOR, control de acceso, carreras.
8. **Ya tienes la política documentada.** <mark style="background: #FFB86CA6;">El perfil del perímetro es contenido del informe, no solo insumo para tu siguiente comando</mark>. Reglas abiertas sin servicio detrás y una política IPv6 que no replica la de IPv4 son de los hallazgos con mejor relación impacto/coste de remediación que se pueden entregar.
9. **Pisaste un honeypot.** Asume detección de alta confianza y reevalúa el nivel de evasividad acordado antes de seguir.

> [!info]+ Las notas que sostienen cada fase
> **Qué hay delante y qué ve cada capa**: [[00 - El perímetro moderno - firewall, NGFW, IDS-IPS, NDR y WAF]] · **Perfilar antes de sondear, y la prueba del IPS con dos orígenes**: [[01 - Perfilar el perímetro antes de escanear]] · **ACK scan, firewalking, sondas de flags y leer el silencio**: [[02 - Descubrir la política de filtrado]] · **El lado que decide si tu C2 funciona**: [[03 - Egress filtering - por dónde se sale]] · **Por qué la caja clásica murió y qué queda como diagnóstico**: [[04 - Fragmentación y evasión a nivel IP y TCP]] · **App-ID, inspección TLS, JA4/JARM y blending**: [[05 - DPI, inspección TLS y blending de tráfico]] · **Infraestructura escalonada, redirectores y reputación**: [[06 - Rotación de origen e infraestructura sacrificable]] · **Las dos palancas del umbral y el límite del NDR**: [[07 - Low-and-slow y evasión de umbrales]] · **La narrativa del SOC y la Pirámide del Dolor**: [[08 - Cómo te ve el defensor]] · **Anomaly scoring, paranoia levels y las tres grietas**: [[09 - WAF por dentro - motores, reglas y anomaly scoring]] · **Anatomía de una regla y los sticky buffers**: [[10 - IDS, IPS y NDR por dentro - Suricata, Snort y Zeek]] · **El set por capa que evades**: [[11 - Arsenal de evasión de perímetro]]
>
> **Transversales**: [[12 - Niveles de evasividad y testing dirigido por amenazas (TLPT)]] · [[01 - Reglas, legalidad y conducta]] · [[04 - Pre-engagement II - RoE y kick-off]] · [[03 - Coordinación de operadores y deconflicting]] · [[11 - Detección y evasión del escaneo]] · [[01 - Frameworks de threat intelligence y la Pyramid of Pain]] · [[00 - Anatomía de un EDR]] · [[00 - Introducción al pivoting y los túneles]] · [[12 - Arsenal de descubrimiento y escaneo]] · [[27 - Evasión en recon y fuzzing]] · [[06 - Cómo redactar un hallazgo]]
