---
tags:
  - Proyectos
  - Hardware
  - Go
  - Redes-Empresariales
  - Pentesting/Enumeracion
  - Tipo/Proyecto
Descripción: "Deduce el régimen 802.1X de un puerto Ethernet —monitor, low-impact, closed o MACsec— sin transmitir una sola trama, y demuestra su propio silencio"
Fecha de actualización: 2026-12-28
Nota previa: "[[35 - Estándar de ingeniería del catálogo Go]]"
Nota siguiente: "[[37 - Notario de evidencia con raíz de confianza en hardware]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 1
Esfuerzo: 1-2 semanas
Lenguaje: Go
Coste: 70 $
---

**Nombre propuesto**: `tacet` — del término musical que indica a un instrumento que calle durante todo un movimiento.

Estás en una sala de reuniones del cliente con un RJ45 libre delante. La primera decisión del engagement interno es irreversible: <mark style="background: #FFB86CA6;">en el momento en que tu interfaz pide una IP, has anunciado tu MAC a un conmutador que quizá lleve seis meses perfilando todo lo que se conecta</mark>. Si el puerto está en modo cerrado, acabas de generar un evento de autenticación fallida con tu dirección. Si estaba en modo monitor, tenías barra libre y no lo sabías.

Toda la literatura de NAC —`nac_bypass`, `silentbridge`, Dolos Cloak— empieza *después* de esa decisión. `tacet` existe para la fracción de minuto anterior: <mark style="background: #FF5582A6;">el régimen de aplicación del puerto es deducible sin transmitir nada, y casi nadie lo deduce</mark>.

# El problema que resuelve

El reflejo de «enchufa y mira a ver» mezcla dos preguntas que tienen coste muy distinto. *Qué hay en esta red* es cara: exige hablar. *Qué se me permite a mí en este puerto* es gratis: la responde lo que el conmutador emite por su cuenta y lo que la red deja escapar en difusión.

La consecuencia práctica es que el pentester toma la decisión más cara del día —pedir DHCP— sin la información que la condiciona, y la toma siempre igual. Y el defensor sufre el problema simétrico: <mark style="background: #8000E1A6;">cree que su despliegue de NAC está en modo cerrado porque el proyecto se cerró hace dos años, sin haber verificado que las 400 bocas del edificio salieron de modo monitor</mark>. La boca de la sala de reuniones que nunca se migró porque tenía una impresora exenta es exactamente la que un auditor debería encontrar antes que un atacante.

# Lo que un puerto te cuenta sin que preguntes

Un puerto de acceso es sorprendentemente hablador. Esto es lo que llega solo, con el enlace levantado y sin dirección IP configurada:

| Fuente | Dirección destino / tipo | Qué revela |
| --- | --- | --- |
| EAPOL-Request/Identity | `01:80:C2:00:00:03`, EtherType `0x888E` | El autenticador tiene `dot1x` activo en la interfaz y te está invitando a identificarte, periódicamente |
| EAPOL-MKA | EtherType `0x888E`, *packet type* `0x05` | Hay **MACsec Key Agreement** corriendo: la parada en seco del proyecto |
| Tramas MACsec | EtherType `0x88E5` | El enlace ya está cifrado a nivel 2 |
| CDP | `01:00:0C:CC:CC:CC` | Modelo del conmutador, versión de IOS, `Port ID`, VLAN nativa, VLAN de voz, capacidades PoE |
| LLDP | `01:80:C2:00:00:0E` | Lo mismo en el mundo no-Cisco, más `System Description` y a veces el nombre del armario |
| DTP | `01:00:0C:CC:CC:CC` | El puerto negocia *trunk*: hay una conversación distinta que tener |
| STP / RSTP | `01:80:C2:00:00:00` | Quién es el *root bridge* y qué topología cuelga por encima |
| Difusión y multidifusión IP | ARP, mDNS, LLMNR, NBNS, DHCP, SSDP, WS-Discovery, RA de IPv6 | Rangos en uso, nombres de equipo, sistemas operativos, el router, el prefijo IPv6 |

El dato valioso no es ninguna de esas filas por separado: es **qué filas faltan**.

# El régimen de aplicación, y por qué es la única pregunta que importa

Cisco documenta el despliegue de ISE por fases, y cada fase deja una firma pasiva distinta. <mark style="background: #ADCCFFA6;">El discriminante es qué se escapa en ausencia de autenticación</mark>, y eso es observación pura:

| Régimen | Configuración | Firma pasiva | Qué significa para ti |
| --- | --- | --- | --- |
| Sin `dot1x` | — | Cero EAPOL, difusión completa | Puerto abierto; el riesgo es el perfilado, no la autenticación |
| **Monitor** | `authentication open` | EAPOL-Request/Identity **y** difusión completa | El conmutador autentica y registra, pero deja pasar todo pase lo que pase. Barra libre con auditoría |
| **Low-impact** | `authentication open` + ACL de preautenticación | EAPOL **y** una rodaja estrecha de difusión (típicamente DHCP, DNS, TFTP) | Pasas, pero solo por donde la ACL deja. Lo que *no* ves en difusión dibuja la ACL |
| **Closed** | Por defecto | EAPOL y **nada más** | Cero acceso hasta que ISE responda o expire. Pedir DHCP aquí es un evento con tu nombre |
| **MACsec** | 802.1AE + MKA | EAPOL-MKA y tramas `0x88E5` | Un dispositivo intermedio no puede inyectar sin las claves. Se acabó |

> [!warning]+ Un puerto callado no prueba nada, y esa es la decisión de diseño del proyecto
> Si a las tres de la mañana no hay nadie hablando en esa VLAN, la ausencia de difusión no distingue «modo cerrado» de «red vacía». <mark style="background: #FF5582A6;">La confianza del veredicto es función del tiempo de escucha, no una propiedad del puerto</mark>, y la herramienta tiene que reportarla como tal: «*régimen: cerrado · confianza: baja · 40 s de escucha, 0 tramas de difusión, se esperaba ≥1 ARP*». Es la misma disciplina del [[11 - Auditor de visibilidad de EDR]]: el nivel de confianza viaja con el dato o el informe miente por optimista.

# El problema de ingeniería de verdad: demostrar el silencio

Poner una interfaz en modo promiscuo no transmite. **El resto de tu sistema operativo sí.** En cuanto el enlace sube, Linux emite por su cuenta solicitudes de router IPv6, *Duplicate Address Detection*, y —si hay `avahi`, `systemd-resolved` o NetworkManager vivos— mDNS, LLMNR y peticiones DHCP. <mark style="background: #FFB8EBA6;">La promesa «no transmito» es exactamente el tipo de afirmación que un proyecto de portfolio hace de boquilla y nadie verifica</mark>.

Aquí no. El preflight de mudez es una fase con criterio de aceptación:

```bash
# El enlace, sin dirección y sin pila IP
ip link set dev eth1 up
ip addr flush dev eth1
sysctl -w net.ipv6.conf.eth1.disable_ipv6=1
sysctl -w net.ipv6.conf.eth1.autoconf=0

# El cinturón: nada sale por esta interfaz, pase lo que pase
nft add table netdev mute
nft add chain netdev mute egress '{ type filter hook egress device eth1 priority 0; policy drop; }'
```

Y el tirante: un **segundo observador** —otra interfaz, o un conmutador con puerto espejo— captura durante el preflight y la herramienta **se niega a arrancar** si se ha visto una sola trama con su propia MAC de origen. Esa autoverificación es la pieza que convierte una promesa en una propiedad medida, y es lo que hace defendible el proyecto entero.

# Alcance del proyecto

Una herramienta de reconocimiento de puerto de acceso, de **solo lectura por diseño verificado**. Hace cuatro cosas:

- **Preflight de mudez**, con la autoverificación descrita arriba y negativa a continuar si falla.
- **Inventario pasivo** de todo lo que llega: EAPOL, MKA, MACsec, CDP, LLDP, DTP, STP, VTP y la difusión de capa 3.
- **Inferencia del régimen** con nivel de confianza explícito en función del tiempo de escucha y de las tramas esperadas que no aparecieron.
- **Dos informes**: el del operador («régimen cerrado, MACsec activo, el bypass por puente no es viable aquí») y el del defensor («esta boca sigue en modo monitor y filtra la VLAN de voz por CDP»).

No bypasea, no puentea, no suplanta. La frontera es el producto.

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| --- | --- |
| Preflight de mudez autoverificado | Es lo que separa «creo que no transmito» de «he comprobado que no transmito». Sin esto el proyecto es un `tcpdump` con corbata |
| Inferencia del régimen con confianza | La respuesta que condiciona toda decisión posterior, y la única que nadie da hoy |
| Detección de MACsec / MKA | El delta de 2026: la herramienta te dice que te ahorres el puente antes de montarlo |
| Decodificación de TLVs de CDP y LLDP | Modelo, versión, VLAN nativa y de voz, y el `Port ID` que necesitas para hablar con el cliente en su idioma |
| Reloj de confianza y tramas esperadas | Convierte «no vi nada» en «no vi nada en 12 minutos, y aquí lo que debería haber visto» |
| Informe de defensor | Hace la herramienta presentable y útil en un *purple*: señala las bocas que se quedaron atrás en la migración |

# Funcionalidades secundarias

- **Comparación entre bocas**: dos tomas de la misma planta con régimen distinto es el hallazgo más común de un despliegue grande y nadie lo busca. Es el `diff` entre hosts del proyecto 11, trasladado al armario de comunicaciones.
- **Estimación de viabilidad del bypass** sin intentarlo: con el régimen, la presencia de MACsec, si hay un teléfono IP en la VLAN de voz y si el puerto negocia *trunk*, la herramienta puntúa qué técnicas tendrían sentido — y lo deja escrito para que la decisión la tome una persona.
- **Huella del enlace**: cuánto tarda el conmutador en emitir su primer EAPOL-Request/Identity y cada cuánto lo repite. Es la medida del `tx-period` real, que condiciona cualquier ventana de maniobra.
- **Exportación a la base de datos del engagement**, en el formato de [[02 - La base de datos del engagement]], para que la boca auditada quede trazada con su armario y su planta.

# Casos de uso y actores

**Actores:**

- **Pentester interno** en el minuto cero de un assumed-breach físico, el caso canónico.
- **Auditor de NAC**, que necesita demostrar con datos que la migración a modo cerrado se quedó al 80 %.
- **Equipo de red del cliente**, que descubre que la boca de la sala de juntas lleva dos años en modo monitor.
- **Equipo azul**, que aprende cuánto se puede saber de su red antes de que su NAC se entere de nada.

**Casos de uso:**

- Decidir si pedir DHCP es gratis o es un evento, antes de pedirlo.
- Documentar que el edificio tiene tres regímenes distintos conviviendo.
- Descartar en treinta segundos un puente transparente porque hay MKA en el cable.
- Entregar al cliente el inventario de lo que sus conmutadores publican sin que nadie pregunte.

# Qué existe ya y dónde se queda corto

El ecosistema de NAC es un ecosistema de **actuadores**. `nac_bypass` de SCIP, `NAC-Bypass` de NeCr00, `silentbridge` de s0lst1c3, Dolos Cloak de fkasler: todos montan el puente transparente y heredan la sesión de un dispositivo legítimo, y todos asumen que ya has decidido hacerlo. El write-up de Blacksight sobre el modo *tap* documenta el modo de fallo correspondiente —<mark style="background: #FFB8EBA6;">una caída breve del enlace durante el cambio de dispositivo hace que muchos conmutadores reinicien la sesión 802.1X</mark>—, que es justo la clase de coste que deberías conocer antes y no durante.

Del lado pasivo, las piezas existen sueltas y ninguna responde la pregunta: `tcpdump` y Wireshark capturan, `p0f` perfila sistemas operativos, Zeek hace análisis de red a escala. Hay que juntar la captura, el conocimiento de las fases de despliegue de ISE y la honestidad sobre el tiempo de escucha, y eso no lo hace nadie. El hueco adicional, y es el que data el proyecto: **ninguna de las herramientas de bypass detecta MKA antes de intentarlo**, porque todas se escribieron cuando MACsec en acceso era exótico.

# Lo que la defensa de 2026 te va a romper

- **MACsec con MKA es la parada en seco.** Un dispositivo intermedio no puede inyectar tramas sin las claves. El límite real del despliegue es la cobertura —impresoras, IoT y NICs viejas quedan fuera—, y eso es lo que la herramienta debe medir: no «¿hay MACsec?» sino «¿en qué bocas no lo hay?».
- **El perfilado te ve en tu primer paquete, no en tu primer ataque.** ISE perfila por huella DHCP, por CDP/LLDP y por el OUI de la MAC. Cuando por fin hables, el primer mensaje ya te clasifica. El informe debe decirlo: `tacet` compra tiempo, no invisibilidad.
- **La capa física no admite pasividad.** <mark style="background: #FF5582A6;">Levantar el enlace es un evento: `%LINK-3-UPDOWN`, y la máquina de estados de autenticación del puerto arranca sola</mark>. Un MAC desconocido en una boca que llevaba dos años con un teléfono es una detección perfectamente razonable. No transmitir no es no existir, y confundirlo es el error que la herramienta debe impedir que cometas.
- **El EtherType de EAPOL es configurable.** Algunas plataformas Cisco permiten cambiarlo a `0x876F` para que los *provider bridges* lo ignoren. Un decodificador que solo mire `0x888E` se perderá el MKA en esos despliegues y concluirá lo contrario de la verdad.
- **El puerto puede ser de voz.** Multi-dominio y multi-auth cambian la mecánica: dos dispositivos autenticados en la misma boca, uno en la VLAN de voz. La inferencia tiene que contemplarlo o dará «monitor» donde hay un dominio de datos cerrado y uno de voz abierto.

# Por qué Go

Porque el problema duro es el cable y el despliegue, no el razonamiento: encaja exacto en la línea divisoria del [[35 - Estándar de ingeniería del catálogo Go]]. `gopacket` da los decodificadores de CDP, LLDP, STP, DTP y EAPOL ya escritos y probados, y `afpacket` da captura de alto rendimiento sin `libpcap`. Y sobre todo: <mark style="background: #ADCCFFA6;">un binario estático que se copia a una Pi o a un portátil prestado y corre sin instalar nada</mark> es el requisito de producto de una herramienta que se usa agachado junto a un armario de comunicaciones.

> [!warning]+ El coste de Go aquí es `gopacket` y su mantenimiento
> `google/gopacket` lleva años en mantenimiento mínimo y la comunidad se movió a `gopacket/gopacket`. Antes de empezar, fijar el *fork* vivo y comprobar que los decodificadores de EAPOL-MKA y de los TLVs de LLDP que necesitas están completos — los de MKA son los menos ejercitados de la librería y es probable que haya que escribir el *layer* a mano. Dos días de trabajo si se sabe de antemano; una semana perdida si se descubre a mitad.

# Arquitectura

```mermaid
flowchart TB
  MUTE["Preflight de mudez<br/>sin IP · IPv6 off · nft drop egress"] -->|verificado por| OBS["Segundo observador<br/>¿he transmitido algo?"]
  OBS -->|cero tramas propias| CAP
  OBS -->|alguna trama propia| ABORT["ABORTA<br/>el silencio no es demostrable"]
  CAP["Captura AF_PACKET<br/>solo lectura"] --> DEC
  subgraph DEC["Decodificadores · gopacket"]
    direction LR
    D1["EAPOL<br/>Request/Identity · tx-period"]
    D2["EAPOL-MKA<br/>type 0x05"]
    D3["MACsec<br/>0x88E5"]
    D4["CDP · LLDP · DTP · STP"]
    D5["Difusión L3<br/>ARP · mDNS · DHCP · RA"]
  end
  DEC --> EV["Evidencia con marca de tiempo<br/>+ tramas esperadas que faltan"]
  EV --> NUC
  subgraph NUC["Núcleo puro · sin red"]
    REG["Inferencia del régimen"]
    CONF["Reloj de confianza<br/>f(tiempo, tramas vistas)"]
    VIA["Viabilidad de bypass<br/>informativa, no ejecutora"]
    REG --> CONF
    REG --> VIA
  end
  NUC --> O1["Informe de operador"]
  NUC --> O2["Informe de defensor"]
  NUC --> O3["Export a la BD del engagement"]
```

La decisión estructural es el nodo `ABORTA`: la herramienta no tiene un modo «salta la verificación». Si no puede demostrar su silencio, no corre.

# Stack de implementación (Go)

| Capa | Elección | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Captura | `gopacket/gopacket` + `afpacket` | `AF_PACKET` con `mmap` evita `libpcap` y por tanto cgo; mantiene el binario estático que exige el estándar del catálogo | `libpcap` vía cgo — rompe la compilación cruzada desde el portátil |
| Decodificación L2 | Capas de `gopacket` para CDP, LLDP, STP, DTP | Ya escritas y probadas contra tráfico real; reimplementarlas es coste sin ganancia | Parsers propios — solo para MKA, donde no queda otra |
| EAPOL-MKA | *Layer* propio sobre la estructura de 802.1X-2010 | Es la capa menos cubierta de la librería y la diferencial del proyecto | Esperar a que el *upstream* la complete |
| Mudez | `nftables` hook `netdev egress` + `sysctl` | El hook de `netdev` filtra antes que `inet`: ataja también lo que emite la propia pila IPv6 | `iptables` OUTPUT — no ve el tráfico de capa 2 que genera el kernel |
| Núcleo | Funciones puras sobre un inventario serializable | El régimen y la confianza se prueban en CI contra capturas guardadas, sin conmutador | Lógica mezclada con la captura — intesteable y por tanto no verificable |
| Fixtures | `.pcap` por régimen en el repositorio | Un PCAP de cada fase de despliegue es el *test* de regresión y, de paso, la documentación | Solo laboratorio manual — nada reproducible |
| CLI e informe | `cobra` + `text/template` + `log/slog` | La convención del ecosistema y la cadena de custodia estructurada | — |

# Plan de implementación por fases

1. **Núcleo e inferencia (días 1-4).** El modelo de inventario, el reloj de confianza y las reglas de régimen, probados contra PCAPs sintéticos. Sin tocar una interfaz.
2. **Preflight de mudez (días 5-7).** La configuración, el segundo observador y la negativa a arrancar. Criterio: con `avahi` y NetworkManager corriendo, cero tramas propias en el espejo durante 10 minutos.
3. **Decodificadores (días 8-11).** CDP, LLDP, DTP, STP y la difusión L3 con `gopacket`; EAPOL y el *layer* propio de MKA.
4. **Informes y contraste de campo (días 12+).** Las dos salidas, la exportación, y la validación contra un laboratorio con los cuatro regímenes configurados.

# Lista de materiales

> [!danger]+ El PoE+ HAT oficial **no** sirve para la Pi 5
> La página oficial del *Raspberry Pi PoE+ HAT* lista compatibilidad con Pi 4 y Pi 3B+, y no nombra la Pi 5. Para Pi 5 hay que ir al **Waveshare PoE HAT (F)** (802.3af/at, 5 V/4,5 A más una salida de 12 V a 2 A). Es un error de compra de 30 $ y de una semana de espera, y se comete constantemente porque el nombre oficial invita a asumirlo.

| Pieza | Modelo | Precio | Por qué este |
| --- | --- | --- | --- |
| Placa | **Raspberry Pi 5, 1 GB** | desde 45 $ | Este proyecto no necesita memoria: captura, decodifica y descarta. Ver el aviso de abajo sobre por qué eso importa en diciembre de 2026 |
| Alimentación | **Waveshare PoE HAT (F)** | ~20 $ | <mark style="background: #ADCCFFA6;">Se alimenta del propio puerto que audita</mark>: ni enchufe ni batería ni buscar una regleta debajo de una mesa. Si la boca da PoE, el detalle de campo que más se agradece |
| Red | NIC USB 3.0 Gigabit (chip **AX88179A** o **RTL8156**) | ~15 $ | La segunda interfaz, para el observador de la autoverificación. Ambos chips están en el kernel desde hace años |
| Almacenamiento | microSD A2 de 32 GB, o mejor NVMe con M.2 HAT+ | 10 $ / 12 $ + SSD | La captura escribe mucho; una SD barata se muere y encima corrompe la evidencia en silencio |
| Opcional | Cable de consola USB-TTL | ~10 $ | Para administrar la Pi sin red cuando la Pi *es* el experimento de red |

**Total de referencia: ~70-90 $** si la boca da PoE y se tira de microSD.

> [!warning]+ Comprar Raspberry Pi en diciembre de 2026 es un problema de DRAM, no de CPU
> Cuatro subidas de precio desde diciembre de 2025, la última el **2 de noviembre de 2026**, por la escasez de LPDDR4/LPDDR5 que la demanda de centros de datos de IA ha disparado. La Pi 5 de 16 GB está en **385 $** frente a los 120 $ de su lanzamiento en enero de 2025; la de 8 GB ronda los 175 $. <mark style="background: #FF5582A6;">La variante de 1 GB a 45 $ no es una concesión de presupuesto: es la decisión correcta para cualquier proyecto que no mantenga un grafo en memoria</mark>. Raspberry Pi ha dicho que revertirá las subidas cuando la memoria baje, sin fecha. Verificar precio el día de la compra.

# Cosas a tener en cuenta

- **El valor depende de que NO bypasee.** En cuanto se le añade el puente transparente, es otro `nac_bypass` y pierde al equipo azul como usuario, que es la mitad de su público. La línea es la misma que la del [[11 - Auditor de visibilidad de EDR]]: mide y reporta, no actúa.
- **Autorización explícita para el acceso físico.** Enchufarse a una boca requiere estar en el alcance firmado tanto como escanear un rango. El [[00 - Guardián de alcance para engagements]] cubre lo lógico; esto es la cara física del mismo problema y se documenta igual: boca, armario, planta, hora.
- **El informe es información sensible.** El mapa de qué bocas se quedaron en modo monitor es la lista de por dónde entrar al edificio. Se custodia como el grafo de red del [[06 - Cartógrafo de pivoting y alcanzabilidad]].
- **El veredicto caduca.** Una migración de fase, un cambio de plantilla en ISE o un reinicio del conmutador lo invalidan. Un régimen con fecha es un dato; sin fecha, una suposición.
- **Modo monitor no es lo mismo que puerto abierto.** Deja pasar el tráfico *y registra el fallo*. Si el cliente mira sus logs, tu MAC está ahí. «Pasé» y «no me vieron» son afirmaciones distintas.

# Dónde se tuerce

- **Se le pone el puente.** El modo de fallo que mata el proyecto, y son doscientas líneas de distancia.
- **Se da el veredicto sin el reloj de confianza.** «Modo cerrado» tras cuarenta segundos en una VLAN tranquila es una conclusión falsa con aspecto de dato, y es el bug caro: el operador se cree a salvo de actuar o renuncia a un puerto abierto.
- **Se asume que el silencio es gratis y no se verifica.** La Pi emite mDNS, la promesa del README se cae, y con ella la razón de ser de la herramienta.
- **Se convierte en un escáner pasivo genérico.** La tentación de añadir inventario de hosts, huella de sistema operativo y servicios. Para eso ya están Zeek y `p0f`, y la pregunta del proyecto deja de contestarse.
- **Se decodifica solo `0x888E`.** Y en el despliegue que movió el EtherType, la herramienta informa «sin MACsec» justo donde lo hay.

# Fuera de alcance

No puentea, no suplanta MAC, no inyecta, no hereda sesiones, no escanea, no hace inventario de hosts. No intenta romper MACsec. No transmite una sola trama, y se niega a correr si no puede demostrarlo. Deduce el régimen del puerto, lo reporta con su incertidumbre y se detiene.

# El entregable

**Criterio de terminado.** Sobre un laboratorio con cuatro bocas configuradas —sin `dot1x`, monitor, low-impact y cerrada— identifica el régimen de cada una con la confianza adecuada al tiempo de escucha; sobre una quinta con MACsec, detecta el MKA y declara el puente inviable; y durante toda la ejecución, el observador no registra ni una trama con su MAC de origen.

**La métrica de impacto.** <mark style="background: #FF5582A6;">Cuánta información útil se obtiene antes del primer paquete transmitido</mark>, medida en campos del informe final que no requirieron hablar. La forma de la cifra es «el 70 % del reconocimiento inicial de este puerto se hizo en silencio», y es el argumento entero contra el reflejo de pedir DHCP.

**El laboratorio.** Un conmutador Catalyst de segunda mano con ISE o FreeRADIUS, las cuatro fases configuradas en cuatro bocas, un teléfono IP para el dominio de voz, y una quinta boca con MACsec. Los casos difíciles plantados: una VLAN sin tráfico (para forzar la confianza baja), un puerto con EtherType de EAPOL movido a `0x876F`, y una boca multi-dominio con la voz abierta y los datos cerrados.

**La demo.** Treinta segundos y dos bocas de la misma planta. En la primera, `tacet` dice modo cerrado con MACsec y recomienda no tocar. En la segunda, modo monitor, VLAN de voz publicada por CDP y el `Port ID` del armario. Ninguna trama transmitida en ninguna de las dos, y el informe lo demuestra con la captura del observador. El README abre con la frase que resume el proyecto: *el primer paquete que envías es el más caro del engagement, y casi nunca hacía falta*.

# Conexiones en el vault

El marco metodológico es [[01 - Escenario, alcance y arranque del engagement]] y el minuto cero que describe [[00 - Anatomía de un engagement completo]]. La mecánica de descubrimiento sin hablar está en [[02 - Descubrimiento sin escanear - fuentes internas de inventario]] y [[01 - Descubrimiento de hosts - L2, L3 y L4]]; el porqué de ser pasivo, en [[08 - Cómo te ve el defensor]] y [[11 - Detección y evasión del escaneo]]. La contraparte defensiva vive en [[00 - El perímetro moderno - firewall, NGFW, IDS-IPS, NDR y WAF]]. La boca auditada se registra en [[02 - La base de datos del engagement]] y el alcance físico lo encuadra el [[00 - Guardián de alcance para engagements]]. Comparte con el [[11 - Auditor de visibilidad de EDR]] la misma tesis —el régimen se mide, no se supone— y es su equivalente en el borde de la red. El contrato de ingeniería del tramo está en el [[35 - Estándar de ingeniería del catálogo Go]].

> [!info]+ Fuentes
> - Cisco, [*ISE Secure Wired Access Prescriptive Deployment Guide*](https://community.cisco.com/t5/security-knowledge-base/ise-secure-wired-access-prescriptive-deployment-guide/ta-p/3641515) — las fases monitor, low-impact y closed, y el papel de `authentication open` y la ACL de preautenticación (consultado 2026-12-28).
> - Cisco, [*Configuring MACsec Encryption, Catalyst 9600*](https://www.cisco.com/c/en/us/td/docs/switches/lan/catalyst9600/software/release/17-11/configuration_guide/sec/b_1711_sec_9600_cg/macsec_encryption.html) — MAC `01:80:C2:00:00:03`, EtherType `0x888E`, y que EAPOL no se intercepta en la interfaz si no hay `dot1x` ni MACsec activos. Ojo: esa misma página da `88E5` como EtherType por defecto de EAPOL, que es el de los datos MACsec y con toda probabilidad una errata de la documentación — contrastar contra 802.1X-2010 antes de codificar el decodificador.
> - HPE Aruba Networking, [`eapol-eth-type`](https://arubanetworking.hpe.com/techdocs/AOS-CX/10.14/HTML/security_8100-8360/Content/Chp_MACsec/MKA_cmds/eapol-eth-typ.htm) — el EtherType de EAPOL es configurable, de ahí el caso `0x876F`.
> - SCIP, [*Bypassing NAC — A handy How-to Guide*](https://www.scip.ch/en/?labs.20190207=) y [NeCr00/NAC-Bypass](https://github.com/NeCr00/NAC-Bypass) — el estado del arte del puente transparente, que es lo que este proyecto deliberadamente no hace.
> - Blacksight Red, [*Tap Mode: Bypassing 802.1X NAC with a Transparent Bridge*](https://red.blacksight.io/blog/tap-mode-nac-bypass) — el modo de fallo de la caída de enlace durante el cambio de dispositivo.
> - Waveshare, [*PoE HAT (F)*](https://www.waveshare.com/product/raspberry-pi/hats/poe-hat-f.htm) y Raspberry Pi, [*PoE+ HAT*](https://www.raspberrypi.com/products/poe-plus-hat/) — la incompatibilidad del HAT oficial con la Pi 5 y la alternativa (consultado 2026-12-28).
> - Tom's Hardware, [*Memory shortages drive Raspberry Pi prices up by up to 23%*](https://www.tomshardware.com/raspberry-pi/component-shortages-drive-raspberry-pi-prices-up-by-up-to-23-percent-escalating-lpddr4-lpddr5-costs-trigger-the-third-price-hike-of-the-year) y The Register, [*Raspberry Pi hikes prices again*](https://www.theregister.com/personal-tech/2026/11/03/raspberry-pi-hikes-prices-again-barely-a-month-after-the-last-round/5307004) — la crisis de DRAM y la subida del 2 de noviembre de 2026. Fuentes secundarias: verificar el precio en la tienda oficial el día de la compra.
