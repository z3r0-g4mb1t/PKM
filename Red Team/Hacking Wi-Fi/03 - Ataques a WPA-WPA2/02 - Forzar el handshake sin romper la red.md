---
tags:
  - Wi-Fi/WPA
  - Pentesting/Explotacion
Descripción: "Deauth dirigida frente a broadcast, por qué PMF la mata y las cinco vías que quedan para provocar un handshake sin dejar a la oficina sin red"
Fecha de actualización: 2026-12-16
Nota previa: "[[01 - Reconocimiento dirigido de una red WPA2]]"
Nota siguiente: "[[03 - PMKID en 2026 y los APs que siguen respondiendo]]"
Area: "[[WPA2.base|WPA2]]"
---

La deauth es la técnica más enseñada y la peor ejecutada del pentest Wi-Fi. <mark style="background: #ADCCFFA6;">Lo que se busca no es desconectar a nadie: es que un cliente vuelva a asociarse mientras la tarjeta escucha</mark>, para capturar M1 y M2. Todo lo demás —el número de tramas, el destino, el momento— es daño colateral que hay que minimizar, porque un ataque bien hecho es indistinguible de un roaming normal y uno mal hecho es una denegación de servicio que el cliente va a notar y facturar.

# La trama y sus códigos de motivo

Deauth y disassoc son dos tramas de gestión distintas con el mismo efecto práctico y una diferencia de clase: la desautenticación devuelve al cliente al estado 1 (ni autenticado ni asociado) y la desasociación al estado 2 (autenticado, sin asociar). <mark style="background: #FFB8EBA6;">Desde el estado 2 la reconexión es más rápida</mark>, porque se salta la autenticación 802.11 abierta.

Los códigos que importan, verificados contra `include/linux/ieee80211.h`:

| Código | Constante | Por qué se usa |
| ------ | --------- | -------------- |
| `1` | `WLAN_REASON_UNSPECIFIED` | El de `aireplay-ng` por defecto. Genérico, y por eso **el más fácil de firmar** en un WIDS |
| `3` | `WLAN_REASON_DEAUTH_LEAVING` | "La STA se va del ESS". Plausible si se suplanta al cliente |
| `7` | `WLAN_REASON_CLASS3_FRAME_FROM_NONASSOC_STA` | "Me has mandado datos sin estar asociado". Plausible viniendo del AP |
| `8` | `WLAN_REASON_DISASSOC_STA_HAS_LEFT` | El que usa `hcxdumptool`. Se confunde con un cliente que apaga la Wi-Fi |

> [!warning]+ El error de dirección que delata el ataque
> Las tramas de desautenticación y desasociación son **bidireccionales**. El material de HTB (módulo 222) afirma que se envían "del AP al cliente"; su propia captura de ejemplo muestra una en sentido contrario. La consecuencia operativa es que hay dos suplantaciones posibles —hacerse pasar por el AP o por el cliente— y <mark style="background: #FF5582A6;">suplantar al cliente es mucho más silencioso</mark>: una deauth con `addr2 = MAC del cliente` y motivo `3` es exactamente lo que emite un portátil al cerrar la tapa.

# Dirigida, no broadcast

```shell-session
# Mal: broadcast, 10 ráfagas de 64 tramas a toda la celda
$ sudo aireplay-ng -0 10 -a AA:BB:CC:DD:EE:FF wlan0mon

# Bien: 1 ráfaga contra UN cliente, suplantando al AP
$ sudo aireplay-ng -0 1 -a AA:BB:CC:DD:EE:FF -c 11:22:33:44:55:66 wlan0mon
```

Tres razones para no usar nunca el broadcast en un engagement:

1. **Muchos clientes lo ignoran.** Una deauth a `FF:FF:FF:FF:FF:FF` llega sin cifrar y numerosos suplicantes —y todos los que negociaron PMF— la descartan. El ruido es máximo y el rendimiento, bajo.
2. **Tira la celda entera.** Impresoras, lectores de código de barras, teléfonos VoIP y equipamiento médico que no vuelven solos. Un hospital con `StarLight-INT` no es un laboratorio.
3. **Es la firma canónica.** Una ráfaga de deauth a broadcast dispara la alerta de *deauthentication flood* en cualquier WIDS gestionado —Aruba, Mist, Meraki, Kismet— sin excepciones.

Con `-0 1` se envían 64 tramas al cliente y 64 al AP (el comportamiento de `aireplay-ng` con una ráfaga), que ya es más de lo necesario. Para el mínimo absoluto conviene construir la trama a mano:

```python
# scapy: una sola deauth, suplantando al cliente, motivo "me voy"
from scapy.all import RadioTap, Dot11, Dot11Deauth, sendp

bssid  = "aa:bb:cc:dd:ee:ff"
client = "11:22:33:44:55:66"

frame = (RadioTap()
         / Dot11(addr1=bssid, addr2=client, addr3=bssid)
         / Dot11Deauth(reason=3))

sendp(frame, iface="wlan0mon", count=1, verbose=False)
```

Una trama. Si el cliente estaba activo, reasocia en menos de un segundo y el handshake cae.

# PMF: cuándo esto deja de funcionar

Con `MFPR=1` la vía muere limpiamente: el cliente verifica el MIC de la trama de gestión contra el `IGTK` y descarta la forjada. Hay además un segundo mecanismo que conviene conocer porque explica un comportamiento confuso en el campo: la **SA Query**. Cuando un AP con PMF recibe una *association request* sin proteger de una STA que ya tiene asociada, no la procesa: envía una *SA Query Request* al cliente y espera. Si el cliente responde, el AP concluye que la petición era forjada y la ignora.

<mark style="background: #8000E1A6;">Eso convierte el intento de "reasociación forzada" en un no-op con ruido</mark>, y es la razón por la que las herramientas modernas comprueban el bit antes de transmitir.

> [!success]+ `hcxdumptool` es consciente de PMF, y eso se puede verificar
> En `hcxdumptool.c` la transmisión de disassoc está guardada por `(disassociationflag == true) && ((apdata->mfp & MFP_REQUIRED) != MFP_REQUIRED)`: **no envía nada a un AP que exige PMF**. Y el motivo que emite es `WLAN_REASON_DISASSOC_STA_HAS_LEFT` (8), no el `1` genérico.
>
> Para operar en silencio total existe `--disable_disassociation`, que deja la herramienta en modo puramente receptivo + asociación propia. Es la opción que hay que usar en cualquier entorno donde la disponibilidad importe.

# Las cinco vías que quedan con PMF activo

| Vía | Cómo | Coste |
| --- | ---- | ----- |
| **1 · Espera pasiva** | Capturar y esperar a la asociación natural | Horas. Es la única con cero huella |
| **2 · PMKID** | Asociarse y pedir M1 | Minutos, y PMF no lo impide |
| **3 · Ventana de arranque** | Estar escuchando cuando la gente llega | Requiere planificar la hora, no la técnica |
| **4 · AP falso con el mismo SSID** | Provocar roaming por señal superior | Captura M1M2ROGUE, **no** autorizado |
| **5 · Canal adyacente / CSA** | Forzar cambio de canal con beacons | Degradado por *beacon protection* |

La **vía 1** se infravalora. Una celda de oficina produce decenas de asociaciones por hora sin que nadie haga nada: portátiles que salen de suspensión, móviles que vuelven del 5G, renovaciones de DHCP que fuerzan reasociación. Con `--exitoneapol` la herramienta se para sola en cuanto tiene lo que buscaba:

```shell-session
# Escuchar, no transmitir nada, y salir al primer handshake completo
$ sudo hcxdumptool -i wlan0 -c 36b -w captura.pcapng \
    --disable_disassociation --exitoneapol=1 \
    --bpf=solo-este-ap.bpf
```

La **vía 3** es la de mayor rendimiento por hora de presencia, y es puramente operativa: la ventana de 08:00 a 09:30 de un edificio de oficinas entrega más handshakes que un día entero de deauth. Conviene dejarlo escrito en el plan de la prueba, porque obliga a coordinar acceso físico.

La **vía 4** merece el matiz que más informes estropea: un AP falso con el mismo SSID y más potencia hace que el cliente intente asociarse, y se obtiene **M1+M2 contra el AP falso**. Eso es un `M1M2ROGUE` en la terminología de `hcxdumptool`, y `--exitoneapol=8` lo nombra literalmente *"EAPOL M1M2ROGUE (not authorized)"*. <mark style="background: #FFB86CA6;">Prueba lo que el cliente cree, no lo que la red acepta</mark> — el desarrollo está en [[04 - Evil twin y portales hostiles]].

La **vía 5** está en declive. El *Channel Switch Announcement* (elemento 37) viaja en beacons y action frames, y un cliente que lo obedece se va al canal indicado, perdiendo la sesión. Pero **Wi-Fi 7 exige *beacon protection*** (el `BIGTK` firma los beacons), de modo que un beacon forjado con CSA se descarta igual que una deauth. En parques mixtos sigue funcionando contra los APs antiguos; en uno nuevo, no.

> [!danger]+ El jamming no es una alternativa, es un delito
> Interferir deliberadamente el canal (jammer de RF, `mdk4 -a`, desbordamiento de canal) está fuera de toda autorización razonable de pentest y, en la UE, infringe la normativa de uso del espectro con independencia del contrato. No entra en el plan ni "para probar": el informe de un engagement no puede contener una técnica que el cliente no puede autorizar legalmente.

# Fijar el canal antes de transmitir

El fallo más frecuente al provocar un handshake es tener la tarjeta saltando de canal mientras se inyecta. `hcxdumptool` 8.x cambió la sintaxis de canales y **exige la letra de banda**, porque los números se repiten entre bandas:

```shell-session
$ sudo hcxdumptool -i wlan0 -c 36b      # canal 36 de 5 GHz
$ sudo hcxdumptool -i wlan0 -c 6a       # canal 6 de 2,4 GHz
$ sudo hcxdumptool -i wlan0 -c 37c      # canal 37 de 6 GHz
```

Las letras son `a` = 2,4 GHz, `b` = 5 GHz, `c` = 6 GHz, `d` = 60 GHz, `e` = 902 MHz (S1G). Pasar `-c 36` a secas falla al armar la interfaz, y el mensaje de error no dice que falte la banda. Con `aircrack-ng` el equivalente es `airodump-ng -c 36 --band a`, que usa otra convención y es una fuente clásica de confusión al mezclar herramientas.

# Delimitar el alcance con BPF

Las ondas no respetan el perímetro del cliente. El único control real de alcance de `hcxdumptool` es un filtro BPF compilado:

```shell-session
# 1) Compilar: sólo tramas cuyo addr3 (BSSID) sea el objetivo
$ hcxdumptool --bpfc="wlan addr3 aabbccddeeff" > solo-este-ap.bpf

# 2) Operar con él cargado
$ sudo hcxdumptool -i wlan0 -c 36b --bpf=solo-este-ap.bpf -w captura.pcapng
```

`--bpfd=3` imprime el código compilado en estilo `tcpdump` para revisarlo antes de confiar en él. En un engagement con redes de terceros a tiro —un edificio compartido, un centro comercial— ese fichero es la diferencia entre una prueba autorizada y una interceptación ilegal.

> [!info]+ Fuentes de esta nota
> Códigos de motivo: `enum ieee80211_reasoncode` de [`include/linux/ieee80211.h`](https://github.com/torvalds/linux/blob/master/include/linux/ieee80211.h). Comportamiento PMF-aware, `--disable_disassociation`, `--exitoneapol`, sintaxis de banda en `-c` y ejemplo de `--bpfc`: código y ayuda de [hcxdumptool](https://github.com/ZerBea/hcxdumptool) rama `master`, consultados el 2026-12-16. SA Query y *beacon protection*: IEEE 802.11-2020 §12.6.19 y programa Wi-Fi CERTIFIED 7.
