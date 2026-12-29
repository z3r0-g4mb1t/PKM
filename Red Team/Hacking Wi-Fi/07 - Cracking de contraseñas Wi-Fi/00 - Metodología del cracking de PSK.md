---
tags:
  - Wi-Fi/WPA
  - Tipo/Introduccion
  - Pentesting/Explotacion
  - Tipo/Playbook
Descripción: "Qué se puede crackear y qué no según el protocolo de la red, dónde se decide el éxito antes de lanzar hashcat, y por qué PMF marca la frontera del método clásico"
Fecha de actualización: 2026-12-29
Nota previa: 
Nota siguiente: "[[01 - Capturar el material criptográfico]]"
Area: "[[Cracking Wi-Fi.base|Cracking Wi-Fi]]"
---

Crackear una red Wi-Fi es un problema de **recolección**, no de cómputo. La GPU importa mucho menos que la respuesta a dos preguntas que se contestan durante el reconocimiento: <mark style="background: #ADCCFFA6;">¿este protocolo deja un verificador que se pueda atacar offline, y tengo forma de provocarlo?</mark> Si la respuesta a cualquiera de las dos es no, ningún rig arregla el ataque.

# Qué deja atacar cada protocolo

| Red | Material capturable | Ataque | Coste |
| --- | ------------------- | ------ | ----- |
| **WEP** | IV repetidos | Estadístico, sin diccionario | Minutos — ver [[10 - Cracking - PTW, FMS y KoreK]] |
| **WPA2-PSK** | 4-way handshake o PMKID | **Offline**, diccionario/máscara | Depende de la passphrase — ver [[00 - Superficie de ataque de WPA y WPA2]] |
| **WPA2 con 802.11r** | Además, `PMKR1Name` y MIC de FT (`WPA*03`/`WPA*04`) | Offline, misma PSK | Más material por la misma contraseña — [[04 - 802.11r Fast Transition como vector]] |
| **WPA3-SAE** | Nada crackeable offline | **Online** contra el AP | Decenas de intentos/segundo |
| **WPA3 transición** | Handshake WPA2 vía downgrade | Offline, como WPA2 | Igual que WPA2 |
| **WPA2/3-Enterprise** | Reto/respuesta MSCHAPv2, identidades | Offline (el reto), online (el login) | Depende del método EAP — [[06 - WPA2-Enterprise - la arquitectura que hay que atacar]] |
| **OWE / abierta** | Nada: no hay contraseña | Suplantación, no crackeo | — |

<mark style="background: #8000E1A6;">La línea que separa todo lo demás es si existe un verificador offline</mark>. WPA2 lo tiene por diseño: el MIC del segundo mensaje del handshake es una función de la contraseña que cualquiera puede recalcular. [[04 - WPA3, SAE y OWE|SAE]] lo elimina, y por eso WPA3 cambia el ataque de sitio en vez de hacerlo más caro.

# La cadena completa

```mermaid
graph LR
    A["Reconocimiento<br/>RSN IE, AKM, PMF"] --> B["Captura<br/>handshake · PMKID · medio handshake"]
    B --> C["Conversión<br/>hcxpcapngtool → 22000"]
    C --> D["Crackeo<br/>hashcat / john"]
    D --> E["Verificación<br/>conectar de verdad"]
    A -.->|"Sin verificador<br/>offline"| F["Fuerza bruta online<br/>o suplantación"]
    style B fill:#ffb86c
    style D fill:#4a8,color:#fff
```

Cada paso puede fallar por motivos distintos, y confundirlos hace perder horas:

- **El reconocimiento** decide el método. Leer el `RSN IE` de un beacon en Wireshark da AKM y `PMF` en diez segundos y evita intentar una deauth contra una red que la descarta. El detalle del elemento está en [[03 - RSN, WPA2 y el 4-way handshake]].
- **La captura** es donde se pierde más tiempo. Un `.cap` con tramas sueltas que no forman par no sirve, aunque `airodump-ng` haya escrito «WPA handshake» en la cabecera.
- **La conversión** es la que dice la verdad: `hcxpcapngtool` informa de qué pares hay y de qué calidad — ver [[02 - El formato 22000 y los message pairs]].
- **El crackeo** sólo es cuestión de diccionario y hardware.
- **La verificación** no es opcional: una passphrase capturada contra un AP falso puede no ser la de la red real.

# Señales

Lo que dicen las herramientas, traducido. <mark style="background: #ADCCFFA6;">Casi todo el tiempo perdido en este tema sale de confundir «capturé algo» con «capturé algo que sirve»</mark>.

| Lo que ves | Qué significa | A dónde va |
| - | - | - |
| `WPA*01*…***` | **PMKID**: material sin cliente y sin deauth | la vía que `PMF` no cierra → [[01 - Capturar el material criptográfico\|01]] |
| `WPA*02*…` | 4-way handshake completo | crackeo offline normal |
| `WPA*03` / `WPA*04` | material de **802.11r** (`PMKR1Name`, MIC de FT) | más verificadores por la misma PSK → [[04 - 802.11r Fast Transition como vector\|04]] |
| `M32E2 (authorized)` | el **AP validó** la contraseña en ese par | vale tal cual → crackeo |
| `M12E2 (challenge)` | par **sin confirmar** por el AP | se cracker igual, pero **hay que verificar conectando** |
| `M1M2ROGUE` | el par salió de un **AP falso** | <mark style="background: #FF5582A6;">la passphrase puede no ser la de la red real</mark>: verificación obligatoria → [[02 - El formato 22000 y los message pairs\|02]] |
| `airodump-ng` escribe «WPA handshake» pero `hcxpcapngtool` no saca ningún par | tramas sueltas que no emparejan | la cabecera de `airodump-ng` **no** es la fuente de verdad; manda la conversión |
| `MFPR` a 1 en `RSN Capabilities` | `PMF` **obligatorio** | la deauth forjada se descarta: PMKID, espera o CSA → [[02 - Forzar el handshake sin romper la red\|02]] |
| `MFPC` a 1 y `MFPR` a 0 | `PMF` **opcional** | los clientes que no lo negocien siguen siendo desautenticables |
| Deauth enviada, el cliente no se reconecta | `PMF` activo, o el cliente no estaba asociado de verdad | comprueba el bit antes de repetir la deauth |
| `pin not found` | el ataque de WPS agotó el keyspace | cierra WPS y vuelve a la vía PSK → [[WPS.base\|WPS]] |
| Ningún AKM con `SAE` y sí `PSK` en el `RSN IE` | WPA2 puro | hay verificador offline: adelante |
| `SAE` **y** `PSK` en el mismo `RSN IE` | modo **transición** de WPA3 | hay downgrade: se ataca como WPA2 → [[04 - WPA3, SAE y OWE\|SAE]] |

> [!danger]+ Sin control, no hay oráculo
> Dos controles que cuestan segundos y ahorran horas: (1) pasa **siempre** el `.cap` por `hcxpcapngtool` antes de lanzar `hashcat` —es lo único que dice si hay par y de qué calidad—, y (2) lee el `RSN IE` del beacon **antes** de la primera deauth. <mark style="background: #FF5582A6;">Una deauth contra una red con `MFPR` activo no falla con un error: simplemente no pasa nada</mark>, y eso se confunde con «el cliente no estaba».

# PMF cambió el juego

La receta clásica —desautenticar a un cliente para que se reconecte y capturar su handshake— depende de que las tramas de gestión no estén protegidas. Con **802.11w (`PMF`)** activo, la deauth forjada se descarta y esa vía muere.

> [!important]+ PMF ya no es opcional en el parque moderno
> `PMF` es **obligatorio** para certificar desde Wi-Fi 6 (2020), y WPA3 lo exige siempre. Wi-Fi 7 añade además **beacon protection**. HTB presenta la deauth como el método estándar de captura sin mencionarlo, y esa omisión es la diferencia entre un ataque que funciona y uno que no deja rastro útil. Lo que se lee en el beacon son los bits `MFPC` (capable) y `MFPR` (required) de `RSN Capabilities`.

Con `PMF` activo quedan tres vías: <mark style="background: #FF5582A6;">el **PMKID**, que no necesita cliente ni deauth</mark>; **esperar** pacientemente a una asociación natural; o forzar la reconexión por medios que `PMF` no cubre (beacons falsificados con parámetros inválidos, saturación del canal). Se desarrollan en [[01 - Capturar el material criptográfico]] y [[10 - Detección y evasión del cracking Wi-Fi]], y el catálogo completo de alternativas —con el matiz de que *beacon protection* de Wi-Fi 7 también cierra la vía del CSA— está en [[02 - Forzar el handshake sin romper la red]].

# Dónde se decide el éxito

En un engagement real la mayoría de handshakes **no se crackean**. Eso no es un fracaso del proceso: una passphrase generada por el fabricante con 12 caracteres aleatorios es matemáticamente inalcanzable, y ese resultado es un hallazgo positivo que se reporta.

Lo que sí se puede hacer es cargar el dado antes de tirarlo:

| Pregunta del reconocimiento | Qué habilita si la respuesta es sí |
| --------------------------- | ---------------------------------- |
| ¿El SSID delata al fabricante? | Keyspace de fábrica acotado — [[06 - Credenciales por defecto y keyspaces de fabricante]] |
| ¿Hay WPS activo? | Vía completamente distinta, casi siempre más rápida — ver [[WPS.base\|WPS]] |
| ¿La red es corporativa? | Identidades de usuario reutilizables — [[08 - Cracking de identidades WPA-Enterprise]] |
| ¿Hay web pública del cliente? | Jerga interna para la wordlist — [[05 - Wordlists dirigidas a redes Wi-Fi]] |
| ¿Conoces la política de contraseñas? | Máscara dirigida en vez de diccionario ciego |

<mark style="background: #FFB86CA6;">Un ataque informado por el contexto rompe en minutos lo que un `rockyou.txt` ciego no rompe nunca</mark>. Ese es todo el contenido operativo del tema; el resto son detalles de herramienta.

# El límite legal y contractual

Un handshake capturado es un **verificador de la contraseña de la red del cliente**. Sacarlo del entorno del cliente —a un rig propio, y no digamos a la nube— es un tratamiento de datos que necesita autorización explícita por escrito antes del engagement, no después de capturarlo.

En España, además, la captura de tráfico Wi-Fi ajeno encaja en el `art. 197.1 CP` (interceptación de telecomunicaciones) y el acceso posterior en el `art. 197 bis CP`. Las ondas no respetan el perímetro del cliente: en un edificio compartido se captan redes de terceros que **no** están en el alcance. Filtrar por ESSID autorizado desde el primer comando no es higiene, es lo que separa una auditoría de un delito.

# Reporte

| Pieza | Por qué el triaje la pide |
| - | - |
| ESSID y BSSID, con el **filtro de alcance** aplicado | demuestra que no se tocó una red de un tercero |
| El `RSN IE` leído: AKM, cifrado, `MFPC`/`MFPR` | es el estado de seguridad real de la red, reportable aunque no se crackee |
| Tipo de material capturado (`WPA*01`…`WPA*04`) y su *message pair* | fija si el resultado está confirmado por el AP |
| Método de obtención: PMKID, espera, CSA o deauth | el cliente necesita saber si hubo interrupción de servicio |
| Passphrase **redactada**, y la verificación de que conecta | prueba el impacto sin entregar la clave en el ticket |
| Tiempo y diccionario empleados | <mark style="background: #FFB86CA6;">una PSK que **no** cae es un hallazgo positivo</mark>: hay que decir contra qué resistió |
| Si se usó AP falso, el SSID suplantado y la ventana temporal | es actividad visible para el cliente; va documentada |

Formato y severidad: `Red Team/Pentesting/11 - Documentación y reporting/06 - Cómo redactar un hallazgo.md`.

> [!danger]+ Límites de alcance
> - El handshake es un **verificador de la contraseña del cliente**. No sale del entorno del cliente sin autorización escrita previa — ni a un rig propio, ni a la nube.
> - Filtrar por ESSID autorizado **desde el primer comando**, no al analizar: en un edificio compartido se captan redes de terceros que no están en el alcance.
> - La deauth es una **denegación de servicio**. Si no está autorizada explícitamente, la vía es PMKID o espera.
> - Una passphrase crackeada **no se usa para conectarse** más allá de la verificación mínima acordada.

# Criterio de abandono

- <mark style="background: #FF5582A6;">El `RSN IE` dice `SAE` sin modo transición</mark> → no hay verificador offline y no lo habrá. El ataque cambia de sitio: online contra el AP o suplantación. No se insiste con diccionarios.
- `MFPR` activo, sin clientes nuevos asociándose y sin PMKID en el AP → la captura está cerrada por esta vía. Mira WPS, el keyspace de fabricante, o vuelve con una ventana temporal más larga.
- `hcxpcapngtool` solo saca pares `M1M2ROGUE` y la verificación falla contra la red real → la passphrase es la que escribió un cliente contra tu AP falso, no la del cliente. Descártala y no la reportes.
- Diccionario dirigido agotado + máscara de la política de contraseñas agotada, y el SSID no delata fabricante → <mark style="background: #FFB8EBA6;">cierra como «PSK resistente»</mark>, que es un resultado, y pasa a otro frente (Enterprise, portal cautivo, cliente).
- El SSID delata fabricante pero el keyspace de fábrica no cae → comprueba que el modelo es el que crees antes de descartar el keyspace; es el fallo más común aquí.

> [!info]+ Notas que sostienen cada paso
> [[03 - RSN, WPA2 y el 4-way handshake|03 · el RSN IE y el handshake]] · [[00 - Superficie de ataque de WPA y WPA2|00 · superficie WPA2]] · [[01 - Capturar el material criptográfico|01 · captura y PMKID]] · [[02 - Forzar el handshake sin romper la red|02 · alternativas a la deauth]] · [[02 - El formato 22000 y los message pairs|02 · el formato 22000]] · [[04 - 802.11r Fast Transition como vector|04 · FT]] · [[04 - WPA3, SAE y OWE|04 · SAE y OWE]] · [[05 - Wordlists dirigidas a redes Wi-Fi|05 · wordlists dirigidas]] · [[06 - Credenciales por defecto y keyspaces de fabricante|06 · keyspaces de fábrica]] · [[06 - WPA2-Enterprise - la arquitectura que hay que atacar|06 · Enterprise]] · [[08 - Cracking de identidades WPA-Enterprise|08 · identidades Enterprise]] · [[10 - Cracking - PTW, FMS y KoreK|10 · WEP]] · [[10 - Detección y evasión del cracking Wi-Fi|10 · detección y evasión]].
