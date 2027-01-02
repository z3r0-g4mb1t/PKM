---
tags:
  - Wi-Fi/Trama
  - Pentesting/Explotacion
Descripción: "Reinstalar una clave ya usada para resetear el nonce y el contador de repetición, por qué el caso de Android 6 permitía descifrar todo, y qué queda en 2026"
Fecha de actualización: 2026-12-16
Nota previa: "[[00 - Por qué WPA3 no arregla la capa de trama]]"
Nota siguiente: "[[02 - Kr00k y la clave de ceros]]"
Area: "[[Trama.base|Trama]]"
---

<mark style="background: #ADCCFFA6;">KRACK no rompe la criptografía: hace que el cliente **vuelva a instalar una clave que ya tenía**, lo que reinicia el contador de nonce y el de repetición</mark>. Y CCMP, como cualquier cifrado de flujo con contador, se rompe cuando se reutiliza un nonce con la misma clave.

Es el ataque que inauguró la categoría de "atacar el estado, no el secreto", y entenderlo bien explica por qué FragAttacks y Kr00k son de la misma familia.

# El mecanismo

El 4-way handshake instala la PTK al recibir M3. El estándar permite retransmitir M3 si no llega M4, y ahí está el fallo: **el cliente reinstala la PTK cada vez que recibe un M3**.

```mermaid
sequenceDiagram
    participant C as Cliente
    participant A as Atacante (MITM de canal)
    participant P as AP real
    P->>A: M3
    A->>C: M3
    C->>A: M4 (retenido por el atacante)
    Note over C: Instala PTK, nonce = 0
    C->>A: Tráfico cifrado (nonce 1, 2, 3…)
    A->>C: M3 retransmitido
    Note over C: REINSTALA la misma PTK<br/>nonce vuelve a 0
    C->>A: Tráfico cifrado (nonce 1, 2, 3… OTRA VEZ)
    Note over A: Dos textos cifrados<br/>con el mismo nonce
```

<mark style="background: #FFB86CA6;">Con dos cifrados bajo el mismo par (clave, nonce), el XOR de ambos elimina el keystream y deja el XOR de los dos textos en claro</mark>, que es analizable. Y en CCMP también permite **falsificar y reproducir** tramas, porque el contador de repetición volvió atrás.

# Las cuatro variantes

| Handshake atacado | Clave | ¿Fallo de diseño o de implementación? | Efecto |
| ----------------- | ----- | ------------------------------------- | ------ |
| **4-way** | PTK | **Diseño** (la retransmisión de M3 está permitida) | Descifrado, reproducción y, según el cifrado, falsificación |
| **Group key** | GTK | **Diseño** | Reproducción de tráfico de difusión |
| **Fast BSS Transition** (802.11r) | PTK | <mark style="background: #FFB8EBA6;">**Implementación**</mark> · `CVE-2017-13082` | Reutilización de PN en el **AP** |
| PeerKey / TDLS | TPK | Implementación | Entre clientes |

## La variante de 802.11r, en detalle

Es la más interesante operativamente y la que peor se suele explicar. Tres precisiones del propio material de los autores:

**No es un fallo del estándar.** *"In contrast to the 4-way handshake and group key handshake, this is not an attack against the specification"*: si un AP implementa fielmente la máquina de estados de la figura 13-15 de 802.11-2016, **no** reinstala la clave al recibir una FT Reassociation Request retransmitida. <mark style="background: #FFB86CA6;">Pero los autores encontraron que muchos AP sí la procesan y sí reinstalan</mark>.

**No hace falta MITM, y el motivo es concreto.** *"Exploiting this vulnerability does not require a man-in-the-middle position!"* La razón es que <mark style="background: #FF5582A6;">la FT Reassociation Request **no lleva contador de repetición**</mark>, así que se captura una vez y se reproduce cuando se quiera, tantas veces como se quiera. Cada reproducción hace que el AP vulnerable reinstale la PTK.

**El atacante puede provocar el handshake a voluntad.** Si no hay otro AP de la red al alcance del cliente, se clona uno real mediante un *wormhole attack* —reenviando todas las tramas por Internet— y después se envía al cliente una **BSS Transition Management Request** (802.11v) para ordenarle que haga *roaming*. El cliente ejecuta entonces un handshake FT.

| Paso | Qué hace |
| ---- | -------- |
| 1 | Clonar un AP de la red junto al cliente (*wormhole*) |
| 2 | Enviar una **BSS Transition Management Request** al cliente → [[04 - Los límites reales de PMF]] |
| 3 | El cliente hace *roaming* y ejecuta el handshake FT |
| 4 | Capturar y **guardar** la FT Reassociation Request |
| 5 | Reproducirla cuantas veces se quiera contra el AP |

> [!success]+ La firma en la captura es inequívoca
> En la traza de ejemplo del proyecto, ejecutada contra el `hostapd` de Linux, al filtrar por `wlan.sa == 7e:62:5c:7a:cd:47` <mark style="background: #8000E1A6;">los paquetes 779 a 1127 usan **todos el IV de CCMP con valor 1**</mark>. Ése es el efecto visible de la reinstalación: el contador vuelve a empezar una y otra vez.
>
> Para un defensor es una regla de detección directa: **muchas tramas del mismo emisor con el mismo PN de CCMP**. Para un auditor, la prueba que va al informe.

El contexto de FT como superficie —PMK-R0, PMKR0Name, MDID— está en [[04 - 802.11r Fast Transition como vector]].

# Por qué Android 6 fue el caso catastrófico

En `wpa_supplicant` 2.4 y 2.5 —la base de Android 6.0— la reinstalación no reponía la clave original: <mark style="background: #8000E1A6;">instalaba una clave de **todo ceros**</mark>. La razón es que el estándar sugiere borrar la clave de memoria tras instalarla, y esa implementación la borraba y luego la "reinstalaba" leyendo el búfer ya vaciado.

| Implementación | Resultado de la reinstalación |
| -------------- | ----------------------------- |
| La mayoría | La misma PTK, con nonce reiniciado → análisis estadístico |
| **`wpa_supplicant` 2.4/2.5** | **Clave de ceros** → descifrado trivial de todo |

Eso convirtió a Android 6 y a Linux con esa versión en el objetivo donde KRACK no era una debilidad criptográfica sino una ausencia total de cifrado. Es el mismo patrón conceptual que Kr00k → [[02 - Kr00k y la clave de ceros]].

# Probarlo

Hay **dos** scripts, y cada uno audita un extremo distinto:

```shell-session
$ git clone https://github.com/vanhoefm/krackattacks-scripts
$ cd krackattacks-scripts/krackattack
$ sudo ./disable-hwcrypto.sh

# Auditar CLIENTES
$ sudo ./krack-test-client.py
$ sudo ./krack-test-client.py --group
$ sudo ./krack-test-client.py --tptk

# Auditar el handshake FT de un AP
$ sudo ./krack-ft-test.py wpa_supplicant -D nl80211 -i wlan0 -c client.conf
```

Los parámetros que el propio script lista con `--help`:

| Parámetro | Qué prueba |
| --------- | ---------- |
| *(sin flags)* | Reinstalación de la **PTK** en el 4-way |
| `--group` | Reinstalación de la **GTK** |
| `--replay-broadcast` | Si acepta la reproducción de tráfico de difusión |
| `--tptk` | Variante que **reproduce** la PTK temporal |
| `--tptk-rand` | Variante que usa una PTK temporal **aleatoria** |
| `--gtkinit` | Instalación de la GTK con RSC alto |
| `--debug` | Trazas (acumulable) |

> [!warning]+ Dos reglas de exclusión mutua que el script impone
> Sólo se puede elegir **uno** de `--replay-broadcast`, `--replay-unicast`, `--fourway` y `--group`; y sólo **uno** de `--tptk` y `--tptk-rand`. Si se combinan, el script aborta con *"You can only select one argument…"*.
>
> Los autores además advierten en los comentarios del código de que <mark style="background: #FFB8EBA6;">`--group --gtkinit` es poco fiable</mark>, posiblemente por una condición de carrera entre instalar la clave de grupo y enviar la petición ARP de difusión.

El repositorio tiene su último *push* en **2024-12-25** y 3 545 estrellas. <mark style="background: #FFB8EBA6;">No está muerto, pero tampoco está vivo</mark>: es una PoC histórica que sigue sirviendo para auditar dispositivos antiguos.

> [!warning]+ Requiere drivers parcheados y cifrado por software
> Los scripts necesitan una tarjeta y un driver que no reescriban los números de secuencia de las tramas inyectadas — el mismo requisito que impone FragAttacks y por las mismas razones → [[03 - FragAttacks - fragmentación y agregación]]. Además hay que **desactivar el cifrado por hardware** con `disable-hwcrypto.sh`, porque si lo hace la tarjeta el script no puede controlar los nonces; `reenable-hwcrypto.sh` lo revierte.

> [!danger]+ Un resultado negativo no siempre significa "no vulnerable"
> El propio código anota que <mark style="background: #FF5582A6;">si el cliente instala una clave de todo ceros, la prueba del *group key handshake* no es fiable</mark>. Es decir: en el peor caso —el de Android 6— una de las pruebas puede fallar precisamente **porque** el dispositivo es catastróficamente vulnerable. Conviene correr primero la prueba del 4-way y leer su veredicto antes de interpretar las demás.
# Qué queda en 2026

Cuándo merece la pena correr estas pruebas, y cómo leer un negativo, lo decide [[07 - Playbook de los ataques a nivel de trama]].

| Escenario | Estado |
| --------- | ------ |
| Clientes Windows, iOS, Android ≥ 7 actualizados | **Parcheado** |
| `wpa_supplicant` ≥ 2.6 | Parcheado |
| **Dispositivos IoT de 2016-2018 sin actualizar** | <mark style="background: #FF5582A6;">Vulnerables, y sin ruta de parche</mark> |
| Equipamiento industrial y médico | Frecuentemente vulnerables |
| APs que no implementan el parche de FT | Vulnerables al vector de 802.11r |

<mark style="background: #8000E1A6;">El valor de KRACK en un engagement de 2026 es como **prueba de inventario**</mark>: identificar qué dispositivos del parque siguen aceptando una reinstalación de clave es identificar qué dispositivos no reciben actualizaciones de seguridad desde 2017. Esa conclusión vale más que el ataque en sí, porque implica que son vulnerables a todo lo descubierto desde entonces.

# La contramedida y su matiz

El parche no está en la red: está en el **cliente**, y consiste en que el suplicante rechace reinstalar una clave ya instalada.

| Medida | Eficacia |
| ------ | -------- |
| Actualizar el suplicante del cliente | **La única real** |
| Actualizar el AP | Sólo cierra el vector de 802.11r |
| PMF | **No ayuda**: las tramas del 4-way no son de gestión |
| WPA3 | **No ayuda**: SAE sustituye al handshake de autenticación, pero el 4-way sigue |

> [!important]+ WPA3 no elimina el 4-way handshake
> Es el malentendido más común. SAE sustituye la autenticación, pero tras SAE **se ejecuta el mismo 4-way handshake** para derivar la PTK → [[00 - Superficie de ataque de WPA3]]. Un cliente WPA3 con un suplicante sin parchear es vulnerable a KRACK igual que uno WPA2.

> [!info]+ Fuentes de esta nota
> Mecánica del ataque, las cuatro variantes y el caso de la clave de ceros en `wpa_supplicant` 2.4/2.5, de *"Key Reinstallation Attacks: Forcing Nonce Reuse in WPA2"* (Mathy Vanhoef y Frank Piessens, ACM CCS 2017) y de [krackattacks.com](https://www.krackattacks.com/).
>
> Todo lo de la variante de 802.11r —`CVE-2017-13082`, que **no** es un fallo de la especificación sino de implementación frente a la figura 13-15 de 802.11-2016, que *"does not require a man-in-the-middle position"*, que la FT Reassociation Request **no lleva contador de repetición** y se puede reproducir arbitrariamente, el procedimiento de *wormhole* más BSS Transition Management Request para provocar el handshake, y la firma de los paquetes 779-1127 con IV de CCMP igual a 1 en `example-ft.pcapng`— está citado de [`README-ap.md`](https://github.com/vanhoefm/krackattacks-scripts/blob/master/README-ap.md) del repositorio, consultado el 2026-12-16.
>
> Los parámetros de `krack-test-client.py`, sus dos reglas de exclusión mutua y los avisos sobre `--group --gtkinit` y sobre la clave de todo ceros se verificaron en el propio `krackattack/krack-test-client.py` (la lista que imprime `--help`: `--replay-broadcast`, `--group`, `--tptk`, `--tptk-rand`, `--gtkinit`, `--debug`). La existencia de `krack-ft-test.py`, `disable-hwcrypto.sh` y `reenable-hwcrypto.sh` se comprobó en el listado de `krackattack/` por la API de GitHub. Último *push* (2024-12-25) y estrellas, de esa misma API.
>
> Que el 4-way handshake se ejecuta también tras SAE se verificó en `src/common/wpa_common.c` de hostap 2.12.
