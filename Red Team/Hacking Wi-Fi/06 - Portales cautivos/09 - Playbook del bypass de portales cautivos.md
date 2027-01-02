---
tags:
  - Wi-Fi/Portales-Cautivos
  - Pentesting/Explotacion
  - Tipo/Playbook
Descripción: "El procedimiento contra un portal cautivo: inventariar el jardín vallado, atacar la lista de permitidos y no el formulario, y reportar el aislamiento antes que el portal"
Fecha de actualización: 2027-01-02
Nota previa: "[[08 - Arsenal del bypass de portales]]"
Nota siguiente:
Area: "[[Portales cautivos.base|Portales cautivos]]"
---

<mark style="background: #ADCCFFA6;">Un portal cautivo no es una página web: es una regla de cortafuegos con una página web delante</mark>. El formulario que ve el usuario solo sirve para que algo, en otro sitio, añada su dirección a una lista de permitidos. Atacar el portal es casi siempre atacar esa lista — y confundir las dos cosas es por lo que se pierden horas buscando SQLi en un login que no decide nada.

> [!important]+ Las tres reglas de este procedimiento
> **1 · El identificador de la sesión es la MAC.** En el 90 % de los despliegues, a veces con la IP como refuerzo. <mark style="background: #FFB86CA6;">La autorización no está ligada a ninguna credencial ni a ninguna clave, sino a un campo de 6 bytes que el cliente escribe él mismo en cada trama</mark>. Por eso el primer ataque cuesta dos comandos.
>
> **2 · El inventario del jardín vallado va antes que cualquier intento.** Ningún portal puede bloquearlo todo, porque entonces él mismo sería inalcanzable. Qué protocolos, puertos y destinos atraviesan sin autenticar decide qué familia es viable y en qué orden — y se obtiene en menos de un minuto con un guion.
>
> **3 · En el informe, el aislamiento manda sobre el portal.** <mark style="background: #8000E1A6;">Un portal inexpugnable sobre una red plana sigue siendo un riesgo crítico; un portal débil sobre una red bien segmentada no lo es</mark>. Saltarse el de una cafetería es anecdótico; saltarse el de una red de invitados que comparte infraestructura con la corporativa no lo es.

```mermaid
flowchart TD
    A["Asociarse: red abierta u OWE"] --> B["Guion de recon:<br/>DNS, ICMP, IPv6, egress,<br/>clientes, jardín"]
    B --> C{"¿IPv6 nativo<br/>sin filtrar?"}
    C -->|"Sí"| Z["Bypass completo:<br/>hallazgo de severidad alta<br/>antes de empezar"]
    C -->|"No"| D{"¿443 libre a<br/>cualquier destino?"}
    D -->|"Sí"| Y["Ya hay salida:<br/>no hay nada que hacer"]
    D -->|"No"| E["1 · Suplantar MAC de<br/>un cliente AUSENTE"]
    E -->|"200 sin redirección"| W["Bypass conseguido"]
    E -->|"302 al portal"| F{"¿El portal<br/>reaparece pese<br/>a la MAC?"}
    F -->|"Sí: hay cookie"| G["4 · Secuestro de sesión:<br/>leer el aire u ARP poisoning"]
    F -->|"La MAC no valía"| H{"¿Fallos de lógica<br/>del NAS?"}
    H -->|"IP directa, puertos no-HTTP,<br/>segunda IP, DNS externo"| W
    H -->|"Nada"| I{"¿Canal de salida<br/>en el recon?"}
    I -->|"DNS externo o recursivo"| J["2 · iodine, con el<br/>resolvedor más directo"]
    I -->|"Solo ICMP grande"| K["2 · ptunnel-ng"]
    I -->|"Ninguno"| L["3 · Atacar la aplicación<br/>del portal"]
    J --> W
    K --> W
    L -->|"Ejecución en el AP"| M["Ya no es bypass:<br/>es salto de segmentación"]
    G --> W
```

# Señales

| Señal literal | Qué significa | Acción |
| - | - | - |
| `200` sin redirección en `http://neverssl.com/` | <mark style="background: #FFB86CA6;">Bypass conseguido</mark> | `neverssl.com` existe para esto: HTTP plano y sin HSTS, nada impide ver la interceptación |
| `302` al portal | La MAC no estaba autorizada, o el portal usa MAC **+** IP | Prueba otra MAC, o fija una IP distinta de la del dueño |
| `200` pero con el HTML del portal | Portal que **no redirige, inyecta** | El estado no está solo en el cortafuegos |
| El portal reaparece aunque la MAC abra el paso | Estado en una **cookie** del navegador, además de en el NAS | Lo habitual en hoteles de cadena: toca capturar también la cookie |
| `ping6` responde sin haber tocado el portal | <mark style="background: #FF5582A6;">El control de acceso solo cubre IPv4</mark> | Bypass completo y hallazgo de severidad alta. **Tres comandos y casi nadie los ejecuta** |
| `dig @1.1.1.1 prueba-$(date +%s).midominio.net` llega a tu autoritativo | Canal bidireccional hacia fuera **y directo** | Es la consulta que decide si hay túnel DNS, y si es por recursión o sin pasar por el portal |
| Solo resuelve el dominio del portal | Portal bien configurado | La familia de túneles DNS está cerrada: sigue por otra vía |
| `iodine` entra en **modo UDP crudo** | <mark style="background: #FF5582A6;">El portal permite UDP arbitrario al 53 de cualquier host</mark> | Hallazgo mucho más grave que el túnel en sí. Para medir el canal DNS puro, fuérzalo con `-r` |
| `ping -s 1400` pasa pero `-s 56` es lo único permitido | El túnel ICMP con 56 bytes de carga es inusable | Comprobar el tamaño aceptado forma parte del recon, no del montaje |
| Un `200` donde esperabas un `302` contra una **CDN** | Destino permitido por rango de IP | Si el jardín permite un rango entero de Cloudflare, **cualquier dominio detrás de esa IP queda permitido**, el tuyo incluido |
| `kali` en la lista de clientes del AP | El `hostname` del DHCP por defecto | `dhclient -H "iPhone-de-Ana"`: el descuido clásico, una línea de arreglo |
| Reasociaciones repetidas del mismo cliente | <mark style="background: #FF5582A6;">Copiaste la MAC de un dispositivo **presente**</mark> | Bucle de expulsión mutua: el usuario ve su Wi-Fi caerse y llama a soporte. Es la forma más rápida de que te descubran |
| `comm -23 t1.txt t2.txt` devuelve MAC | Dispositivos que estaban y ya no están | **El candidato ideal**: sesión abierta en el NAS y nadie compite por ella |
| OUI de Brother, HP, Canon, Epson, Axis | Impresora o cámara | Autorizadas, no se mueven, nadie las mira: el mejor objetivo |
| OUI de Apple o Samsung | Es un teléfono | Se irá pronto: la sesión robada dura minutos |
| MAC con bit local a 1 | Es una MAC aleatorizada de cliente moderno | Una MAC **sin** el bit local y con un OUI inventado es hoy **más** sospechosa que una aleatoria bien formada |
| `mac=3C-22-FB-…&uamip=…&challenge=…` en la URL del portal | <mark style="background: #8000E1A6;">El NAS manda la identidad del cliente en claro, en la propia URL</mark> | Cada parámetro es un campo a manipular: `mac` es la que se autorizará, `uamip` es a dónde el portal manda la confirmación |
| Un `if (pass == "…")` o un hash en el HTML del portal | La comprobación está en el **cliente** | El fallo más frecuente en routers domésticos y hoteles pequeños: `curl` al HTML y `grep` |
| Un endpoint `/cgi-bin/auth` que acepta `action=authorize&mac=…` | No comprueba de dónde viene la petición | Autoriza cualquier MAC sin credencial ninguna |
| Una consulta DNS de tu dominio tras inyectar en un campo | <mark style="background: #FF5582A6;">Ejecución de comandos en el AP</mark> | El canal DNS está abierto por definición en un portal, lo que lo hace el detector fuera de banda perfecto |
| `/etc/config/wireless` legible por LFI | Las **PSK de todos los SSID, en claro** | La de la red corporativa suele estar en el mismo fichero que la de invitados |
| Consultas de tipo `NULL` o `PRIVATE` | La firma más limpia que existe de túnel DNS | Ningún cliente normal las pide: **una sola basta para alertar**. `-Ttxt` cuesta la mitad del ancho de banda pero se mezcla |
| El relay DNS del propio AP como camino del túnel | El peor de los tres, y el que se usa por defecto | <mark style="background: #FFB8EBA6;">Cuantos menos saltos, casi el triple de subida</mark>: 131 kbit/s por el AP frente a 367 directo al DNS del operador |
| Un portal legítimo que va por **HTTP plano** | Clonable, y con la cookie en claro | Es un hallazgo reportable **por esto**, no por el cifrado en sí: el HTTPS del portal es la única defensa de usuario contra el clon |
| La red de invitados usa OWE | El tráfico está cifrado frente a terceros pasivos | <mark style="background: #FF5582A6;">No frente a un AP falso</mark>: OWE no autentica al AP. Recomendarlo cierra la escucha, no el evil twin |

> [!danger]+ Control de alcance
> Tres de las seis familias tocan a terceros o a infraestructura, y las tres necesitan autorización explícita. **El ARP poisoning redirige el tráfico de un usuario real**: si el reenvío falla, esa persona se queda sin conexión, y en la red de invitados de un hospital o un aeropuerto eso excede con mucho el alcance de una auditoría — <mark style="background: #FF5582A6;">hay que acordar a qué clientes se puede afectar</mark>, y por eso la suplantación de un dispositivo **ausente**, que no tiene esta pega, se prueba antes. **Atacar la aplicación del portal** es atacar un dispositivo de infraestructura con riesgo real de dejarlo inoperativo: la enumeración —versión, endpoints, credenciales por defecto, lógica de cliente— es segura; la inyección y los desbordamientos no, y piden una ventana y un procedimiento de recuperación acordados. Y **el evil twin contra una red de invitados es ingeniería social contra terceros** que no son empleados del cliente: en la UE entra de lleno en tratamiento de datos personales. Lo razonable es un objetivo controlado —cuentas de prueba, un grupo avisado— o demostrar que el portal se puede clonar **sin recoger nada real**: <mark style="background: #8000E1A6;">demostrar que el ataque es posible no requiere ejecutarlo contra personas</mark>, y el informe queda más sólido, no menos.

# Fase 1 · El inventario, antes de tocar nada

Qué red es (máscara, gateway —que suele ser también el NAS—, DNS asignado y tabla de vecinos), y después las cinco comprobaciones que deciden todo: DNS externo arbitrario, ICMP con carga grande, IPv6 nativo, barrido de egress **contra un host propio que escuche en todos los puertos** —no contra Internet al azar— y el jardín vallado dominio a dominio.

El RFC 8910 define opciones de DHCP y de RA para que el propio portal se anuncie, y el RFC 8908 una API: merece la pena mirarlas, porque dan la URL del portal sin navegar.

<mark style="background: #FFB86CA6;">Rellenar esa tabla antes de tocar nada es lo que convierte el bypass en un procedimiento y no en una serie de intentos</mark>, y su salida es la primera evidencia del informe:

| Comprobación | Habilita |
| - | - |
| DNS externo arbitrario | Túnel DNS directo |
| DNS recursivo del portal resuelve cualquier nombre | Túnel DNS por recursión |
| ICMP de 1400 B a host externo | Túnel ICMP |
| 443 libre a cualquier destino | Nada que hacer: ya hay salida |
| **IPv6 nativo** | Bypass completo |
| Clientes autorizados visibles | Suplantación de MAC |
| Portal con formulario propio | Ataque de aplicación |
| Jardín con rangos de CDN | *Relay* detrás de IP permitida |

> [!important]+ Los fallos de lógica que se prueban en cinco minutos
> Antes de montar nada, agota lo gratis: navegar a una **IP** en vez de a un nombre (¿el filtro es por DNS?), enviar tráfico a puertos **no-HTTP** (¿solo se intercepta el 80/443?), pedir una **segunda IP** por DHCP (¿hay límite de sesiones y es eludible?), y sobre todo **IPv6**. <mark style="background: #8000E1A6;">Muchos portales se implementaron antes de que IPv6 fuera habitual y solo aplican reglas sobre IPv4</mark>; si la red reparte direcciones y hay conectividad nativa, el portal no está interceptando nada y el hallazgo está escrito.

# Fase 2 · Suplantar a alguien autorizado

Dos comandos, y funciona en la mayoría de los despliegues comerciales. Lo que decide si el bypass dura cinco minutos o cinco horas no es la técnica, es **a quién se suplanta**: el candidato ideal es un dispositivo que estaba autorizado y ya no está presente —su sesión sigue abierta en el NAS y nadie va a competir por ella—, y se detecta comparando dos barridos de `arp-scan` separados por unos minutos. Después, impresoras y cámaras, que están autorizadas, no se mueven y nadie las mira.

Copiar la MAC de un cliente **presente** produce un bucle de expulsión mutua: el AP tiene una sola entrada en su tabla de asociación, el último en asociarse expulsa al anterior, y el legítimo reintenta y te expulsa a ti. Ninguno de los dos funciona, y es muy visible.

> [!warning]+ La ironía de la aleatorización de MAC
> Se introdujo para impedir el rastreo y ha hecho este ataque **más fácil**, no más difícil. <mark style="background: #FFB8EBA6;">Los portales ya no pueden aplicar heurísticas de OUI porque los clientes legítimos usan direcciones administradas localmente</mark>, y como un mismo teléfono cambia de MAC entre visitas, los sistemas que limitaban sesiones por dispositivo han tenido que relajarse. Una MAC aleatoria y bien formada —bit local a 1, multidifusión a 0— pasa hoy desapercibida donde antes no.

Y si forzar una IP distinta de la del dueño original funciona, el portal **no** está correlacionando MAC con IP: eso en sí es un hallazgo, porque significa que la sesión se identifica por un único campo falsificable.

Contra una red con PMF esto no funciona igual, y la razón es **SA Query**: el AP pregunta por el canal protegido existente si esa asociación sigue viva, y la respuesta válida del cliente real hace que rechace al suplantador. Ahí el vector correcto es otro.

# Fase 3 · Cuando el estado está en una cookie

Copiar la MAC abre el cortafuegos, pero cualquier petición HTTP sigue recibiendo el portal porque falta la cookie. El objetivo deja de ser la dirección y pasa a ser la sesión.

El dato que decide cómo: en una red **abierta** el tráfico 802.11 no está cifrado en absoluto, así que cualquiera en modo monitor lo lee sin estar asociado. <mark style="background: #FF5582A6;">Y la fila que la gente no espera es WPA2-PSK con la clave del cartel</mark>: que la red esté «cifrada» no protege a los clientes entre sí cuando todos comparten la contraseña — con el handshake de una estación capturado y la PSK conocida, `airdecap-ng` entrega su tráfico en claro, y la cookie del portal está ahí.

Antes de montar un MITM, prueba los fallos de implementación del propio portal, que son sorprendentemente comunes: reenviar el «logout» de otro cliente, **cambiar el parámetro `mac=` o `uamip=` de la URL de redirección**, pedir `/status` con la MAC de otro en una cabecera, o repetir una petición de autorización ya usada. El clásico de los portales UAM es el segundo: algunos usan el `mac` recibido como identidad sin volver a comprobarlo contra el NAS.

Y no te fíes de ninguna lista de cookies por producto: **captura la sesión de un cliente que acaba de autenticarse y mira qué cambia**. Esa es la diferencia entre adivinar y auditar.

# Fase 4 · Tunelizar por lo que no se puede cerrar

El portal necesita que el DNS funcione antes de autenticar, porque si no el cliente no puede ni resolver el nombre del propio portal. <mark style="background: #ADCCFFA6;">Eso deja abierto un canal de datos bidireccional que no se puede cerrar sin romper el servicio</mark>: lento, ruidoso en los registros y perfectamente funcional.

Dos optimizaciones que casi nadie aplica y que salen del propio README de `iodine`. La primera: **el dominio debe ser lo más corto posible**, porque resta del límite de 255 caracteres del nombre completo y por tanto del ancho de banda de subida — un `t1.ab.cd` rinde mucho más que `tunnel.midominioparapentesting.com`. La segunda, contraintuitiva: <mark style="background: #FF5582A6;">cuantos menos saltos de relay DNS, casi el triple de subida</mark>, y el relay del propio AP es el peor camino y el que se usa por defecto si no se especifica nada. Si el recon mostró que se puede consultar un resolvedor externo, hay que dárselo explícitamente.

Lo que cabe en ese ancho de banda: SSH interactivo cómodamente, SOCKS para texto con paciencia, C2 —es su uso clásico— y exfiltrar unos megabytes en minutos. Vídeo o un `scp` grande, no. Y un detalle que rompe planes: **lo que viaja por dentro del túnel es IPv4 solamente**, aunque el servidor escuche en ambas familias.

Si el DNS está cerrado pero el `ping` pasa —combinación más común de lo que parece—, `ptunnel-ng` es el túnel ICMP mantenido; `icmptunnel` está abandonado desde 2022 pese a sus 3,2k estrellas. Y conviene tener clara la diferencia con `dnscat2`: **`iodine` levanta una interfaz de red y tuneliza IP; `dnscat2` da una sesión de comando**. Para saltarse un portal y navegar, el primero.

Una vez el túnel está en pie hace falta un paso más que se olvida: abrir un SSH por encima y usar su SOCKS. <mark style="background: #8000E1A6;">Sin eso el túnel es una interfaz sin nada que la use</mark>.

# Fase 5 · El portal como aplicación web

Suele ser una aplicación web peor que la media, porque vive en el firmware de un router que se parchea cuando se actualiza el firmware —es decir, nunca—, está escrita en C o PHP antiguo sobre `lighttpd`/`busybox`, y nadie la considera «expuesta», así que no entra en el alcance de los escaneos del cliente.

El orden de ataque va de lo que cuesta un minuto a lo que cuesta una tarde: **lógica de autenticación en el cliente** → **parámetros de la redirección UAM** → **inyección de comandos** (fuera de banda, porque el portal rara vez devuelve la salida, y el canal DNS abierto es el detector perfecto) → **credenciales por defecto del panel** → SQLi, LFI y subida → CVE del firmware.

Entrar en el panel del AP es un hallazgo de severidad alta por sí solo: desde ahí se ve la configuración de todos los SSID, con las PSK en claro y el secreto del RADIUS. Y de la LFI lo que aporta valor es saber **qué leer**: `/etc/config/wireless` en OpenWrt, `/tmp/chilli.conf` para el secreto del RADIUS, `hostapd.conf` para `wpa_passphrase` y `sae_password`.

> [!important]+ El salto que cambia el informe
> <mark style="background: #FFB86CA6;">La caja que aplica la separación entre invitados y corporativa está, necesariamente, conectada a las dos</mark>. Comprometerla no es saltarse el portal: es saltarse la segmentación. Ese es el hallazgo que pasa el informe de severidad media a crítica, y el que justifica que el portal entre en el alcance de la auditoría.

# Fase 6 · Huella y reporte

El ruido no se mide en abstracto: depende por completo del despliegue. Lo que es invisible en el router de una cafetería es un ticket abierto en un controlador corporativo quince minutos después, porque ahí todo va al SIEM con retención.

La suplantación de MAC de un ausente es casi invisible porque **no genera ninguna señal nueva**: una MAC autorizada enviando tráfico es exactamente lo que el portal espera ver. La única anomalía posible es temporal —una sesión que «revive» tras desconectarse el dispositivo—, y detectarla exige correlacionar presencia física con actividad de red, que casi ningún despliegue hace. En el otro extremo, el túnel DNS tiene la firma más fuerte del repertorio: volumen, longitud de nombres cercana al máximo, entropía alta en las etiquetas, y sobre todo el tipo de registro.

Para el informe, el orden correcto de las recomendaciones es **primero el aislamiento, después el portal**, y hay seis observaciones que van escritas aunque no se pidan: el portal solo identifica por MAC (causa raíz de la mitad del repertorio) · el DNS resuelve cualquier dominio sin autenticar · no hay aislamiento de clientes · el portal va por HTTP · las sesiones no caducan al desasociarse el cliente · **IPv6 sin filtrar**.

La medida que de verdad cierra la familia de túneles es estructural y casi nadie la aplica: <mark style="background: #8000E1A6;">un resolvedor que solo responda al dominio del portal y devuelva `NXDOMAIN` para todo lo demás mata el vector entero, y no rompe el portal</mark>. Y la que convierte un hallazgo crítico en uno anecdótico es el aislamiento real de la VLAN de invitados — sin ruta hacia la corporativa, sin compartir controlador, sin el AP en ambas VLAN sin segmentación. Entonces saltarse el portal solo da Internet gratis, que es un problema comercial y no de seguridad.

## Límites de alcance

Este playbook cubre el bypass: el portal es del cliente. **Montar** un portal para phishing es el ataque contrario y vive en [[07 - Portales hostiles y entrega de carga]] y en [[12 - Playbook del evil twin]]. La evasión de perímetro en general —egress filtering, C2 por DNS— es una disciplina propia en [[03 - Egress filtering - por dónde se sale]] y [[03 - DNS tunneling y multiplexado de C2]]; aquí solo se cubre lo específico del portal. El salto desde la red de invitados hacia la corporativa está en [[02 - Redes guest y portales cautivos]].

# Criterio de abandono

1. **443 libre a cualquier destino.** Ya hay salida: no hay bypass que hacer, solo un hallazgo que escribir.
2. **IPv6 nativo sin filtrar.** El bypass está completo antes de empezar; seguir probando familias es tiempo perdido.
3. **El DNS solo resuelve el dominio del portal y el ICMP no pasa.** La familia de túneles está cerrada de verdad: no insistas con tipos de consulta ni con dominios más cortos.
4. **802.1X en la red de invitados, o MAB con certificado.** No hay bypass por MAC, y el resto del repertorio depende de estar asociado sin autenticar.
5. **No hay clientes autorizados visibles.** Sin nadie a quien suplantar ni sesión que secuestrar, la mitad del procedimiento no aplica — y `arp-scan` no inventa hosts.
6. **El ARP poisoning no está autorizado y la MAC no basta.** Criterio contractual: sin acuerdo sobre a qué clientes se puede afectar, esa rama no existe.
7. **La inyección contra el portal no está en el alcance.** La enumeración sí; la explotación no. Documenta la superficie y para.
8. **La VLAN de invitados está realmente aislada.** Entonces el bypass es un problema comercial: cierra el hallazgo con la severidad que le corresponde y dedica el tiempo a otra cosa.
9. **Ya tienes salida.** Con el túnel en pie o la MAC heredada, el hallazgo está demostrado. Exfiltrar volumen por un canal DNS solo añade la firma más detectable del repertorio.

> [!info]+ Las notas que sostienen cada fase
> **Dónde vive el control y las seis familias**: [[00 - Anatomía de un portal cautivo]] · **El inventario que decide todo**: [[01 - Reconocimiento del jardín vallado]] · **El bypass de dos comandos, y a quién suplantar**: [[02 - Suplantación de MAC de un cliente autorizado]] · **Cuando el estado está en una cookie**: [[03 - Secuestro de la sesión de un cliente]] · **`iodine`, `ptunnel-ng` y el rendimiento real**: [[04 - Túneles sobre lo que el portal deja pasar]] · **El portal como aplicación, y qué leer con una LFI**: [[05 - Ataques directos a la aplicación del portal]] · **Clonarla, y por qué cambia el objetivo**: [[06 - Evil twin contra una red con portal]] · **Qué registra cada despliegue y el ruido por familia**: [[07 - Detección y evasión en redes con portal]] · **El set mínimo y el guion de recon**: [[08 - Arsenal del bypass de portales]]
>
> **Transversales**: [[02 - Redes guest y portales cautivos]] · [[03 - Egress filtering - por dónde se sale]] · [[03 - DNS tunneling y multiplexado de C2]] · [[01 - ARP poisoning]] · [[08 - OWE - la arquitectura de Enhanced Open]] · [[09 - Reconocimiento y suplantación de OWE]] · [[04 - Los límites reales de PMF]] · [[05 - MacStealer y el aislamiento que no aísla]] · [[09 - Bypass de autenticación - modificación de parámetros]] · [[08 - Bypass de autenticación - acceso directo]] · [[07 - Portales hostiles y entrega de carga]] · [[12 - Playbook del evil twin]]
