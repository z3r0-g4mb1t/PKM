---
tags:
  - Wi-Fi/Enterprise
  - Pentesting/Explotacion
  - Tipo/Playbook
Descripción: "El procedimiento del engagement completo - priorizar por acceso concedido y no por dificultad, enumerar el gateway antes que los diccionarios y cerrar con impacto de negocio"
Fecha de actualización: 2027-01-02
Nota previa: "[[13 - Arsenal del engagement Wi-Fi corporativo]]"
Nota siguiente: ""
Area: "[[Wi-Fi corporativo.base|Wi-Fi corporativo]]"
---

Este es el procedimiento del **encargo entero**: del aparcamiento al controlador de dominio y de vuelta al informe. El alcance y lo que hay que tener firmado están en [[00 - El engagement Wi-Fi corporativo]]; la mecánica de cada tecnología, en el [[15 - Playbook de ataque a WPA2|playbook de WPA2]] y el [[14 - Playbook de ataque a WPA3|de WPA3]]. Aquí se decide **en qué orden** y **cuándo parar**.

> [!important]+ Las tres reglas
> **1 · El orden de prioridad no es el de dificultad: es el de acceso que concede.** Romper la PSK de la red de invitados no vale nada si está bien segmentada, y una credencial Enterprise lo vale todo. <mark style="background: #FF5582A6;">Un engagement que gasta tres días en la red fácil y llega al último día a la Enterprise ha invertido el esfuerzo</mark>.
>
> **2 · El gateway se enumera antes de lanzar diccionarios largos, no después.** La configuración de un AP o de un controlador entrega las PSK de todas sus WLAN y el secreto RADIUS. Resuelve de golpe lo que el crackeo no consigue en días, y cuesta un `nmap`.
>
> **3 · El sigilo se planifica al revés de lo que parece.** La radio es la parte llamativa y la que casi nadie vigila; lo que enciende todas las alarmas es un `secretsdump` rutinario. Quien gaste el presupuesto de sigilo en el AP falso lo estará gastando donde no hace falta.

```mermaid
flowchart TD
    V["Ventana 24/7 negociada<br/>+ lista de SSID + filtro BPF"] --> R["Reconocimiento por sede:<br/>un BSSID, una fila, una vía"]
    R --> P{"Prioridad por<br/>acceso concedido"}

    P -->|"1º Enterprise (MGT)"| E["¿Valida el certificado?<br/>→ credencial de dominio"]
    P -->|"2º PSK del parque"| K["WPS → PMKID → handshake"]
    P -->|"3º WPA3 transición"| T["Ofrecer solo PSK"]
    P -->|"4º Guest abierta"| G["Segmentación y aislamiento,<br/>no el portal"]
    P -->|"5º Red fantasma"| M["Responding: 0 → MANA dirigido"]

    E --> A["Asociarse DE VERDAD<br/>con la credencial"]
    K --> A
    T --> A
    M --> A
    G --> GW
    A --> GW["Gateway / WLC:<br/>config, PSK, secreto RADIUS"]
    GW --> SEG{"¿Hay ruta al<br/>LAN corporativo?"}
    SEG -->|No| FIN["Segmentación funciona:<br/>hallazgo positivo, se cierra"]
    SEG -->|Sí| AD["Inventario · reintentar TODO<br/>con cada credencial nueva"]
    AD --> IMP["Impacto de negocio<br/>+ cronología con marcas de tiempo"]
    FIN --> IMP
    IMP --> C["Cierre: retirada de cajas,<br/>destrucción de material"]
```

# Señales

| Lo que ves | Lo que significa | Qué haces |
| - | - | - |
| `AUTH` = `MGT` | 802.1X: la credencial es de **dominio**, no de la red | Sube al primer puesto de la cola, sea cual sea su dificultad |
| Un solo BSSID de once con WPS activo | El ESS **no es homogéneo** | Tratar el SSID como unidad hace perder justo el AP explotable |
| `WPS` = `2.0` en vez de `0.0` | Vía que devuelve la PSK **directamente** | Se agota antes que cualquier crackeo |
| `wps_locked: 2` | <mark style="background: #FF5582A6;">**Sin especificar**, no «desbloqueado»</mark> | El enum de reaver es `UNLOCKED, WPSLOCKED, UNSPECIFIED`: un 2 no autoriza una fuerza bruta |
| `Responding: 0` / `Advertising: 0` en Kismet | Red fantasma: clientes buscando un AP que no existe | MANA dirigido, sin modo *loud* y sin adivinar nada |
| Un cliente emitiendo probe requests **dirigidas** | Dispositivo antiguo, perfil de red oculta o equipo gestionado | Objetivo de calidad: el resto de la flota ya no pregunta |
| `AP-STA-POSSIBLE-PSK-MISMATCH` | El cliente completó M2 con su PSK | Medio handshake en la mano |
| Solo `IEEE 802.11: authenticated` y nada más | <mark style="background: #8000E1A6;">La ausencia de mensaje **es** el diagnóstico</mark> | El cliente espera 802.1X: cambia el AP falso a Enterprise |
| `MANA EAP Identity Phase 0: DOMINIO\usuario` | Sin `anonymous_identity` | Enumeración de cuentas de dominio desde el aparcamiento, en pasivo |
| `MANA EAP GTC | usuario:contraseña` | Dos hallazgos, no uno | Aceptó servidor desconocido **y** aceptó negociar GTC: se arreglan en sitios distintos |
| hashcat termina en `Exhausted` | La passphrase está fuera del espacio recorrido | **No es un fallo**: se reporta con diccionarios, reglas, candidatas y horas de GPU |
| `Basic realm=<Producto>` en el gateway | Nombre del producto → versión → CVE | Identificar el producto decide todo lo demás |
| Un exploit público del CVE que no funciona | <mark style="background: #FFB86CA6;">No descarta la vulnerabilidad</mark> | Los scripts asumen rutas, versiones de PHP y payloads concretos: reprodúcelo a mano con Burp |
| `ip route` con ruta a un rango interno desde la guest | La red de invitados **no está segmentada** | Hallazgo estructural, antes de tocar nada más |
| `nmap -sn` sobre el /24 de guest devuelve otros invitados | Sin aislamiento de clientes | La comprobación de un minuto que más veces produce hallazgo |
| `BUILTIN\Users:(OI)(CI)(F)` sobre `wwwroot` | Control total para cualquier usuario del dominio | `.aspx` → `SeImpersonate` → SYSTEM |
| `No entries found!` en Kerberoasting | Cero SPN | Es el primer disparo con cualquier credencial: barato y a veces decisivo |
| Shares visibles **sin** permiso de lectura | El mapa de lo que abrirán las credenciales siguientes | **Anótalos**: reintentar el inventario con cada cuenta nueva es lo que hace la cadena |
| Un host con un único puerto web que devuelve `403` | Host «aburrido» | `-p-` antes de descartarlo: así apareció el 5985 |
| Contraseñas Cisco **tipo 7** en una config | Reversibles en local, sin crackear | Y su valor no es el switch: es la **reutilización** en la cuenta de dominio del administrador de red |
| `31d6cfe0d16ae931b73c59d7e0c089c0` entre los hashes crackeados | El hash vacío de cuentas deshabilitadas | Incluirlo infla la cifra y **desacredita el informe** en cuanto el cliente lo revise |
| Dos cuentas con el mismo NT hash | Misma contraseña | Hallazgo de primer orden aunque ninguna se craquee: el hash sirve igual para PtH |
| El RADIUS deja de ver a un usuario que sigue en el edificio | Está autenticado contra **otra cosa** | La señal más limpia de evil twin desde el lado cableado, y casi nadie la monitoriza |

> [!danger]+ Control antes de encender la tarjeta
> - **El filtro de alcance es evidencia, no comodidad.** `--bpf` compilado o `--essid`/`--bssid`, y documentado en el informe. <mark style="background: #FF5582A6;">Las ondas no respetan el perímetro contratado</mark>: en España capturar tráfico ajeno encaja en el `art. 197.1 CP`, y la autorización del cliente no cubre a terceros que nunca la firmaron.
> - **En un hospital, el DoS no es una formalidad.** Una desautenticación masiva puede tumbar equipamiento clínico conectado. Dirigida, corta, o nada.
> - **Suplantar la MAC de un cliente autorizado es una acción destructiva encubierta**: dos estaciones con la misma MAC en la misma celda colisionan y desconectan al usuario legítimo.
> - **El portal hostil es ingeniería social** y muchos RoE la excluyen por defecto. Si está autorizado, acuerda además qué se hace con las credenciales recogidas y cómo se destruyen.
> - **Sin `--handshake-capture`, el portal acepta cualquier cosa** que teclee el usuario y el informe acaba con una contraseña inventada.
> - **Nunca `sed -i` sobre la wordlist compartida.** A partir de ahí, cualquier otro ataque que use ese fichero probará candidatas con el prefijo pegado y fallará sin motivo aparente.
> - **La fuerza bruta contra el panel del gateway puede bloquear el acceso administrativo del cliente.** En un controlador en producción eso es un incidente.
> - **Nada de alto impacto sin discutirlo antes.** Si una vía prometedora exige un cambio disruptivo, se documenta el ataque y su viabilidad; no se ejecuta y se explica después.

# 0 · La ventana es una decisión técnica

Muchos ataques inalámbricos dependen de que haya clientes conectados, así que la franja horaria cambia el repertorio disponible:

| Momento | Qué habilita |
| - | - |
| Inicio de jornada | Asociaciones masivas → handshakes **sin provocar nada** |
| Horario laboral | Clientes activos → evil twin, portal hostil, MITM |
| Madrugada | PMKID y reconocimiento sin molestar a nadie |
| Fin de semana | El AP está, los clientes no → solo PMKID y WPS |

<mark style="background: #8000E1A6;">Negociar una ventana amplia sustituye ruido por paciencia</mark>: con acceso a la hora punta se capturan handshakes sin emitir una sola trama, lo que es a la vez más sigiloso y menos arriesgado para el cliente. Es la negociación que más rinde de todo el encargo, y se hace antes de firmar.

Si hay varias sedes, el patrón es una **caja de ataque por emplazamiento**, con tres radios: monitor, master y managed. Con dos adaptadores hay que alternar y se pierden capturas. Y conviene resolver los conflictos de servicios antes de desplazarse, no en la sede: `NetworkManager` reclama las interfaces, `wpa_supplicant` interfiere con el modo monitor y `systemd-resolved` ocupa el puerto 53 que `dnsmasq` necesita.

# 1 · Reconocimiento: una fila por BSSID

El objetivo es concreto: para cada SSID en alcance, **qué AKM y si tiene PMF**. Con esas dos respuestas el árbol queda decidido y se ahorran horas contra vías cerradas.

| SSID | BSSID | Canal | AKM | PMF | WPS | Clientes | Vía prevista |
| - | - | - | - | - | - | - | - |
| `WCD` | `10:7B:…` | 1 | PSK | No | **2.0** | 0 | PIN WPS |
| `PRT` | `9C:9A:…` | 1 | **PSK+SAE** | Sí | — | 1 | Downgrade |
| `SEC` | `D8:D4:…` | 1 | SAE | **Sí** | — | 0 | Online / documentar |
| `BYOD` | `FE:E1:…` | 1 | PSK (**TKIP**) | No | 0.0 | 1 | Handshake + portal |
| `INT` | — | — | — | — | — | 1 probando | MANA dirigido |

Esa tabla es a la vez el plan de ataque y el esqueleto del apartado de enumeración del informe: anotar `PMF: No` y `TKIP` ya son **dos hallazgos reportables antes de haber atacado nada**.

Tres cosas que `airodump-ng` no dice y hay que sacar de la captura o de Kismet: el RSN IE completo (sus dos columnas no bastan para decidir entre downgrade, PMKID y evil twin), los **elementos de override** de 2026 —un RSNE que dice `PSK` puede ser WPA3 disfrazada— y la correlación cliente↔AP sostenida en el tiempo, que es lo que descubre las redes fantasma.

Y un concepto que conviene tener claro porque el material de formación lo invierte: varios BSSID con el mismo SSID **no es una red ad-hoc**, es un **ESS**, el despliegue normal de cualquier organización. Confundirlo lleva a conclusiones erróneas sobre segmentación y sobre qué se puede suplantar.

# 2 · Atacar por orden de acceso concedido

## Enterprise primero, aunque parezca lo difícil

Es la única rama cuyo botín es una **cuenta de Active Directory**, así que va primera aunque el reconocimiento ofrezca una PSK servida en bandeja. La prueba diagnóstica es un AP falso con un certificado que imite al real —`Subject` e `Issuer` copiados de la captura del EAP legítimo, que viaja en claro—, y hay tres desenlaces: el cliente rechaza (control que funciona, y se reporta), el cliente acepta y negocia un método débil (dos hallazgos), o la red usa EAP-TLS y el objetivo se mueve al host y a la PKI.

El procedimiento completo, con el orden interno y el relay, está en [[15 - Playbook de ataque a WPA2]].

## PSK, por coste y ruido

WPS si existe —devuelve la clave directamente—, luego PMKID, que **no requiere clientes ni desautenticar a nadie**, y solo después la deauth dirigida de dos o tres tramas. En un hospital esa diferencia es la que separa un ataque aceptable de uno que interrumpe servicio.

Cuando el diccionario se agota sin resultado queda el portal hostil, que no depende de la entropía de la contraseña porque **se la pide al usuario**. Funciona por tres razones que siguen vigentes: el contexto es creíble (el usuario acaba de perder la conexión y aparece una página diciendo que el router se actualiza), no hay indicador de seguridad que consultar (un portal cautivo es HTTP por diseño) y nadie ha entrenado para esto (la formación antiphishing habla de correos, no de portales Wi-Fi). De ahí sale un hallazgo doble: **la técnica funciona y no hay control que la detecte**.

## Guest: el hallazgo no es el portal

Es la **segmentación**. Tras asociarse, tres comprobaciones de un minuto —otros clientes alcanzables, rutas hacia rangos internos, DNS interno respondiendo— valen más que cualquier bypass del portal. Y el argumento decisivo del informe no requiere atacar nada: en una red abierta sin OWE, cualquiera con una tarjeta en modo monitor **lee el tráfico de todos los invitados sin asociarse siquiera**.

Lo que ya no funciona: `sslstrip` y la interceptación TLS de 2015. HSTS y su lista de precarga hacen que el navegador rechace la degradación y no ofrezca el botón de continuar. La excepción que lo mantiene útil aquí es **el propio portal cautivo**, que tiene que interceptar la primera petición y por eso sigue sirviéndose por HTTP — pero las credenciales que se capturan son las del portal, no las de la banca del usuario.

# 3 · El gateway, antes que los diccionarios largos

Recuperar una clave no es el final: es el punto desde el que empieza el trabajo. El primer objetivo tras asociarse es **siempre la puerta de enlace**.

```shell-session
$ ip addr show wlan0 && ip route
$ sudo nmap -sC -sV -p- --open 10.3.141.1
```

| Botín | Valor |
| - | - |
| `wpa_passphrase` de cada WLAN | <mark style="background: #8000E1A6;">Las PSK que no cayeron por diccionario</mark> |
| Secreto compartido RADIUS | Permite suplantar al autenticador y descifrar los atributos MPPE de cualquier sesión capturada |
| Credenciales de gestión | Reutilización contra el dominio |
| Tabla de clientes / DHCP | Inventario de dispositivos del cliente |
| Mapa de VLAN | La respuesta a «¿está segmentado?» por escrito |

En un despliegue real el objetivo equivalente no es un AP doméstico sino un **WLC** —Cisco, Aruba, Ruckus, UniFi—. Cambia la interfaz, no el razonamiento: su configuración exportada contiene lo mismo. Y la recomendación transversal es la más barata de todo el informe: la interfaz de gestión de la infraestructura inalámbrica **no debe ser alcanzable desde la red de clientes**, ni de invitados ni corporativa. Es una ACL, no un proyecto.

# 4 · Del Wi-Fi al dominio

El punto de partida es modesto: una cuenta sin privilegios y una IP. <mark style="background: #FFB86CA6;">El hallazgo estructural ya está ahí</mark>, antes de tocar AD: la red inalámbrica no está segmentada del entorno corporativo. Se reporta aunque la cadena no llegue más lejos.

Lo que rige esta fase es una sola disciplina: **reintentar el inventario completo con cada credencial nueva**. Los recursos que aparecen sin permiso de lectura en la primera enumeración suelen ser exactamente los que abren los siguientes dos saltos, y la lista de lo inaccesible es lo que convierte una enumeración en una cadena.

| Disparo inicial | Por qué se prueba aunque falle |
| - | - |
| Kerberoasting | Es el primer disparo con cualquier credencial válida: barato y a veces decisivo |
| AS-REP Roasting | Además **enumera usuarios**: el error distingue cuenta inexistente de cuenta sin el flag |
| Módulos de NetExec (`gpp_password`, `enum_ca`) | Segundos de coste; GPP y AD CS son fallos frecuentes |
| Inventario de shares | Se anota lo negado, para reintentarlo después |

Y el patrón que se repite en casi todos los engagements: **las credenciales no están en los sistemas, están en los ficheros** — scripts de automatización, backups de configuración, documentación. El salto de privilegio local suele venir de un permiso mal puesto, no de un exploit.

Dos avisos de versión que cuestan tardes: `JuicyPotato` solo funciona hasta Server 2016 —el vector del CLSID de BITS está cerrado desde Windows 10 1809— y la familia vigente es `PrintSpoofer`/`GodPotato`/`SigmaPotato`; y el flujo de BloodHound con `neo4j start` corresponde a la edición **legacy**, superada por BloodHound CE, que se despliega con Docker Compose y usa un `SharpHound` distinto.

# 5 · Demostrar impacto, no privilegio

Llegar a Domain Admin impresiona a un público técnico y no le dice nada al comité que paga la auditoría. En un hospital, el impacto son historias clínicas, no hashes.

| Comprobación | Qué demuestra |
| - | - |
| Recursos sensibles accesibles a cualquier administrador | Falta de RBAC |
| Exfiltración de datos **ficticios** sin alerta | No hay DLP ni control de salida |
| Reutilización de contraseñas en hipervisores y equipos de red | Un compromiso se propaga fuera del dominio |
| Creación de cuenta privilegiada sin alerta | El SOC no monitoriza lo mínimo |
| Volcado del NTDS sin alerta | Falta detección de la acción más ruidosa que existe |

<mark style="background: #FFB8EBA6;">Las dos últimas son las más valiosas y las que más se olvidan</mark>: no miden la seguridad preventiva, miden la capacidad de detección. Por eso hay que registrar **fecha y hora exactas de cada acción relevante**, de modo que el cliente pueda cruzarlas con sus registros y ver qué llegó a su SIEM y qué no. Ese cruce suele ser la parte más apreciada del informe.

Y nada de esta fase se toca sin autorización específica: la evidencia de que se pudo acceder a un recurso es **la ruta y los permisos, no su contenido**. Nunca se sacan ficheros reales ni se toman capturas sin redactar.

# 6 · Ordenar los hallazgos por la cadena, no por el CVSS

El orden del informe no es el de gravedad técnica aislada, sino el de **dependencia**: primero lo que permite todo lo demás.

1. Suplantación de red Enterprise → credenciales de dominio.
2. Red inalámbrica sin segmentar del LAN corporativo.
3. Todo lo demás: permisos de escritura, contraseñas en ficheros, reutilización, WPS, modo transición, gateway sin parchear, PMF ausente, fuga de identidad, TKIP, sin aislamiento de clientes.

Arreglar los dos primeros rompe el ataque aunque los otros diez sigan ahí, y esa jerarquía es lo que convierte una lista en una recomendación accionable. Si el cliente solo puede aplicar tres medidas: `ca_cert` + `domain_suffix_match` por GPO/MDM, segmentar la VLAN inalámbrica con NAC, y **alertar sobre la telemetría que ya se está generando** —WLC y RADIUS—, que no requiere comprar nada. <mark style="background: #8000E1A6;">El WIPS es la cuarta, no la primera</mark>: detecta bien el ataque llamativo, y el que abre el dominio —un cliente aceptando un certificado— no genera ninguna alerta de radio.

Y lo que **falló** también es entregable. Un WIDS que detecta el rogue AP, un cliente que rechaza el certificado, un WPA3 sin modo transición: cada intento fallido documentado demuestra qué controles funcionan, que es información por la que el cliente ha pagado igual.

## Cierre

| Tarea | Detalle |
| - | - |
| Aviso de fin de pruebas | Con resumen de hallazgos críticos |
| Retirada de artefactos | Webshells, binarios, temporales |
| Retirada de las cajas de ataque | Son equipos propios en sedes del cliente |
| Registro de cambios | Todo lo subido y modificado, **aunque se haya revertido** |
| Cronología con marcas de tiempo | Para el cruce con los registros del cliente |
| Destrucción de material | Handshakes, hashes, credenciales — **documentada** |

La última no es opcional: los handshakes capturados son verificadores de la contraseña del cliente y a menudo contienen identidades de personas. Su borrado forma parte del cumplimiento del RGPD y se declara en el informe.

## Límites de alcance

- Un pentest inalámbrico se hace desde donde llega la señal, no entrando en el edificio. Los ataques físicos son otro encargo.
- Tocar la configuración de un AP, aunque se tenga acceso administrativo, exige autorización escrita.
- El crackeo fuera del entorno del cliente necesita constar en el RoE: el material sale de sus instalaciones.
- La contención automática del WIPS del cliente puede estar haciendo DoS contra el AP del vecino. Es un hallazgo que conviene revisar **durante** el engagement, y una recomendación que los clientes agradecen.
- Las credenciales recogidas por portal hostil son de personas concretas: su custodia y destrucción se pactan antes, no después.

# Criterio de abandono

1. El reconocimiento no encuentra ninguna red en alcance con clientes, y la ventana no incluye horario laboral. Sin clientes no hay evil twin, ni handshake, ni identidades: renegocia la franja antes de gastar días.
2. La flota rechaza el AP falso Enterprise y la PSK resiste el presupuesto pactado. **El control funcionó**: cierra con el esfuerzo cuantificado y pasa al resto de SSID.
3. Se obtuvo acceso a la red pero `ip route` no ofrece ninguna ruta fuera del segmento inalámbrico y el NAC contiene al dispositivo. La segmentación funciona y es un hallazgo positivo: no fuerces la cadena.
4. El gateway está parcheado, con credenciales fuertes y fuera de alcance desde la red de clientes. Los tres controles que importan están puestos.
5. La credencial de dominio obtenida no abre nada tras reintentar el inventario completo, y no hay más credenciales que cosechar. Cierra la cadena en el hallazgo del punto de entrada, que ya es el grave.
6. La única vía que queda exige ingeniería social o DoS y el RoE los excluye. No es abandono: es un hallazgo documentado con su evidencia de viabilidad.
7. El hallazgo siguiente exigiría tocar datos clínicos, personales o de producción sin autorización específica. Se para, se documenta la ruta y los permisos, y se pide la autorización; nunca al revés.
8. Queda tiempo pero no vías nuevas. Entonces el mejor uso de la ventana es la **cronología para el cruce con el SIEM** del cliente, no un ataque más: suele tener más recorrido que otro hallazgo.

> [!info]+ El sub-tema completo
> **Encuadre y reconocimiento** · [[00 - El engagement Wi-Fi corporativo]] · [[01 - Reconocimiento de un parque de APs]]
> **Por tipo de red** · [[02 - Redes guest y portales cautivos]] · [[03 - WPA2-PSK en un engagement]] · [[04 - Evil twin y portales hostiles]] · [[05 - WPA3 en modo transición y downgrade]] · [[06 - WPA3-SAE - fuerza bruta online y sus límites]] · [[07 - Karma y MANA]] · [[08 - WPA2-Enterprise, evil twin y robo de credenciales]]
> **Del Wi-Fi al dominio** · [[09 - Explotación del gateway inalámbrico]] · [[10 - Del Wi-Fi al dominio - la cadena]] · [[11 - Post-explotación y valor para el cliente]]
> **Las dos caras del oficio** · [[12 - Detección y evasión en entorno corporativo]] · [[13 - Arsenal del engagement Wi-Fi corporativo]]
> **Transversales** · [[15 - Playbook de ataque a WPA2|Playbook de WPA2]] · [[14 - Playbook de ataque a WPA3|Playbook de WPA3]] · [[00 - Metodología del pentest Wi-Fi|Metodología]] · [[11 - Arsenal de cracking Wi-Fi|Cracking]] · [[06 - Cómo redactar un hallazgo|Redactar un hallazgo]] · [[15 - Cierre del engagement|Cierre]] · [[04 - Interfaces, chipsets y drivers|Chipsets]]
