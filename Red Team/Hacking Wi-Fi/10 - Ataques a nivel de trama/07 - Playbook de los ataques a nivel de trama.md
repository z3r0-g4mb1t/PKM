---
tags:
  - Wi-Fi/Trama
  - Pentesting/Explotacion
  - Tipo/Playbook
Descripción: "El procedimiento de auditoría de la capa de trama: probar dispositivos en vez de tomar la red, y no fiarse de un resultado negativo con la tarjeta equivocada"
Fecha de actualización: 2027-01-02
Nota previa: "[[06 - Detección y arsenal de la capa de trama]]"
Nota siguiente:
Area: "[[Trama.base|Trama]]"
---

Todo lo demás del área ataca **cómo se acuerda la clave**. Esta familia ataca lo que pasa después: <mark style="background: #ADCCFFA6;">cómo se trocea, se agrega, se numera y se descifra cada trama</mark>. Y como ese tratamiento es idéntico en WPA2 y en WPA3, migrar no cierra ninguno de estos fallos. El entregable tampoco es el habitual: aquí no se toma una red, se **audita un parque**, y el resultado es una lista de qué dispositivos no reciben parches desde hace años.

> [!important]+ Las tres reglas de este procedimiento
> **1 · Estas herramientas prueban dispositivos, no toman redes.** <mark style="background: #8000E1A6;">Un informe que dice «los 14 terminales de punto de venta son vulnerables a `CVE-2020-24588` y no tienen ruta de actualización» es el hallazgo</mark>; la shell no llega y no es el objetivo.
>
> **2 · La tarjeta equivocada dice «seguro» donde hay vulnerabilidad.** Algunas tarjetas reescriben el número de secuencia o de fragmento de las tramas inyectadas, o reordenan por prioridad, y eso produce un **falso negativo silencioso**: nada en la salida lo indica. <mark style="background: #FF5582A6;">Un informe hecho con el hardware equivocado afirma lo contrario de la realidad</mark>. El hardware se resuelve antes de empezar, no durante.
>
> **3 · WPA3 no cambia nada aquí.** CCMP y GCMP son idénticos en ambos, el encapsulado es el mismo, y la fragmentación y la agregación también. Los ataques aplican además a TKIP y, en parte, a WEP — son fallos de diseño de 1997 que nadie miró hasta 2020.

```mermaid
flowchart TD
    A["¿Tarjeta soportada?<br/>AWUS036ACM, Intel 8265/3160…"] -->|"No"| Z["PARAR: el resultado<br/>sería mentira"]
    A -->|"Sí"| B["disable-hwcrypto.sh<br/>+ modo mixto"]
    B --> C["Pruebas de cordura<br/>del comportamiento básico"]
    C -->|"Fallan"| Y["Los resultados posteriores<br/>no son interpretables"]
    C -->|"Pasan"| D{"¿Qué extremo<br/>se audita?"}
    D -->|"Un AP"| E["Config en research/client.conf<br/>fragattack.py wlan0 CMD"]
    D -->|"Un cliente"| F["--ap: monta testnetwork<br/>y se conecta el dispositivo"]
    E --> G["ping I,P → ¿acepta claro?"]
    F --> G
    G -->|"Éxito"| H["CVE-2020-26140:<br/>inyección trivial sin clave"]
    G -->|"No"| I["ping I,P,P · I,E,P · I,P,E<br/>eapol-amsdu I,P"]
    I --> J{"¿Es parque<br/>antiguo?"}
    J -->|"IoT 2016-2018"| K["krack-test-client.py<br/>+ --group + --tptk"]
    J -->|"Broadcom/Cypress"| L["Kr00k: deauth y mirar<br/>si transmite DESPUÉS"]
    J -->|"AP con 802.11r"| M["krack-ft-test.py<br/>CVE-2017-13082, sin MITM"]
    K --> N["Inventario: qué no<br/>tiene ruta de parche"]
    L --> N
    M --> N
    H --> N
    N --> O{"¿Red Enterprise<br/>o hotspot?"}
    O -->|"Sí"| P["macstealer --c2c wlan1:<br/>¿el aislamiento es real?"]
    P -->|"Bloquea"| Q["MacStealer es relevante:<br/>el control no cumple"]
    P -->|"No bloquea"| R["Hallazgo MAYOR:<br/>ataque directo entre usuarios"]
```

# Señales

| Señal literal | Qué significa | Acción |
| - | - | - |
| Tu tarjeta no está en la lista soportada | <mark style="background: #FF5582A6;">La herramienta *"might say a device is secure although it's not"*</mark> | No es que falle: informa de seguridad donde hay vulnerabilidad. Para y consigue hardware |
| La prueba de comportamiento básico falla | *"the mixed key attack and cache attack will likely also fail"* | Un negativo ahí **invalida** todo lo que venga después: no lo reportes |
| `ping I,P` tiene éxito | `CVE-2020-26140`: <mark style="background: #FF5582A6;">el dispositivo acepta tramas en claro dentro de una red cifrada</mark> | El peor de la lista y el más fácil de probar: permite inyección trivial **sin conocer ninguna clave** |
| `ping I,P,P` tiene éxito | `CVE-2020-26143`: acepta tramas en claro **fragmentadas** | |
| `ping I,E,P` tiene éxito | `CVE-2020-26147`: mezcla cifrado y claro en un reensamblado | |
| `eapol-amsdu I,P` tiene éxito | `CVE-2020-26144`: A-MSDU en claro con cabecera RFC1042 de EAPOL | |
| Pasaste `--ap` creyendo que atacaba un AP | <mark style="background: #FFB8EBA6;">`--ap` **monta un AP propio** (`testnetwork`/`abcdefgh`) para probar un **cliente**</mark> | Para auditar un AP se configura la red en `research/client.conf` y **no** se pasa `--ap`. Y va **antes** del comando |
| La prueba de *mixed key* no produce nada | Exige que el AP **rekee cada minuto** | Casi ninguna red lo hace: sin rekeying no hay dos claves que mezclar, y el ataque es poco práctico por diseño |
| Muchas tramas del mismo emisor con el **mismo PN de CCMP** | <mark style="background: #8000E1A6;">La firma inequívoca de la reinstalación de clave</mark> | En la traza de referencia, los paquetes 779–1127 usan todos IV de CCMP igual a 1. Para un defensor es una regla directa; para ti, la prueba del informe |
| `krack-test-client.py --group` da un resultado raro | Si el cliente instala una **clave de ceros**, esa prueba no es fiable | Paradoja: puede fallar **porque** el dispositivo es catastróficamente vulnerable. Corre primero la del 4-way y lee su veredicto |
| `--group --gtkinit` juntos | Los autores lo marcan como poco fiable | Posible condición de carrera entre instalar la GTK y enviar el ARP de difusión |
| *"You can only select one argument…"* | Exclusión mutua impuesta por el script | Uno de `--replay-broadcast`/`--replay-unicast`/`--fourway`/`--group`, y uno de `--tptk`/`--tptk-rand` |
| La FT Reassociation Request se reproduce y el AP reinstala | `CVE-2017-13082`, y <mark style="background: #FF5582A6;">**no hace falta MITM**</mark> | Porque esa trama **no lleva contador de repetición**: se captura una vez y se reproduce cuantas veces quieras |
| Tramas de datos cifradas **inmediatamente después** de una deauth | Candidato a Kr00k: el firmware vació el búfer con la TK a ceros | Un cliente no vulnerable no transmite nada ahí. <mark style="background: #FFB8EBA6;">La detección no exige descifrar nada</mark> |
| El `ccmp.extiv` de esas tramas **continúa** la secuencia anterior | Confirma que son del búfer, no de una sesión nueva | Es el dato que distingue un vaciado de una reconexión rápida, y el que va al informe |
| Alguien propone `airdecap-ng -k 00…00` para Kr00k | <mark style="background: #FF5582A6;">No funciona, y circula en varias guías</mark> | `-k` toma una **PMK** y *deriva* la PTK; una PMK de ceros deriva una TK que **no** es de ceros. Kr00k cifra con una **TK de 16 bytes a cero**, saltándose la derivación |
| `mfpc=1`, `mfpr=0` en el beacon | *Capable*, no *required* | Configuración decorativa para la parte antigua del parque: un cliente que no anuncie soporte negocia sin PMF |
| `mfpc=1`, `mfpr=1` | La deauth está cerrada | Y con ella Kr00k, los portales con jammer y la mitad del repertorio barato — pero **seis de once** ataques sobreviven |
| El cliente pide algo y lo desconectas antes de la respuesta | El escenario de MacStealer | <mark style="background: #8000E1A6;">El atacante usa **sus propias** credenciales</mark>: el AP le cifra el tráfico pendiente de la víctima con la clave del atacante. No hay nada que descifrar |
| `--c2c` indica que el tráfico cliente-a-cliente está **bloqueado** | El aislamiento funciona | Criterio contraintuitivo: *"should be considered a risk in practice if client-to-client traffic is **blocked**"*. Que funcione es lo que hace relevante a MacStealer |
| `--c2c` indica que **no** está bloqueado | Hallazgo mayor, y otro ataque | Sin aislamiento no hace falta MacStealer: hace falta `bettercap` y ARP poisoning directo |
| Dos asociaciones de la misma MAC con **credenciales distintas** en segundos | La firma de MacStealer, en los registros del propio AP | No hay que inferirla del aire, y es exactamente la mitigación que proponen sus autores |
| `beacon_prot=1` presentado como defensa contra el evil twin | <mark style="background: #FF5582A6;">La protección de beacons no detecta un evil twin</mark> | Firma los beacons de **un AP concreto** frente a modificación; no dice nada de un BSSID nuevo que emite los suyos con su propia clave |
| Alguien propone `mdk4` para un ataque de NAV | Ninguno de sus diez modos inunda con CTS ni toca el NAV | Su modo `a` es *Authentication Denial-of-Service*, que también esquiva PMF pero por otro motivo: la autenticación ocurre **antes de que existan claves** |
| El parque es Wi-Fi 6E | No hay tarjeta soportada con radio de 6 GHz | <mark style="background: #FFB86CA6;">Las pruebas de capa de trama no se pueden ejecutar</mark>. Declararlo como limitación técnica del informe, no omitirlo |

> [!danger]+ Control de alcance
> La diferencia con el resto del área es que aquí **el objetivo es un dispositivo, no una red**, y eso cambia lo que hay que acordar. Kr00k y MacStealer **necesitan desconectar a una persona** en un momento concreto, y el segundo presupone además un *malicious insider* con credenciales legítimas: en una auditoría eso significa <mark style="background: #FF5582A6;">dos cuentas de prueba y un objetivo controlado, no clientes reales</mark>. Las pruebas de FragAttacks contra un cliente exigen **conectar ese dispositivo a un AP tuyo**, lo que implica sacarlo de la red de producción con el consentimiento de quien lo opera. Y el DoS por tramas de control no tiene mitigación en el estándar —el NAV es obligatorio y las tramas de control no se autentican en ninguna versión de 802.11—, así que probarlo contra una celda en uso es tumbarla sin vía de recuperación salvo dejar de emitir. La evasión, por cierto, importa poco aquí: <mark style="background: #8000E1A6;">el uso legítimo de estas herramientas no es sigiloso</mark> — se prueban dispositivos concretos, acordados, en una ventana acordada. Quien necesite sigilo no está haciendo una auditoría de capa de trama.

# Fase 0 · El hardware, que es la fase que se salta todo el mundo

No es preparación: es parte del procedimiento, y el único punto donde un error produce un informe falso en lugar de un informe vacío.

| Tarjeta | 5 GHz | Modo mixto | Inyección |
| - | - | - | - |
| **Alfa AWUS036ACM** | **Sí** | Driver parcheado | **Sí** |
| Intel Wireless-AC 8265 / 3160 | Sí | Driver parcheado | Sí |
| Alfa AWUS036NHA · TP-Link TL-WN722N **v1.x** | No | Driver **y** firmware | Driver y firmware |
| Alfa AWUS036ACH | Sí | **No** | Sí |

La AWUS036ACM es la única que cubre 5 GHz y los dos modos sin firmware parcheado. El autor recomienda explícitamente **modo mixto** —una sola interfaz hace todo—, y <mark style="background: #FFB8EBA6;">la vía práctica es la imagen USB en vivo que distribuye el proyecto</mark>, con los drivers modificados ya instalados: compilarlos a mano es la parte que más tiempo consume y la que más falla.

Para KRACK hay un requisito extra: **desactivar el cifrado por hardware** con `disable-hwcrypto.sh`, porque si lo hace la tarjeta el script no puede controlar los nonces. `reenable-hwcrypto.sh` lo revierte.

# Fase 1 · Cordura, y elegir el extremo

Las pruebas de comportamiento básico van primero y su resultado condiciona todo: si fallan, los ataques de *mixed key* y de caché de fragmentos fallarán también, y un negativo ahí no significa «no vulnerable» sino «no medido».

Después, la decisión que más confusión genera: **qué extremo se audita**. Para un AP, la red objetivo se configura en `research/client.conf` —un fichero de `wpa_supplicant` corriente— y se invoca sin `--ap`. Para un cliente, `--ap` hace que la herramienta **monte un AP propio** al que hay que conectar el dispositivo. <mark style="background: #FF5582A6;">El nombre del flag invita exactamente al error contrario</mark>.

# Fase 2 · Aceptación de texto plano

Es la clase de fallo más rentable de FragAttacks y la más rápida de probar. De los once CVE, **tres son de diseño del estándar** —A-MSDU, *mixed key* y caché de fragmentos, que no se pueden parchear sino solo mitigar en el receptor— y ocho son de implementación. Los que importan operativamente son estos últimos, y en particular los de aceptación de claro.

El de diseño que sí merece entenderse es **A-MSDU**: una trama puede llevar varios paquetes agrupados, qué es cada cosa lo dice un bit de la cabecera, y <mark style="background: #FFB86CA6;">ese bit no está cubierto por el MIC</mark>. El atacante no descifra nada: cambia la interpretación de algo ya cifrado. Si consigue que el cliente envíe un paquete con contenido parcialmente controlado —haciéndole visitar un recurso suyo—, lo convierte en una inyección de trama arbitraria en la red.

De los otros dos de diseño conviene saber por qué casi nunca producen nada: *mixed key* **exige que la red rekee cada minuto**, y eso no pasa en despliegues reales.

# Fase 3 · Reinstalación de clave, como prueba de inventario

KRACK no rompe la criptografía: hace que el cliente vuelva a instalar una clave que ya tenía, lo que reinicia el contador de nonce y el de repetición — y CCMP, como cualquier cifrado con contador, se rompe al reutilizar un nonce con la misma clave.

Hay **dos scripts** y cada uno audita un extremo distinto: `krack-test-client.py` para clientes y `krack-ft-test.py` para el handshake FT de un AP. La variante de 802.11r es la más interesante operativamente y la peor explicada en todas partes, por tres motivos que conviene tener claros:

1. **No es un fallo del estándar.** Un AP que implemente fielmente la máquina de estados de la figura 13-15 de 802.11-2016 no reinstala la clave al recibir una FT Reassociation Request retransmitida — pero muchos sí la procesan y sí reinstalan.
2. **No hace falta MITM**, porque <mark style="background: #FF5582A6;">esa trama no lleva contador de repetición</mark>: se captura una vez y se reproduce a voluntad.
3. **El handshake se puede provocar**: se clona un AP de la red junto al cliente y se le envía una *BSS Transition Management Request* (802.11v) para ordenarle roaming.

> [!warning]+ Dos malentendidos sobre qué cierra qué
> **PMF no ayuda contra KRACK**: las tramas del 4-way no son de gestión. Y **WPA3 tampoco**: SAE sustituye la autenticación, pero tras SAE **se ejecuta el mismo 4-way handshake** para derivar la PTK. Un cliente WPA3 con un suplicante sin parchear es tan vulnerable como uno WPA2. <mark style="background: #8000E1A6;">El único parche real está en el cliente</mark>, y consiste en que el suplicante rechace reinstalar una clave ya instalada.

El valor de todo esto en 2026 es como **prueba de inventario**: identificar qué dispositivos siguen aceptando una reinstalación es identificar cuáles no reciben actualizaciones de seguridad desde 2017 — lo que implica que también les falta todo lo posterior.

# Fase 4 · Kr00k, que se detecta sin descifrar

El fallo conceptualmente más simple de la familia: al disociar, el firmware borra la clave de sesión pero el búfer de transmisión todavía tiene tramas pendientes, y las envía cifradas con lo que quedó — una **TK de todo ceros**. Afecta al **chip**, no al sistema operativo: un iPhone al día con un chip sin actualizar sigue siendo vulnerable, y un Cypress de 2018 en un dispositivo IoT no tiene ruta de parche en absoluto.

La clave operativa es la repetibilidad: cada ciclo de deauth y reasociación produce otro puñado de tramas descifrables, y el cliente apenas nota una reconexión. Pero para una auditoría **la detección basta como evidencia**, y no requiere criptografía: deauth, y mirar si el cliente transmite datos cifrados inmediatamente después, comprobando que el `ccmp.extiv` continúa la secuencia anterior.

Descifrarlo, si el cliente pide demostrar impacto, exige hacer CCMP a mano con la TK a ceros y el nonce `prioridad || A2 || PN`. <mark style="background: #8000E1A6;">Que haga falta escribir eso es parte del hallazgo</mark>: Kr00k es de los pocos ataques publicados sin PoC empaquetada.

Y conviene nombrar el patrón, porque Kr00k y el caso de Android 6 en KRACK son el **mismo error conceptual desde dos capas distintas**: borrar la clave antes de que termine lo que la necesitaba. No es un fallo de criptografía, es de orden de operaciones — y no se encuentra auditando el protocolo, solo auditando la implementación.

# Fase 5 · PMF, y qué mide de verdad

PMF es la primera recomendación de casi todos los informes de este área, y con razón, pero hay que saber qué deja fuera: **gestión pre-asociación** (no hay clave todavía), **tramas de control** (no llevan cuerpo cifrable), **beacons** y **los datos en claro** de FragAttacks. Solo `ieee80211w=2` cierra algo; con `1`, los clientes que no anuncien soporte negocian sin PMF.

La categoría que menos se conoce es la segunda. <mark style="background: #FF5582A6;">Las tramas de control no tienen protección de ningún tipo en ninguna versión de Wi-Fi</mark>, y el campo `Duration/ID` permite reservar hasta **32 767 µs** con una sola trama (bit 15 a 0, bits 0-14 en µs; con el bit 15 a 1 el campo pasa a ser un AID). Cada CTS falso con ese valor obliga a todo el que lo oiga a callarse 32,7 ms, así que **unas treinta por segundo silencian una celda entera** con un consumo de canal ridículo — y no hay contramedida en el estándar. No existe herramienta pública que lo haga: hay que construir las tramas con `scapy`.

Lo que PMF sí aporta, y se menciona poco, es **SA Query**: cuando el AP recibe una asociación de una MAC que ya tiene asociada, pregunta por el canal protegido existente si sigue viva. Eso es lo que impide suplantar la MAC de un cliente asociado, y la razón por la que el bypass por MAC de los portales cautivos no funciona igual en una red protegida.

# Fase 6 · El aislamiento, con el criterio al revés

MacStealer parte de una observación desarmante: <mark style="background: #ADCCFFA6;">cómo se autentica un cliente no tiene nada que ver con cómo se le enrutan los paquetes</mark>. La autenticación usa contraseñas, identidades y certificados; el enrutado usa direcciones MAC. Un atacante con credenciales válidas **propias** puede conectarse bajo la MAC de otro y recibir lo que iba dirigido a esa víctima, cifrado con su propia clave recién negociada.

Lo primero que se ejecuta son las pruebas `--c2c`, y el criterio de lectura es contraintuitivo: **el riesgo existe si el tráfico cliente-a-cliente está bloqueado**. Si no lo está, el hallazgo es otro y más grave —un insider puede atacar a los demás directamente— y la herramienta sobra.

Dos límites que definen la recomendación: el ataque **no salta VLAN** —lo dicen sus propios autores—, y la mitigación que proponen exige que la comprobación de MAC recientes se haga **sobre todos los AP del sistema de distribución** entre los que un cliente pueda hacer roaming conservando su IP, lo que en un despliegue sin controlador central no es implementable. <mark style="background: #8000E1A6;">De ahí sale el argumento técnico del informe: segmentación real por VLAN, no una casilla de «client isolation» en el controlador</mark>.

## Límites de alcance

Este playbook cubre la capa de trama. El DoS contra SAE y el canal lateral de Dragonblood tienen su propio arsenal en [[13 - Arsenal de ataque a WPA3]]; el fuzzing sistemático de gestión y control, en [[07 - Denegación de servicio contra SAE]]; 802.11r como superficie más allá de `CVE-2017-13082`, en [[04 - 802.11r Fast Transition como vector]]. El marco de autorización de un engagement Wi-Fi está en [[00 - Metodología de un engagement Wi-Fi]].

# Criterio de abandono

1. **No tienes una tarjeta soportada.** Criterio absoluto y el primero: sin ella el resultado no es «no vulnerable», es **ruido presentado como conclusión**. Para antes de empezar.
2. **Las pruebas de cordura fallan.** Todo lo posterior deja de ser interpretable. Arregla el entorno o declara la limitación.
3. **El parque es Wi-Fi 6E.** No hay tarjeta soportada con radio de 6 GHz: la auditoría de capa de trama no es ejecutable y eso va escrito en el informe como limitación técnica.
4. **La red no rekea.** El ataque de *mixed key* no va a producir nada; no inviertas tiempo en afinarlo.
5. **El aislamiento de clientes está desactivado.** MacStealer es innecesario: el hallazgo ya está, y es mayor. Cambia a ARP poisoning directo si está autorizado.
6. **Hay VLAN por usuario.** Ni MacStealer ni el ataque directo aplican; cierra esa rama y repórtalo como control efectivo.
7. **No hay dos cuentas de prueba ni objetivo controlado.** Criterio contractual: sin ellas, las fases que desconectan a alguien no existen.
8. **Ya tienes el inventario.** Con la lista de dispositivos vulnerables y sus CVE, el hallazgo está completo. <mark style="background: #FFB86CA6;">Descifrar unos kilobytes más de Kr00k no añade nada y sí una deauth más en los registros</mark>.

> [!info]+ Las notas que sostienen cada fase
> **Por qué migrar no cierra nada y el mapa de la familia**: [[00 - Por qué WPA3 no arregla la capa de trama]] · **Reinstalación de clave, las cuatro variantes y el vector de 802.11r**: [[01 - KRACK y la reinstalación de clave]] · **La clave de ceros, su detección y por qué `airdecap-ng` no sirve**: [[02 - Kr00k y la clave de ceros]] · **Los once CVE, los comandos y el falso negativo**: [[03 - FragAttacks - fragmentación y agregación]] · **Qué protege 802.11w y las cuatro categorías que deja fuera**: [[04 - Los límites reales de PMF]] · **El aislamiento que no aísla**: [[05 - MacStealer y el aislamiento que no aísla]] · **Estado del arsenal, lo que ve un WIDS y los cuatro huecos**: [[06 - Detección y arsenal de la capa de trama]]
>
> **Transversales**: [[00 - Metodología de un engagement Wi-Fi]] · [[00 - Superficie de ataque de WPA3]] · [[04 - 802.11r Fast Transition como vector]] · [[13 - Arsenal de ataque a WPA3]] · [[07 - Denegación de servicio contra SAE]] · [[03 - PMKID en 2026 y los APs que siguen respondiendo]] · [[02 - Suplantación de MAC de un cliente autorizado]] · [[01 - ARP poisoning]] · [[03 - Robo de PSK desde máquinas comprometidas]] · [[10 - Detección y evasión del evil twin]] · [[00 - Lo que cambia para el atacante en 6 GHz]]
