---
tags:
  - Wi-Fi/Trama
  - Pentesting/Explotacion
Descripción: "Los once CVE de 2021 separados en diseño e implementación, los comandos de prueba exactos y el falso negativo que produce usar la tarjeta equivocada"
Fecha de actualización: 2026-12-16
Nota previa: "[[02 - Kr00k y la clave de ceros]]"
Nota siguiente: "[[04 - Los límites reales de PMF]]"
Area: "[[Trama.base|Trama]]"
---

<mark style="background: #ADCCFFA6;">FragAttacks ataca cómo 802.11 trocea y agrupa tramas, no cómo las cifra</mark>. Tres de los fallos son **de diseño del estándar** —no se pueden parchear, sólo mitigar— y el resto son de implementación. Afectan a *"all protected Wi-Fi networks"*, WPA3 incluido, porque CCMP y GCMP son idénticos en ambos.

# Los tres de diseño

| CVE | Nombre | Qué permite |
| --- | ------ | ----------- |
| **`CVE-2020-24588`** | **A-MSDU** (§3) | Tratar una trama cifrada legítima como si contuviera varias |
| **`CVE-2020-24587`** | **Mixed key** (§4) | Reensamblar fragmentos cifrados con claves distintas |
| **`CVE-2020-24586`** | **Fragment cache** (§5) | Mezclar fragmentos de la sesión anterior con la nueva |

## A-MSDU: el flag que no se autentica

Una trama 802.11 puede llevar varios paquetes agrupados (*A-MSDU*). Qué es cada cosa lo dice **un bit de la cabecera**, y ese bit no está cubierto por el MIC.

```mermaid
graph LR
    A["Trama cifrada<br/>legítima"] --> B["El atacante cambia<br/>el flag A-MSDU"]
    B --> C["El receptor la interpreta<br/>como varios paquetes"]
    C --> D["El primero es el original;<br/>el resto los controla<br/>el atacante"]
```

<mark style="background: #FFB86CA6;">El atacante no descifra nada: cambia la interpretación de algo ya cifrado</mark>. Si consigue que el cliente envíe un paquete con contenido parcialmente controlado —por ejemplo haciéndole visitar un recurso suyo—, puede convertirlo en una inyección de trama arbitraria en la red.

La mitigación del estándar es que el receptor valide el flag, pero el diseño sigue permitiendo la ambigüedad.

## Mixed key y fragment cache

| Fallo | Precondición |
| ----- | ------------ |
| **Mixed key** | Que la red **rekee** la PTK con frecuencia |
| **Fragment cache** | Que el cliente se reconecte, y que el atacante haya inyectado un fragmento antes |

El README es explícito sobre la primera: *"When running the mixed key test against an AP, the AP must be configured to regularly (e.g. every minute) [rekey]"*. <mark style="background: #FF5582A6;">Esa precondición es la que hace al ataque poco práctico</mark>: casi ninguna red rekea cada minuto, y sin rekeying no hay dos claves que mezclar.

# Los ocho de implementación

Estos sí son bugs, y los importantes son los de aceptación de texto plano:

| CVE | Qué acepta indebidamente |
| --- | ------------------------ |
| `CVE-2020-26140` | **Tramas en claro en una red protegida** |
| `CVE-2020-26143` | **Tramas en claro fragmentadas** en una red protegida |
| `CVE-2020-26147` | Mezclar fragmentos cifrados y en claro |
| `CVE-2020-26145` | Fragmentos de difusión en claro como tramas completas |
| `CVE-2020-26144` | A-MSDU en claro con cabecera RFC1042 de EAPOL |
| `CVE-2020-26146` | Reensamblar fragmentos con números de paquete no consecutivos |
| `CVE-2020-26139` | Reenviar EAPOL de un remitente no autenticado |
| `CVE-2020-26142` | Procesar tramas fragmentadas como tramas completas |

<mark style="background: #8000E1A6;">`CVE-2020-26140` es el peor de la lista y el más fácil de probar</mark>: un dispositivo que acepta tramas en claro dentro de una red cifrada permite **inyección trivial de paquetes** sin conocer ninguna clave. No hace falta nada más.

# Las pruebas, con sus comandos

La notación `I,E,P` describe la secuencia de fragmentos: `I` el inicial, `E` cifrado (*encrypted*), `P` en claro (*plaintext*).

| Comando | Qué confirma si tiene éxito |
| ------- | --------------------------- |
| `ping I,P` | <mark style="background: #FF5582A6;">Acepta tramas en claro</mark> → `CVE-2020-26140` |
| `ping I,P,P` | Acepta tramas en claro **fragmentadas** → `CVE-2020-26143` |
| `ping I,E,P` | Mezcla cifrado y claro → `CVE-2020-26147` |
| `ping I,P,E` | *"trivial to inject plaintext frames ... if fragmentation is being used"* |
| `eapol-amsdu I,P` | A-MSDU con EAPOL en claro → `CVE-2020-26144` |
| `ping I,P --bcast-ra` | Ping unicast dentro de una trama de difusión en claro → `CVE-2020-26145` |
| `ping I,E,E --amsdu` | A-MSDU fragmentado; *"not all devices can properly receive"* |
| `linux-plain` | Variante específica de Linux |

```shell-session
# Probar un AP (su config va en research/client.conf)
$ sudo ./fragattack.py wlan0 ping I,P
$ sudo ./fragattack.py wlan0 ping I,P,P
$ sudo ./fragattack.py wlan0 eapol-amsdu I,P

# Probar un CLIENTE: --ap va ANTES del comando
$ sudo ./fragattack.py wlan0 --ap ping I,P
```

> [!important]+ `--ap` no significa "atacar un AP": significa **probar un cliente**
> Es la confusión más fácil de cometer con esta herramienta, y su nombre invita a ella. Con `--ap` el tool **monta un AP propio** —SSID `testnetwork`, contraseña `abcdefgh`— al que hay que conectar el dispositivo que se quiere auditar; por defecto el cliente debe pedir IP por DHCP. Para cambiar el canal u otras propiedades de ese AP se edita `research/hostapd.conf`.
>
> <mark style="background: #FF5582A6;">Para probar un **AP** no se usa `--ap`</mark>: se configura la red objetivo en `research/client.conf`, que es un fichero de `wpa_supplicant` corriente. Y el parámetro va **antes** del comando: la forma canónica del README es `./fragattack.py wlan0 [--ap] $COMMAND`.

Antes de cualquier prueba hay que pasar las de cordura. El README avisa: si falla la prueba de comportamiento básico, *"the (default) mixed key attack and cache attack will likely also fail"* — es decir, un resultado negativo ahí invalida las pruebas posteriores.

# El falso negativo que arruina la auditoría

> [!danger]+ La tarjeta equivocada dice "seguro" cuando no lo es
> *"Only specific wireless network cards are supported. This is because some network cards may overwrite the sequence or fragment number of injected frames, or may reorder frames of different priority, and this interferes with the test tool (i.e. the tool might say a device is secure although it's not)."*
>
> <mark style="background: #FF5582A6;">No es que la herramienta falle: es que informa de seguridad donde hay vulnerabilidad</mark>. Un informe hecho con una tarjeta no soportada afirma lo contrario de la realidad.

| Tarjeta | USB | 5 GHz | Modo mixto | Modo inyección |
| ------- | --- | ----- | ---------- | -------------- |
| **Alfa AWUS036ACM** | Sí | **Sí** | Driver parcheado | **Sí** |
| Intel Wireless-AC 8265 | No | Sí | Driver parcheado | Sí |
| Intel Wireless-AC 3160 | No | Sí | Driver parcheado | Sí |
| Netgear WN111v2 | Sí | No | Driver parcheado | Sí |
| Alfa AWUS036NHA | Sí | No | Driver y firmware | Driver y firmware |
| TP-Link TL-WN722N **v1.x** | Sí | No | Driver y firmware | Driver y firmware |
| Technoethical N150 HGA | Sí | No | Driver y firmware | Driver y firmware |
| Alfa AWUS036ACH | Sí | Sí | **No** | Sí |

Y el autor recomienda explícitamente: *"I recommend using the test tool in mixed mode."*

| Modo | Qué es |
| ---- | ------ |
| **Mixed** | El recomendado: una sola interfaz hace todo |
| **Injection** | Una segunda interfaz sólo para inyectar |
| **Hwsim** | Simulación: para desarrollo, no para auditar |

<mark style="background: #FFB8EBA6;">El proyecto distribuye además una imagen USB en vivo con la herramienta y los drivers modificados preinstalados</mark>, que es la vía práctica: compilar los drivers parcheados a mano es la parte que más tiempo consume.

# Estado en 2026

| | |
| - | - |
| Repositorio | [`vanhoefm/fragattacks`](https://github.com/vanhoefm/fragattacks) |
| Último *push* | 2025-04-29 |
| Estrellas | 1 337 |

| Escenario | Estado |
| --------- | ------ |
| Clientes y APs actualizados | Mitigados los de implementación |
| Los tres de diseño | <mark style="background: #FFB86CA6;">Mitigados en el receptor, no eliminados</mark> |
| IoT, industrial, médico de 2019-2021 | Vulnerables, sin ruta de parche |
| WPA3 | **Idéntico a WPA2**: no ayuda |

Su uso realista es el de [[00 - Por qué WPA3 no arregla la capa de trama]]: **probar dispositivos** y documentar cuáles no tienen soporte, no tomar la red. El orden de las pruebas y qué hacer con cada resultado están en [[07 - Playbook de los ataques a nivel de trama]].

> [!info]+ Fuentes de esta nota
> Todos los CVE, los comandos de prueba con su notación, las frases sobre precondiciones y falsos negativos, la tabla de tarjetas con sus modos, la recomendación de modo mixto y la existencia de la imagen USB, del [README de `vanhoefm/fragattacks`](https://github.com/vanhoefm/fragattacks), consultado el 2026-12-16; los once CVE se extrajeron del propio texto del README. El paper es *"Fragment and Forge: Breaking Wi-Fi Through Frame Aggregation and Fragmentation"*, Mathy Vanhoef, USENIX Security 2021. Último *push* y estrellas, de la API de GitHub.
