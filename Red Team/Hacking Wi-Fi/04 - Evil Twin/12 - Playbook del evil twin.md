---
tags:
  - Wi-Fi/Evil-Twin
  - Pentesting/Explotacion
  - Tipo/Playbook
Descripción: "El procedimiento del AP hostil: decidir qué clase de ataque es antes de montar nada, levantar la pila a mano y diagnosticar por qué el cliente no pica"
Fecha de actualización: 2027-01-02
Nota previa: "[[11 - Arsenal del evil twin]]"
Nota siguiente:
Area: "[[Evil Twin.base|Evil Twin]]"
---

<mark style="background: #ADCCFFA6;">Un evil twin no es «un AP con el mismo nombre»: es un conjunto de condiciones que, cumplidas, hacen que un cliente concreto prefiera tu radio a la legítima</mark>. Y lo que se obtiene al final cambia por completo según el cifrado de la red objetivo — de un verificador crackeable a nada en absoluto. Confundir los escenarios es el motivo por el que la mayoría de los intentos fracasan sin explicación.

> [!important]+ Las tres reglas de este procedimiento
> **1 · El evil twin no engaña al cliente: cumple sus requisitos.** SSID idéntico byte a byte, parámetros de seguridad **compatibles con el perfil guardado**, y más señal que el AP real. <mark style="background: #FFB86CA6;">La segunda es la que más se subestima</mark>: un perfil WPA2-PSK no se conecta a un AP abierto con el mismo SSID, un perfil SAE con `transition_disable` no se conecta a uno que solo ofrezca PSK, y un perfil Enterprise con `domain_suffix_match` no se conecta a un RADIUS cuyo certificado no case.
>
> **2 · Decide qué clase de ataque es antes de montar nada.** Solo en dos escenarios el evil twin es un ataque **criptográfico**; en el resto es un ataque **de red** (te conviertes en el gateway) o **de ingeniería social** (el usuario teclea algo). Cada uno necesita una infraestructura distinta, y elegir mal significa levantar la pila equivocada.
>
> **3 · Dos radios y `hostapd -dd`.** Una interfaz no puede estar en modo AP y en monitor a la vez, así que con una sola se levanta el twin **o** se captura, nunca ambas. Y cuando falla —que falla a menudo— <mark style="background: #8000E1A6;">un menú dice «attack failed» y `hostapd -dd` dice por qué</mark>, trama a trama.

```mermaid
flowchart TD
    A["Recon: SSID, BSSID, canal,<br/>AKM y MFPR del beacon"] --> B{"¿Qué cifrado<br/>anuncia?"}
    B -->|"Abierta u OWE"| C["Solo hace falta señal:<br/>eres un extremo válido"]
    B -->|"WPA2-PSK"| D["hostapd con wpa=2 y<br/>wpa_passphrase irrelevante"]
    B -->|"WPA2/3 transición"| E["Ofrecer SOLO PSK<br/>→ handshake crackeable"]
    B -->|"WPA3-SAE puro"| F["Nada sin la contraseña:<br/>cambia de vector"]
    B -->|"Enterprise"| G["RADIUS falso con<br/>certificado clonado"]
    D --> H{"¿Llega M2?"}
    H -->|"AP-STA-POSSIBLE-PSK-MISMATCH"| I["Medio handshake:<br/>verificar antes de reportar"]
    H -->|"No llega nadie"| J{"¿MFPR=1?"}
    J -->|"No"| K["Deauth dirigida<br/>o CSA forjado"]
    K --> H
    J -->|"Sí"| L["Sin deauth: esperar,<br/>ganar en señal, o portal"]
    E --> H
    C --> M["Infraestructura:<br/>IP + DHCP + DNS + NAT"]
    G --> N["Identidad y reto<br/>MSCHAPv2, o relay"]
    M --> O{"¿Objetivo?"}
    O -->|"Recon"| P["tshark pasivo:<br/>SNI, DNS, mDNS/LLMNR"]
    O -->|"Credenciales AD"| Q["responder -I wlan1 -wv<br/>portal hostil SIN NAT"]
    O -->|"Sesión con MFA"| R["evilginx + phishlet<br/>mantenido"]
    O -->|"Apps que no validan"| S["mitmproxy transparente"]
```

# Señales

| Señal literal | Qué significa | Acción |
| - | - | - |
| `AP-STA-POSSIBLE-PSK-MISMATCH f2:7b:…` | <mark style="background: #ADCCFFA6;">**Éxito**: el cliente completó M2 con su PSK y no coincide con la del fichero</mark> | Es la línea que hay que buscar en el log, no si el cliente «se conectó»: nunca se conectará |
| `AP-STA-CONNECTED` | El cliente entró de verdad | Solo pasa si pusiste la contraseña correcta por accidente |
| El hash sale con `*00` como *message pair* | M1+M2 marcado como `challenge`: **prueba al cliente, no a la red** | <mark style="background: #FF5582A6;">Si el usuario tenía la contraseña mal guardada, crackeas una passphrase que la red real rechaza</mark>. Verifica asociándote, o contra un par `authorized` del AP legítimo |
| `WPA: Negotiated AKM …` | Qué AKM acordó de verdad, frente al que creías ofrecer | Resuelve los fallos silenciosos de WPA3 y de modo transición |
| `nl80211: Failed to set beacon parameters` | La interfaz sigue gestionada, o no soporta modo AP | `nmcli device set wlan1 managed no` y `rfkill unblock wifi` |
| `Could not set channel for kernel driver` | El canal no está permitido en el `country_code` | Ajusta el regulatorio, no el canal |
| El cliente se asocia y se queda en `169.254.x.x` | `hostapd` **no reparte IP** | Falta la dirección en la interfaz o `dnsmasq` no escucha en ella: sin `bind-interfaces` choca con el resolvedor del sistema |
| Cliente con IP pero sin resolver | Falta `dhcp-option=6` | <mark style="background: #8000E1A6;">La opción 6 es donde se gana el ataque</mark>: el cliente acepta el DNS del DHCP sin cuestionarlo |
| Resuelve y navega, pero no ves el tráfico | **IPv6**, o DoH en el navegador | `net.ipv4.ip_forward` deja IPv6 intacto, y el cliente resuelve por los RA. Es lo **primero** que hay que mirar si el MITM va a medias |
| «Sin acceso a Internet» y el portal no salta | Estás **bloqueando** las URL de detección en vez de responderlas | Para que el navegador cautivo se abra hace falta contestar con un 302; para MITM silencioso, responderlas correctamente y dejarlas pasar |
| El cliente pregunta por un SSID aleatorio y tu AP contesta | Karma encendido sin querer | <mark style="background: #FF5582A6;">Es a la vez la mejor detección (`KARMAOUI`) y el mejor test de tu propio montaje</mark>: compruébalo antes del engagement con un `iw scan ssid` aleatorio |
| `MFPR=0` en el beacon del AP real | La deauth sigue siendo palanca | Con `MFPR=1` —lo normal desde Wi-Fi 6— caen deauth, deauth de difusión y CSA de golpe |
| El AP real salta de canal al detectar interferencia | Tu deauth fijada se queda hablando sola | Es lo que resuelve el *DoS Pursuit mode*, que sigue al AP **incluso cambiando de banda** |
| `VERSION_STR "2.10"` en `master` de `hostapd-mana` | <mark style="background: #FF5582A6;">Clonar `master` no da la base 2.12</mark> | `git clone --branch 2.12`: sin eso no hay `sae_pwe` ni los overrides de RSN |
| `--mana` y `--mana-wpa` juntos en `berate_ap` | Incompatibles por diseño: la captura exige desactivar los ataques MANA | **No captura nada y no da ningún error visible** |
| `--payload` sin valor en EAPHammer | Su ayuda dice `payload.msi`; el código usa **`profile.msi`** | Un comando que asuma el nombre de la ayuda no encuentra el fichero |
| `"Please download our secure profile to continue."` | El texto por defecto de `--dl-form-message` | Cadena constante idéntica en todas las instalaciones: firma trivial. Cámbiala |
| Un `401 WWW-Authenticate: NTLM` desde un nombre sin puntos | Windows responde **automáticamente** con las credenciales del usuario | La zona de intranet cubre `http://portal/` y `http://wpad/`: el usuario no ve nada |
| `responder` saca un `NetNTLMv2` | Hash de una cuenta de dominio, sin tocar TLS ni pedir nada | <mark style="background: #8000E1A6;">Es lo más rentable de un evil twin corporativo</mark>; `hashcat -m 5600`, o relay si la firma SMB está desactivada |
| Algo aparece descifrado en `mitmproxy` sin haber instalado nada | Esa aplicación acepta cualquier certificado | **Es un hallazgo reportable por sí solo** |
| Un fallo de validación de certificado RADIUS en el cliente | El parque **sí** valida | No solo no entregas credenciales: dejas un registro explícito de suplantación. Un intento contra un parque bien configurado es **más** ruidoso |
| Autenticación NTLM a un host no inventariado (4624/4776) | Quedó escrito en el DC, fuera de tu alcance | No hay evasión: solo la decisión de si ese ruido entra en el alcance |
| `--auth sae` rechazado por EAPHammer | Acepta `open`, `wpa-psk`, `wpa-eap`, `owe`, `owe-transition`, `owe-psk` | `--transition-ssid` es de **OWE**, no del downgrade de WPA3 |
| `wifiphisher` instalado desde los paquetes de la distro | Es la **v1.4, de enero de 2018** | Presupone deauth como palanca universal: falla en silencio contra cualquier cosa certificada desde Wi-Fi 6 |
| El repositorio se llama `evilginx2` | La herramienta es **Evilginx 3** (v3.3.0) | Los phishlets de la v2 son incompatibles |

> [!danger]+ Control de alcance
> Tres líneas concretas. **Responder a todo en una oficina** significa que todos los dispositivos del edificio intentan asociarse a tu AP: degrada la red, dispara el WIDS y, con un alcance acotado a un departamento, puede sacarte del contrato — `macaddr_acl=1` **y** `mana_macacl=1`, porque sin el segundo la ACL filtra la asociación pero no las respuestas de probe, y el AP sigue contestando a todo el mundo. **Entregar un ejecutable o un certificado** es modificar el estado de un endpoint, no observar la red: capturar un hash NTLM es pasivo desde el punto de vista del cliente, <mark style="background: #FF5582A6;">instalar una CA no lo es</mark>, y necesita la categoría de carga acordada por escrito. Y **el ruido del servidor no es negociable**: el intento de autenticación queda en el DC, en el RADIUS o en el IdP, infraestructura a la que no tienes acceso. En un red team con objetivo de sigilo, capturar un hash puede ser precisamente lo que active la respuesta.

# Fase 1 · Recon y decisión

El SSID puede venir del beacon del propio sitio, de bases de wardriving, de las convenciones de nombre del cliente o —la vía más rentable y la menos «Wi-Fi» de todas— de **un equipo comprometido**: en Windows, `netsh wlan show profile name="X" key=clear` entrega la PSK en claro, y **sin privilegios de administrador**. Un solo portátil da la PNL de su usuario con credenciales, que es más de lo que cualquier cosecha pasiva produce en una semana.

La cosecha clásica de la PNL por `Probe Request` dirigidos es hoy residual: los sistemas operativos modernos escanean en pasivo, usan MAC aleatoria **por SSID** al conectarse y solo preguntan por SSID concretos si están marcados como ocultos. De ahí salen dos consecuencias operativas:

- <mark style="background: #FF5582A6;">La MAC que el cliente usa contra tu AP falso **no es la misma** que usa contra el real</mark>. Eso rompe la correlación entre el cliente visto en el reconocimiento y el que picó, y hay que planificar la evidencia en consecuencia — y hace que la lista blanca funcione contra dispositivos con MDM y mal contra teléfonos personales.
- **Una red «oculta» reintroduce exactamente la fuga que los SO cerraron.** Sus clientes la gritan allá donde vayan. Es un hallazgo concreto que reportar, y también el único escenario donde Karma sigue rindiendo.

Lo que se decide aquí es el escenario, y con él todo lo demás:

| Red objetivo | Qué se obtiene | Requisito |
| - | - | - |
| Abierta u **OWE** | Tráfico y MITM completo | Solo señal: el atacante es un extremo válido del DH |
| **WPA2-PSK** | Medio handshake (M1+M2) crackeable, o la PSK por portal | Señal, o deauth si PMF no es obligatorio |
| **WPA2/3 transición** | Handshake WPA2 crackeable | Ofrecer solo PSK |
| **WPA3-SAE puro** | <mark style="background: #FFB86CA6;">Nada, salvo que ya conozcas la contraseña</mark> | Conceptualmente imposible: no hay herramienta y no puede haberla |
| **Enterprise** | Reto MSCHAPv2, identidades, o acceso directo por relay | Que el cliente no valide el certificado |

# Fase 2 · El caso base: medio handshake contra PSK

La asimetría del 4-way handshake es que <mark style="background: #ADCCFFA6;">el cliente envía M2 —con un MIC calculado con su PSK— **antes** de que el AP haya demostrado nada</mark>. No hace falta completar el handshake: hace falta llegar a M2. El MIC es función de la PSK real, del ESSID y de los dos nonces, todos conocidos por el atacante, así que es un oráculo offline completo.

La configuración es mínima y tiene cuatro detalles que importan: `wpa=2` es un **mapa de bits** (`1` WPA, `2` RSN, `3` ambos), no un número de versión; `wpa_passphrase` solo hace falta para que `hostapd` arranque, y que **no** coincida es lo que confirma el éxito; `auth_algs=1` porque con Shared Key muchos clientes modernos ni lo intentan; y `rsn_pairwise=CCMP` sin TKIP salvo que el AP real lo anuncie, porque cualquier diferencia es detectable.

Para que el cliente llegue, las vías están ordenadas por ruido: esperar una asociación natural (cero), más señal que el AP real (cero en el aire, `OVERPOWERED` si el WIDS lo tiene activo), deauth dirigida, deauth de difusión, CSA forjado. <mark style="background: #FF5582A6;">Las tres últimas no existen contra una red con PMF obligatorio</mark>, que es lo normal desde Wi-Fi 6.

La variante de portal —levantar el AP **abierto** y pedir la PSK— cambia el planteamiento: un cliente con perfil WPA2 guardado no se asocia solo a un AP abierto con el mismo SSID, tiene que elegirlo a mano, y por eso ese ataque **necesita que la red real no funcione**. Depende de dos cosas que a menudo no se dan: un handshake capturable contra el que validar y PMF desactivado para mantener la deauth.

# Fase 3 · La pila, a mano

Cuatro piezas, y cada una falla de una forma reconocible: la radio, el direccionamiento, la resolución de nombres y el reenvío. Los parámetros que evitan los errores caros son `driver=nl80211` (sin él no arranca), `hw_mode` correcto por banda —**no es «velocidad»**—, `ieee80211n=1` **con** `wmm_enabled=1`, que es su requisito, y el canal igual al real, porque un twin en otro canal no compite.

Sobre el DNS hay una decisión de sigilo que se toma aquí: `address=/#/` redirige todo y es el «DNS blackhole» de los frameworks, pero <mark style="background: #FFB8EBA6;">es más ruidoso de lo que parece</mark> — rompe las comprobaciones de conectividad de forma que el cliente muestra «sin Internet», revienta actualizaciones y telemetría, y eso genera alertas en el EDR del endpoint. Un envenenamiento selectivo con `server=` para el resto deja la red funcionando y pasa mucho más desapercibido.

Y la detección de portal cautivo decide si el navegador se abre solo o el usuario ni lo ve: responder las URL conocidas con un 302 abre el navegador cautivo; responderlas correctamente y dejarlas pasar lo mantiene cerrado. **No responderlas en absoluto** produce «sin acceso a Internet» y no abre nada, que es el peor de los tres resultados.

# Fase 4 · Qué hacer una vez dentro

El «veo todo lo que hace» de los tutoriales de 2015 no describe 2026: la mayor parte del tráfico es TLS con HSTS precargado, *pinning* en las apps móviles y DNS cifrado. Lo que queda es concreto y acotado, y conviene saberlo antes de montar nada. <mark style="background: #FFB86CA6;">Los metadatos de conexión, el SNI, las consultas DNS y mDNS/LLMNR/NBT-NS son suficientes para un informe serio</mark>: inventario del dispositivo, servicios corporativos que usa, nombre de máquina y de dominio. Eso es reconocimiento interno obtenido desde el aparcamiento.

`sslstrip` ya casi no rinde —HSTS, lista precargada y HTTPS por defecto lo neutralizaron—; queda la grieta de los dominios sin HSTS a los que se llega escribiendo el nombre a pelo, y las aplicaciones no-navegador que no validan. Y para ver contenido HTTPS de verdad solo hay tres vías: que el usuario instale tu CA, que ya controles el MDM (en cuyo caso no necesitas el Wi-Fi) o **que la app no valide el certificado** — que es la única que produce hallazgos, y se detecta en minutos con `mitmproxy --mode transparent`.

El orden de ejecución importa: **el reconocimiento pasivo va primero y no rompe nada**, mientras que `responder` y los proxies transparentes degradan la experiencia del usuario y generan telemetría en el endpoint. En un engagement con una sola ventana, media hora de escucha pasiva suele dar más contexto que dos horas de MITM agresivo.

# Fase 5 · El portal hostil, el que no pide nada

El ataque menos documentado del repertorio y el más efectivo contra Windows corporativo. <mark style="background: #ADCCFFA6;">No hay formulario, no hay contraseña que teclear, no hay ingeniería social: el sistema operativo hace el trabajo</mark>. El cliente se asocia, comprueba si hay portal, recibe un 302, abre el navegador cautivo, se encuentra un `401 WWW-Authenticate: NTLM` desde un nombre sin puntos, y Windows responde automáticamente con las credenciales del usuario porque considera que ese host está en la zona de intranet.

**La ausencia deliberada de salida a Internet es la configuración, no un descuido**: con salida, la comprobación de portal tiene éxito, el navegador cautivo no se abre y el ataque no se dispara.

Dos piezas que casi nadie usa: `--pivot`, que levanta todo menos el servidor SMB para dejarle el 445 libre a un `ntlmrelayx` —sin él los dos procesos chocan y el relay no arranca—, y el **trípode**, levantar los tres tipos de red a la vez con el mismo SSID en BSS distintos (abierto, PSK, Enterprise), porque un cliente con perfil WPA2 no se asocia a un AP abierto y viceversa. El límite del trípode es el hardware: cada BSS necesita una MAC virtual y `iw list` dice cuántos soporta el driver — muchas tarjetas USB baratas soportan exactamente uno.

# Fase 6 · Sesión con MFA

Un portal clásico captura usuario y contraseña, y con MFA eso ya no sirve. Un **proxy inverso** sí: la víctima ve el sitio auténtico porque *es* el sitio auténtico, introduce el código legítimamente, y el atacante se queda con la **cookie de sesión** emitida después del MFA correcto. Derrota TOTP, SMS, push de aprobación y *number matching*. <mark style="background: #FFB86CA6;">Lo único que no derrota es FIDO2/WebAuthn</mark>, porque la credencial está vinculada al **origen** y la comprobación la hace el navegador, no el servidor — ese es el argumento técnico que justifica recomendar passkeys en un informe.

> [!warning]+ Presupuesta el phishlet como una tarea, no como una descarga
> Sin un phishlet correcto, Evilginx no hace nada, y el autor declara explícitamente que **no mantiene ni da soporte para phishlets** en la versión libre. Los de los grandes proveedores se rompen con cada cambio en el flujo de login, y los que circulan por GitHub suelen estar desfasados o sabotados. <mark style="background: #FF5582A6;">Que Evilginx Pro venda como primer argumento una base de phishlets «tested and maintained» lo confirma desde la propia fuente</mark>. Un plan que dé por hecho que «se usa evilginx y ya está» se queda sin ataque el primer día.

Mientras no haya passkeys, la mitigación práctica es el **acceso condicional por dispositivo conforme**: no impide el robo de la cookie, impide su uso desde la máquina del atacante.

# Fase 7 · Huella y reporte

El evil twin se detecta en tres capas, y las contramedidas del atacante solo aplican a una: **la radio** se puede falsificar con esfuerzo, **el cliente** casi no, y **el servidor** no se puede tocar en absoluto.

Las dos señales de radio que hunden el ataque son las que ninguna guía menciona: **el mismo BSSID visto desde dos posiciones** —clonar el BSSID resuelve el problema del inventario y *crea* éste— y **los números de secuencia incoherentes** de dos emisores con el mismo BSSID y contadores independientes. Con sensores en varias plantas, ambas son triviales de correlacionar.

Y hay un error conceptual que se repite: **rotar la MAC del AP no es evasión**. Aleatorizar es buena práctica para el cliente que escanea y contraproducente para el AP que suplanta — cambia el BSSID, que es justo lo que no debe cambiar, y multiplica los BSSID desconocidos. Tampoco evade bajar la potencia (si no ganas al AP real el cliente no va), usar un SSID ligeramente distinto (el perfil guardado no encaja), emitir pocos minutos (un WIDS detecta en segundos) ni esconderse en un canal libre (el cliente escanea todos).

Lo que sí reduce la huella, por rendimiento: **no usar deauth**, ACL de lista blanca con `mana_macacl=1`, clonar el certificado RADIUS en sujeto y emisor, envenenar solo lo justo del DNS, y limitar la ventana temporal.

Para el informe, el hallazgo central vale **aunque el crackeo fracase**: <mark style="background: #8000E1A6;">demostrar que un portátil corporativo entrega su verificador, o su hash NTLM, a cualquier AP con el SSID correcto es el hallazgo</mark>, y la recomendación no depende de que la contraseña caiga. Las siete que se escriben: PMF obligatorio en todos los SSID · passkeys en vez de MFA por código · `ca_cert` y `domain_suffix_match` en el suplicante · desactivar LLMNR y NBT-NS y exigir firma SMB · WIPS con varios sensores · **no ocultar el SSID** · acceso condicional por dispositivo conforme.

La penúltima sorprende siempre al cliente porque va en contra de lo que su proveedor le vendió: ocultar el SSID no impide nada —cualquier escáner lo recupera de la primera reasociación— y obliga a todos sus clientes a anunciarlo a gritos allá donde vayan. Y una aclaración que también hay que dar: **la protección de beacons no detecta un evil twin**; firma los beacons de un AP con su BIGTK, pero no dice nada de un BSSID nuevo que emite los suyos con su propia clave.

## Límites de alcance

Este playbook cubre el AP hostil. Forzar el handshake sin deauth tiene su propio catálogo en [[02 - Forzar el handshake sin romper la red]]; el evil twin contra Enterprise, en [[08 - WPA2-Enterprise, evil twin y robo de credenciales]]; el downgrade de transición, en [[05 - WPA3 en modo transición y downgrade]]; y por qué contra SAE puro no hay ataque, en [[05 - Evil twin contra SAE y el collider]]. El relay de NTLM y la explotación del hash pertenecen a [[MITM de red.base|MITM de red]] y al área de Active Directory.

# Criterio de abandono

1. **WPA3-SAE puro sin la contraseña.** No es que falte herramienta: conceptualmente no se puede completar SAE sin conocerla. Cambia de vector el mismo día.
2. **`MFPR=1` y el cliente no se mueve.** Sin deauth, el twin depende de que el cliente reinicie el Wi-Fi o cambie de ubicación. Si la ventana es corta, no va a ocurrir.
3. **El cliente valida el certificado RADIUS.** Además de no obtener nada, has dejado un registro explícito de suplantación. Insistir solo multiplica las alertas.
4. **Una sola radio.** No se puede levantar el twin y capturar a la vez: sin la segunda interfaz el escenario de medio handshake no se cierra. Resuélvelo antes, no durante.
5. **El `fingerprint` del beacon no se aproxima.** Contra un WIPS con varios sensores, un twin que solo clona SSID y BSSID se detecta en un minuto — y no existe herramienta que genere las directivas de `hostapd` desde una captura.
6. **El parque es moderno y parcheado.** Karma y MANA tienen coste de ruido alto y rendimiento casi nulo; sin IoT viejo ni redes ocultas, no los enciendas.
7. **No hay phishlet mantenido para el IdP objetivo.** Sin él, Evilginx no hace nada. Declara la limitación y reorienta la entrega.
8. **La carga no está en el alcance.** Criterio contractual: sin la categoría acordada por escrito, la rama de entrega de binario o de CA no existe.
9. **Ya tienes el material.** Medio handshake verificado, un `NetNTLMv2`, o el inventario del dispositivo con su dominio: eso cierra el hallazgo. Seguir con MITM agresivo solo suma telemetría en el endpoint.

> [!info]+ Las notas que sostienen cada fase
> **Las cuatro vías de asociación y qué se obtiene por red**: [[00 - Anatomía de un evil twin]] · **Qué filtra todavía el cliente, y de dónde sale el SSID**: [[01 - La lista de redes preferidas como superficie]] · **El caso base y la verificación del `challenge`**: [[02 - Evil twin contra WPA2-PSK]] · **Por qué Karma murió y qué arregló MANA**: [[03 - Karma, MANA y las respuestas dirigidas]] · **Estado real de cada framework**: [[04 - Frameworks automatizados y cuál usar]] · **La pila a mano y el checklist de diagnóstico**: [[05 - La infraestructura del AP hostil]] · **Qué material queda en 2026**: [[06 - Del AP hostil al MITM]] · **El ataque sin interacción y el trípode**: [[07 - Portales hostiles y entrega de carga]] · **El proxy inverso y el problema de los phishlets**: [[08 - evilginx y el robo de sesión con MFA]] · **Qué puede de verdad cada cacharro**: [[09 - Hardware de campo - Flipper, ESP32 y Pineapple]] · **Las tres capas de detección y las evasiones inútiles**: [[10 - Detección y evasión del evil twin]] · **El set completo y los cuatro huecos**: [[11 - Arsenal del evil twin]]
>
> **Transversales**: [[02 - Forzar el handshake sin romper la red]] · [[02 - El formato 22000 y los message pairs]] · [[05 - WPA3 en modo transición y downgrade]] · [[05 - Evil twin contra SAE y el collider]] · [[08 - WPA2-Enterprise, evil twin y robo de credenciales]] · [[07 - Reconocimiento de una red WPA2-Enterprise]] · [[04 - Los límites reales de PMF]] · [[02 - Alertas y uso como WIDS]] · [[03 - IPv6 - RA spoofing y DHCPv6 con mitm6]] · [[08 - SSL Stripping]] · [[00 - Lo que cambia para el atacante en 6 GHz]]
