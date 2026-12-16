---
tags:
  - Wi-Fi/WPA3
  - Pentesting/Explotacion
Descripción: "Los vectores de DoS que el diseño sin estado de SAE deja abiertos, los CVE reales por fabricante, cómo los encuentra WPAxFuzz y por qué casi nunca se lanzan"
Fecha de actualización: 2026-12-16
Nota previa: "[[06 - SAE-PK y la red pública con contraseña conocida]]"
Nota siguiente: "[[08 - OWE - la arquitectura de Enhanced Open]]"
Area: "[[WPA3.base|WPA3]]"
---

SAE paga su resistencia al crackeo con **trabajo criptográfico por cada intento**: derivar el `PWE`, multiplicar puntos de curva, mantener estado por cada intercambio a medias. <mark style="background: #FFB86CA6;">Un atacante que no sabe la contraseña puede obligar al AP a hacer todo ese trabajo por él</mark>, y ése es el vector de denegación de servicio que el diseño no elimina, sólo encarece.

Esta nota documenta lo que existe, con los CVE reales. **No es una invitación a lanzarlo**: el último apartado explica por qué casi nunca se ejecuta en un engagement.

# Por qué SAE es atacable por agotamiento

El intercambio es **sin estado hasta el `Confirm`**: el AP acepta un `Commit` de cualquier MAC, deriva el `PWE` para ese par de direcciones y guarda el estado esperando el `Confirm` que puede no llegar nunca.

```mermaid
graph TD
    A["Atacante: Commit con MAC aleatoria"] --> B["AP: deriva PWE<br/>(bucle HnP o H2E)"]
    B --> C["AP: calcula su scalar y element"]
    C --> D["AP: guarda estado de la sesión"]
    D --> E["AP: responde Commit"]
    E --> F{"¿Llega el Confirm?"}
    F -->|Nunca| G["Estado retenido<br/>hasta expirar"]
    G --> H["Repetir con otra MAC<br/>hasta agotar tabla o CPU"]
```

La contramedida del estándar es el **anti-clogging token**: cuando hay demasiados intercambios a medias, el AP responde `status_code = 76` con un token que el cliente debe devolver en su siguiente `Commit`. El AP no guarda estado hasta recibirlo, así que el coste vuelve al atacante. En `hostapd`:

```text
# SAE threshold for anti-clogging mechanism (dot11RSNASAEAntiCloggingThreshold)
# This parameter defines how many open SAE instances can be in progress at the
# same time before the anti-clogging mechanism is taken into use.
#sae_anti_clogging_threshold=5 (deprecated)
#anti_clogging_threshold=5
```

<mark style="background: #FFB8EBA6;">El nombre viejo está deprecado en 2.12</mark>: la directiva actual es `anti_clogging_threshold`, sin prefijo. Una configuración copiada de un tutorial de 2020 puede estar usando una clave que ya no se interpreta.

# Los vectores concretos

| Vector | Mecanismo | Contramedida |
| ------ | --------- | ------------ |
| **Inundación de `Commit`** | MAC aleatorias; el AP deriva PWE por cada una | `anti_clogging_threshold` |
| **Errores de sincronización** | `Commit`/`Confirm` fuera de orden contra un cliente concreto | `sae_sync` (3 en 2.12, antes 5) |
| **`send-confirm` manipulado** | Romper el contador anti-replay de una sesión ajena | Validación del contador |
| **Downgrade de grupo repetido** | `status_code = 77` en bucle | Elemento Rejected Groups (sólo con H2E) |
| **Identificador de contraseña inesperado** | `Commit` con un `password_identifier` que el AP no espera | Corregido en hostapd 2.12 |

> [!important]+ `sae_sync` es un arma de doble filo
> La directiva existe para defenderse: *"The offending SAE peer will be disconnected if more than this many synchronization errors happen"*. <mark style="background: #FF5582A6;">Pero el "peer ofensor" se identifica por MAC</mark>, así que un atacante que suplante la MAC de un cliente legítimo y genere errores de sincronización consigue que el AP **expulse a ese cliente**. Es un DoS dirigido a una víctima concreta construido sobre una defensa. Bajar `sae_sync` endurece el AP contra la inundación y lo hace más fácil de usar contra un cliente concreto.

El quinto vector es una corrección reciente y conviene conocer su fecha. El `ChangeLog` de hostapd 2.12 (7 de agosto de 2026) incluye literalmente:

> [!quote]+ `hostapd/ChangeLog`, v2.12
> *"reject unexpected SAE password identifier to avoid DoS attack against a specific STA"* y *"mandate use of SAE H2E when using password identifiers"*

Es decir: hasta 2.11 inclusive, un `Commit` con un identificador de contraseña inesperado podía usarse para **tirar a un cliente concreto**. Un AP con firmware anterior a agosto de 2026 sigue expuesto.

# `dragondrain`: la PoC de los autores

La inundación de `Commit` tiene herramienta publicada desde 2019, y es la de los propios autores de *Dragonblood*. Su objetivo declarado es *"to cause a high CPU usage on the target"*, con una aplicación que conviene retener: **vaciar la batería de un dispositivo**.

```shell-session
$ ./dragondrain -d wlan0 -a AA:BB:CC:DD:EE:FF -c 6 -b 54 -n 20 -r 200
```

| Opción | Significado |
| ------ | ----------- |
| `-d` | Interfaz (obligatoria) |
| `-a` | MAC del AP objetivo (obligatoria) |
| `-c` | Canal |
| `-b` | Tasa de inyección en Mbps |
| `-n` | **Cuántas MAC suplantar** |
| `-r` | Tramas por segundo |
| `-g` | Grupo criptográfico (p. ej. `-g 21` para P-521) |

> [!important]+ El hallazgo contraintuitivo: menos MAC funcionan mejor
> El README documenta algo que invierte la intuición: *"some APs can only handle a small number of concurrently connected clients"*, de modo que la mayoría de handshakes forjados fracasa antes de costarle nada al AP. <mark style="background: #8000E1A6;">La recomendación de los autores es suplantar **pocas** direcciones</mark> —el flujo de arranque empieza con `-n 1` para ver si se esquiva el anti-clogging, y sólo sube a `-n 20` si no—. Inundar con cientos de MAC es menos eficaz que insistir con veinte.
>
> El precio es el hardware: `dragondrain` **exige una tarjeta Atheros** con el módulo `ath_masker` cargado, porque necesita que la tarjeta asienta tramas dirigidas a MAC suplantadas. Los autores confirman el AWUS036NHA y el TP-Link WN722N **v1** (la v2 ya no es Atheros). Ver [[13 - Arsenal de ataque a WPA3]].

`airgeddon` v12.10 empaqueta dos ataques de DoS contra WPA3 como *plugins*, llamados en su propia documentación **"WPA3 Dragon Drain DoS"** y **"WPA3 Cookie Guzzler DoS"**, junto a un *"MFP status analysis (disabled, capable or required)"* que es la comprobación de PMF hecha por menú.

# Los CVE reales, por fabricante

Son fallos de implementación encontrados por fuzzing, no del protocolo. La lista verificada del proyecto `WPAxFuzz`:

| CVE | Afectados | Capa | CVSS |
| --- | --------- | ---- | ---- |
| `CVE-2021-37910` | **Todos los modelos ASUS RX** | SAE | 5,3 |
| `CVE-2021-40288` | TP-Link **AX10v1** | SAE | 7,5 |
| `CVE-2021-41753` | D-Link **DIR-X1560 / DIR-X6060** | SAE | 7,5 |
| `CVE-2021-41788` | MediaTek mt7603E/7612/7613/7615/7622/7628/7629/7915 | SAE | 7,5 |
| `CVE-2022-32654` … `32659` | ~30 SoC MediaTek | Tramas de gestión | 6,7 |
| `CVE-2022-32666` | mt7603/7613/7615/7622/7628/7629/7915/7916/7981/7986/8365 | Tramas de control | 7,5 |
| `CVE-2022-46740` | Huawei **WS7100-20** | Tramas de gestión | 6,5 |

<mark style="background: #8000E1A6;">El patrón es claro y sirve para priorizar el reconocimiento</mark>: la concentración en SoC MediaTek no es casualidad, es que un mismo *driver* cerrado está dentro de routers de muchas marcas. Identificar el chipset —por OUI, por *fingerprint* de beacon, por la web de administración— vale más que identificar el modelo comercial.

# Cómo se encuentran: WPAxFuzz

[`efchatz/WPAxFuzz`](https://github.com/efchatz/WPAxFuzz) es la herramienta que produjo buena parte de esa lista, y es la única pública mantenida que fuzzea el intercambio SAE. Último *push* el **14 de diciembre de 2026**, 215 estrellas.

```shell-session
$ sudo python3 fuzz.py
    1) Fuzz Management Frames
    2) Fuzz SAE exchange
    3) Fuzz Control Frames
    4) Fuzz Data Frames (BETA)
    5) DoS attack module
```

El módulo de SAE recorre **siete variantes** construidas sobre el carácter sin estado del intercambio, y la documentación del proyecto las enumera:

| # | Variante |
| - | -------- |
| 1 | Trama `Authentication` SAE vacía |
| 2 | `Commit` válido seguido de la trama vacía |
| 3 | `Commit` válido + `Confirm` con `send-confirm = 0` |
| 4 | Igual, con `send-confirm = 2` |
| 5 | Sólo un `Commit` válido |
| 6 | Sólo un `Confirm` con `send-confirm = 0` |
| 7 | Igual, con `send-confirm = 2` |

La cuarta es la que más rinde, y el proyecto da el dato medido: con `send-confirm` puesto a 2, *"the AP disconnected the target STA after 20 sec on average"*. <mark style="background: #FF5582A6;">Veinte segundos de desconexión de un cliente concreto a partir de dos tramas forjadas</mark>, sin conocer la contraseña.

Cada ciclo se ejecuta en cuatro combinaciones —canal del objetivo o distinto, con y sin modo ráfaga de 128 tramas— y en dos modos: *Standard*, que prueba valores escogidos para `auth.alg` (0, 1, 2 y 200), y *Extensive*, que recorre los 65 536 valores posibles de cada campo.

El **módulo 5** cierra el bucle: reproduce las tramas que el fuzzer anotó como causantes de una interrupción, una por una, para separar los falsos positivos y generar un exploit reproducible. Esa separación es la diferencia entre un informe con un PoC y un informe con una anécdota.

# Por qué casi nunca se lanza

> [!danger]+ El DoS está fuera de alcance por defecto
> Salvo que el contrato lo autorice **por escrito y con ventana acordada**, un ataque de denegación contra Wi-Fi corporativo no se ejecuta. Las razones no son formales:
> - Afecta a **todos** los clientes del BSSID, no al objetivo.
> - En un hospital, una planta o un almacén automatizado hay dispositivos críticos sobre Wi-Fi.
> - El fuzzing puede dejar el AP en un estado del que sólo se sale reiniciándolo, y eso es un incidente, no un hallazgo.
>
> <mark style="background: #FF5582A6;">La alternativa que sí vale en el informe</mark>: documentar el chipset identificado, el CVE que le aplica, la versión de firmware y la referencia pública. Eso es accionable, verificable y no apaga nada.

Donde sí tiene sentido es en un **laboratorio propio** con el mismo modelo de AP que el cliente, o en una ventana de mantenimiento pactada. Ahí el flujo completo —fuzzear, reproducir con el módulo 5, documentar— produce un entregable de mucho valor y riesgo cero.

> [!info]+ Fuentes de esta nota
> Uso de `dragondrain`, sus opciones, el requisito de `ath_masker` y la observación sobre suplantar pocas MAC, de su [README](https://github.com/vanhoefm/dragondrain-and-time). Los dos *plugins* de DoS de WPA3 de `airgeddon`, de su [página de Features](https://github.com/v1s1t0r1sh3r3/airgeddon/wiki/Features). Las siete variantes de fuzzing de SAE, el modo ráfaga de 128 tramas, los modos *Standard*/*Extensive*, el módulo 5 y la cifra de los 20 segundos, del [README de `efchatz/WPAxFuzz`](https://github.com/efchatz/WPAxFuzz). Las tablas de CVE, de ese mismo README, que las enlaza a MITRE y a los avisos de [MediaTek](https://corp.mediatek.com/product-security-acknowledgements) y Huawei; los CVE de SAE provienen del trabajo *"How is your Wi-Fi connection today? DoS attacks on WPA3-SAE"*. Fecha de último *push* consultada en la API de GitHub el 2026-12-16. Directivas `anti_clogging_threshold` y `sae_sync` citadas de [`hostapd/hostapd.conf`](https://github.com/sensepost/hostapd-mana/blob/2.12/hostapd/hostapd.conf) de hostap 2.12 —donde `sae_anti_clogging_threshold` aparece marcado `(deprecated)` y `sae_sync` por defecto es 3, frente al 5 de la 2.10—. Las dos entradas de corrección citadas, del [`hostapd/ChangeLog`](https://github.com/sensepost/hostapd-mana/blob/2.12/hostapd/ChangeLog) de v2.12. `WLAN_STATUS_ANTI_CLOGGING_TOKEN_REQ = 76`, de `src/common/ieee802_11_defs.h`.
