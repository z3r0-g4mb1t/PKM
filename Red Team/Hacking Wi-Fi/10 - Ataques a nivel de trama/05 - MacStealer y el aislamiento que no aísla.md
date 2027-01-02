---
tags:
  - Wi-Fi/Trama
  - Pentesting/Explotacion
Descripción: "CVE-2022-47522: autenticarse con credenciales propias bajo la MAC de otro para robar su tráfico pendiente, idéntico en WPA1, WPA2 y WPA3"
Fecha de actualización: 2026-12-16
Nota previa: "[[04 - Los límites reales de PMF]]"
Nota siguiente: "[[06 - Detección y arsenal de la capa de trama]]"
Area: "[[Trama.base|Trama]]"
---

<mark style="background: #ADCCFFA6;">La idea es de una simplicidad desarmante: **cómo se autentica un cliente no tiene nada que ver con cómo se le enrutan los paquetes**</mark>. La autenticación usa contraseñas, identidades 802.1X y certificados; el enrutado, después, usa direcciones MAC. Un atacante con credenciales válidas propias puede conectarse **bajo la MAC de otro** y recibir lo que iba dirigido a esa víctima.

Es `CVE-2022-47522`, y es el ataque más reciente y más aplicable de esta familia.

# El ataque en tres pasos

```mermaid
sequenceDiagram
    participant V as Víctima
    participant AP as AP vulnerable
    participant A as Atacante (insider)
    V->>AP: Petición HTTP a example.com
    AP->>AP: La reenvía a Internet
    A->>V: Desconexión forzada
    Note over A: Suplanta la MAC de la víctima
    A->>AP: Se conecta con SUS PROPIAS credenciales
    AP->>A: La respuesta de example.com,<br/>cifrada con la clave DEL ATACANTE
```

| Paso | Qué pasa |
| ---- | -------- |
| 1 | Se espera a que la víctima **pida** algo |
| 2 | Se la desconecta **antes de que llegue la respuesta** |
| 3 | El atacante se conecta con su MAC y **con sus credenciales legítimas** |

<mark style="background: #FFB86CA6;">Lo decisivo del paso 3: el atacante no necesita las credenciales de la víctima</mark>. Usa las suyas, que son válidas, y el AP le cifra el tráfico pendiente de la víctima con la clave recién negociada **del atacante**. No hay nada que descifrar.

# Quién está expuesto

El README lo acota, y la lista es específica:

| Escenario | Por qué |
| --------- | ------- |
| **Redes Enterprise con usuarios que desconfían entre sí** | Cada uno tiene credenciales propias válidas |
| **Hotspots públicos con Passpoint** (Hotspot 2.0) | Conexión automática y segura… entre desconocidos |
| Redes WPA2/WPA3 domésticas **con aislamiento de clientes** | El aislamiento es justo lo que se elude |
| **Hotspots con WPA3 SAE-PK** | Contraseña pública compartida, pero el AP es auténtico → [[06 - SAE-PK y la red pública con contraseña conocida]] |

> [!important]+ El ataque **no** salta VLAN
> *"We remark that our attack cannot bypass VLANs. In other words, based on current experiments, our attack cannot be used to exploit a device in another VLAN."*
>
> <mark style="background: #8000E1A6;">Eso convierte la segmentación por VLAN en la contramedida estructural</mark>, y es coherente con la recomendación de fondo de todo este área: el aislamiento a nivel de puerto o de VLAN funciona donde el "client isolation" del AP no.

# Por qué WPA3 no ayuda

> *"The attack is identical against Enterprise WPA1, WPA2 and WPA3 networks."*

<mark style="background: #FF5582A6;">Es el mismo patrón que FragAttacks</mark>: el fallo está en la relación entre autenticación y enrutado, que no cambió con WPA3 → [[00 - Por qué WPA3 no arregla la capa de trama]].

Y hay un matiz operativo importante: el ataque **sólo tiene sentido si el aislamiento de clientes está activado**. Su propio README lo dice: *"if client isolation is disabled, a malicious insider can just directly attack other clients"*. Sin aislamiento no hace falta MacStealer; hace falta `bettercap`.

| Red | Vector correcto |
| --- | --------------- |
| Sin aislamiento de clientes | ARP poisoning directo → [[01 - ARP poisoning]] |
| **Con aislamiento de clientes** | **MacStealer** |
| Con VLAN por usuario | Ninguno de los dos |

# Probarlo

| | |
| - | - |
| Repositorio | [`vanhoefm/macstealer`](https://github.com/vanhoefm/macstealer) |
| Último *push* | **2025-12-17** |
| Estrellas | 562 |

El repositorio incluye **pruebas de aislamiento de clientes**, que son lo primero que hay que ejecutar: si el aislamiento no está activo, este ataque es innecesario y el hallazgo es otro (y más grave).

```shell-session
# 1 · Comprobaciones de cordura (con las credenciales de la víctima)
$ sudo ./macstealer.py wlan0 --ping

# 2 · El ataque por defecto
$ sudo ./macstealer.py wlan0

# 3 · Con el atacante en otro AP del mismo SSID
$ sudo ./macstealer.py wlan0 --other-bss
```

| Comando | Qué prueba |
| ------- | ---------- |
| `--ping` | Conecta **como la víctima** y mide el comportamiento de retransmisión del servidor |
| `--ping --flip` | Lo mismo, pero conectando **como el atacante** |
| *(sin flags)* | La variante por defecto del robo de MAC |
| `--other-bss` | El atacante se asocia a **otro AP/BSS** de la misma red |
| **`--c2c wlan1`** | Tráfico cliente-a-cliente en capa Ethernet: **ARP poisoning** |
| **`--c2c-eth wlan1`** | Lo mismo con paquetes **DNS** |
| `--server <ip>[:puerto]` | Qué servidor usar para la prueba |

> [!important]+ Las pruebas `--c2c` son las que miden el aislamiento
> `wlan0` es la víctima y `wlan1` el atacante; ambas tienen que ver las mismas redes, así que deben soportar las mismas bandas y canales. Por defecto las dos se conectan al **mismo** AP/BSS; `--other-bss` las reparte.
>
> Y el criterio de lectura es contraintuitivo: *"The MAC address stealing vulnerability should be considered a risk in practice if client-to-client traffic is **blocked** in any of the above two tests"*. <mark style="background: #8000E1A6;">Es decir, que el aislamiento **funcione** es lo que convierte a MacStealer en relevante</mark> — si no bloquea nada, el atacante no necesita este ataque.

> [!danger]+ Requiere credenciales válidas y desconectar a una persona
> El ataque presupone un *malicious insider*: hay que tener credenciales legítimas de la red. Y el paso 2 es desconectar a un usuario real en un momento concreto.
>
> <mark style="background: #FFB8EBA6;">En una auditoría eso significa dos cuentas de prueba y un objetivo controlado</mark>, no clientes reales. El marco está en [[00 - Metodología de un engagement Wi-Fi]].

# La mitigación, y por qué es difícil

La propuesta de los autores es que el AP **impida temporalmente conectarse con una MAC usada hace poco**, salvo que el cliente demuestre ser el mismo:

| Caso | Cómo se demuestra |
| ---- | ----------------- |
| PSK compartida | Conectando con la **PMK cacheada** asociada a esa MAC |
| **Multi-PSK** (per-station PSK, *Identity PSK*) | Usando la **misma contraseña** que antes con esa MAC |
| MAC nueva o misma contraseña | Conexión normal |
| Misma MAC, **contraseña distinta** | Espera forzada de un tiempo predefinido |

> [!warning]+ La comprobación tiene que ser de todo el sistema de distribución
> *"this check must be done over all APs that are part of the same distribution system, and more specifically, over all APs that clients can roam between while keeping their current IP address."*
>
> <mark style="background: #FF5582A6;">Eso es lo que hace la mitigación costosa</mark>: no basta con que cada AP recuerde sus MAC recientes; hay que compartir ese estado entre todos los AP entre los que un cliente puede hacer roaming. En un despliegue sin controlador central, eso no es implementable.

La mención de **multi-PSK** merece atención aparte: es la técnica de dar una PSK distinta a cada estación manteniendo un solo SSID, y aquí aparece como habilitador de la defensa. Es también la respuesta al problema de la PSK compartida de [[03 - Robo de PSK desde máquinas comprometidas]].

# Qué reportar

Dónde encaja esta prueba dentro de la auditoría de capa de trama: [[07 - Playbook de los ataques a nivel de trama]].

| Hallazgo | Severidad |
| -------- | --------- |
| El aislamiento de clientes **no está activado** | **Media**: ataque directo entre usuarios |
| Aislamiento activado pero eludible por MacStealer | Media: el control no cumple su promesa |
| Sin VLAN ni segmentación por usuario | Media-Alta en Enterprise |
| Passpoint o SAE-PK sin segmentación | Alta: usuarios desconocidos en el mismo dominio |

<mark style="background: #8000E1A6;">La recomendación que cierra todas es la misma: segmentación real, no "client isolation"</mark>. Es el argumento técnico —respaldado por que el propio ataque no salta VLAN— para pedir VLAN por usuario o por grupo en lugar de confiar en una casilla del controlador.

> [!info]+ Fuentes de esta nota
> Mecánica del ataque, los tres pasos, la lista de escenarios afectados, la afirmación de que no salta VLAN, la equivalencia entre WPA1/2/3, la precondición del aislamiento y las mitigaciones propuestas (incluida la de multi-PSK y el requisito de cubrir todo el sistema de distribución), citadas del [README de `vanhoefm/macstealer`](https://github.com/vanhoefm/macstealer), consultado el 2026-12-16. `CVE-2022-47522` es el identificador asignado según ese mismo repositorio. Último *push* y estrellas, de la API de GitHub.
