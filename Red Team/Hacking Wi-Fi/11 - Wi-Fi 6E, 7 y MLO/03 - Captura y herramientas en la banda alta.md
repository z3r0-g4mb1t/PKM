---
tags:
  - Wi-Fi/Moderno
  - Tipo/Arsenal
Descripción: "Qué hardware ve 6 GHz en modo monitor, por qué los chipsets que lo ven son los que peor inyectan, y los huecos reales del arsenal en 2026"
Fecha de actualización: 2026-12-16
Nota previa: "[[02 - MLO y la superficie de Wi-Fi 7]]"
Nota siguiente: 
Area: "[[Wi-Fi moderno.base|Wi-Fi moderno]]"
---

<mark style="background: #ADCCFFA6;">El arsenal de Wi-Fi para auditoría está construido sobre chipsets de 2010</mark>: `ath9k_htc` y `rt2800usb` funcionan porque sus drivers llevan quince años en el kernel y soportan monitor e inyección nativos. Ninguno ve 6 GHz. Los que la ven son los que peor se comportan.

Ésta es la limitación operativa real de todo este sub-tema, y conviene declararla antes de prometer nada en un informe.

# La tabla de la verdad

| Chipset | 6 GHz | Monitor + inyección | Veredicto de `hcxdumptool` |
| ------- | ----- | ------------------- | -------------------------- |
| Atheros `ath9k_htc` | **No** | **Sí, nativo** | Conocido como funcional, *"old chipset"* |
| Ralink `rt2800usb` | **No** | **Sí, nativo** | Funcional, *"old chipset"* |
| Realtek `rtl8xxxu` / `rtw88` | Parcial | Sí | **Conocido como funcional** |
| **MediaTek `mt76`** | **Sí** | Problemático | <mark style="background: #FF5582A6;">*"expect massive driver issues - active monitor mode is broken"*</mark> |
| **Intel** | **Sí** | Problemático | *"Monitor mode and frame injection problems"* |
| **Broadcom** | **Sí** | **No** | *"Neither monitor mode nor frame injection by official Linux kernel"* |
| **Qualcomm** | **Sí** | Parcial | *"No frame injection by official Linux kernel"* |
| Cualquier PCIe | — | — | *"Absolutely not recommended"*, por interferencia |

<mark style="background: #FFB86CA6;">Las cuatro filas con "Sí" en 6 GHz son las cuatro con problemas</mark>. No es coincidencia: los chipsets modernos son de fabricantes que no publican drivers con monitor e inyección completos, y el proyecto `hcxdumptool` es explícito en que no da soporte a drivers de terceros fuera del kernel oficial.

> [!danger]+ `mt76` es la trampa más común
> Es el chipset que más se recomienda en foros para 6 GHz, y el README dice literalmente que el **monitor mode activo está roto** según el chipset y la versión del kernel. Una tarjeta MediaTek puede entrar en modo monitor, capturar, y **no inyectar**, o peor, inyectar de forma incompleta.
>
> Eso reproduce el problema de los falsos negativos de FragAttacks desde otro ángulo → [[06 - Detección y arsenal de la capa de trama]].

# Comprobar qué hace realmente la tarjeta

No basta con leer la ficha del producto. Hay que preguntárselo al driver:

```shell-session
$ iw list | grep -A 3 "Band 4"
$ iw list | grep -A 8 "Supported interface modes"
$ iw list | grep -A 8 "valid interface combinations"
```

| Qué buscar | Qué significa |
| ---------- | ------------- |
| `Band 4:` con frecuencias ≥ 5955 MHz | La radio ve 6 GHz |
| `* monitor` en los modos soportados | Puede entrar en monitor |
| `#{ managed } <= 1, #{ AP } <= 1` en combinaciones | Cuántas interfaces simultáneas |

<mark style="background: #8000E1A6;">La tercera es la que decide si se puede montar un AP hostil y capturar a la vez</mark>, y es la misma comprobación que condiciona el trípode de BSS de un evil twin → [[07 - Portales hostiles y entrega de carga]].

```shell-session
$ iw phy phy0 info | grep -E "^\s+\* [0-9]{4} MHz" | grep -c "59[5-9][0-9]\|6[0-9]{3}"
```

Y la prueba definitiva, que es empírica:

```shell-session
$ sudo iw dev wlan0 set monitor control
$ sudo iw dev wlan0 set freq 5975 80 5985
$ sudo tcpdump -i wlan0 -c 20 -e
```

> [!important]+ El tercer argumento es el **centro** del canal, no su borde
> La sintaxis es `set freq <control freq> [20|40|80|160|320] [<center1_freq>]`. Un bloque de 80 MHz con el primario en el PSC 5975 abarca los canales 1, 5, 9 y 13 —5955, 5975, 5995 y 6015 MHz—, es decir de 5945 a 6025 MHz, así que <mark style="background: #FFB8EBA6;">su frecuencia central es **5985**</mark>. Poner 6025 ahí (el borde superior) hace que el kernel rechace el canal.
>
> Los flags válidos de `set monitor` son `none`, `fcsfail`, `plcpfail`, `control`, `otherbss`, `cook`, `active` y `skiptx`. El que de verdad importa para auditar es **`active`**: pone la tarjeta en *active monitor*, donde confirma las tramas dirigidas a su MAC. Sin él, muchos ataques que requieren respuesta no funcionan aunque la captura sí se vea.

Si no salen tramas en veinte segundos en un entorno con APs de 6 GHz cerca, el driver no está capturando aunque haya aceptado los comandos sin error.

# Lo que sí funciona hoy

| Tarea | Cómo |
| ----- | ---- |
| **Enumerar 6 GHz** | RNR desde 2,4 GHz, pasivo → [[01 - Descubrimiento de APs en 6 GHz]] |
| **Capturar M2 de clientes de 6 GHz** | `hcxdumptool` con AP señuelo **en 2,4 GHz** |
| Escaneo de 6 GHz (no monitor) | `iw dev wlan0 scan freq …` con cualquier tarjeta moderna |
| Inventario del parque | `wifi_db` sobre capturas de 2,4/5 GHz → [[00 - wifi_db]] |
| Análisis de espectro | HackRF / Ubertooth vía `sparrow-wifi` → [[00 - sparrow-wifi]] |

```shell-session
# Paso 1: reconocer el terreno. -F recorre todas las frecuencias de la interfaz
$ sudo hcxdumptool -i wlan0 --rcascan=active -F

# Paso 2: ya con objetivo, capturar (sin --rcascan)
$ sudo hcxdumptool -i wlan0 -w captura.pcapng -c 6a
```

> [!warning]+ `--rcascan` y `-w` son incompatibles
> El propio binario aborta con *"combination of --rcascan and -w is not allowed"*: el modo de reconocimiento **no escribe captura**. Son dos pasos, no uno.
>
> El flujo que recomienda el autor empieza así: *"always get general information about the target (ESSID, CHANNEL, MAC_AP. IN/OFF RANGE)"* con `--rcascan=active -F`, y sólo después se diseña el filtro BPF (`--bpfc`) y se captura.

| Modo de `--rcascan` | Qué hace |
| ------------------- | -------- |
| `=active` o `=a` | Escaneo activo: **emite Probe Requests** no dirigidos |
| `=passive` o `=p` | *"listen only"*: no emite nada |

<mark style="background: #FFB8EBA6;">La ayuda incluye un diagnóstico útil</mark>: si con `--rcascan=active` no llega ninguna PROBERESPONSE, la causa es que *"AP is out of RANGE, packet injection is broken"* — es decir, sirve para distinguir un problema de alcance de uno de driver, que es justo la duda que deja una tarjeta MediaTek.

## La letra de banda, que es lo que importa en 6 GHz

`hcxdumptool` no identifica un canal por su número, porque *"channel numbers are not unique"*: el canal 6 existe en 2,4 GHz y también en 6 GHz. Por eso **exige una letra de banda**, y *"it is mandatory to add band information to the channel number (e.g. 12a)"*.

| Letra | Banda | Constante del kernel |
| ----- | ----- | -------------------- |
| `a` | 2,4 GHz | `NL80211_BAND_2GHZ` |
| `b` | 5 GHz | `NL80211_BAND_5GHZ` |
| **`c`** | **6 GHz** | `NL80211_BAND_6GHZ` |
| `d` | 60 GHz | `NL80211_BAND_60GHZ` |
| `e` | 902 MHz | `NL80211_BAND_S1GHZ` |

```shell-session
# Los seis PSC europeos en 6 GHz, por número de canal y letra de banda
$ sudo hcxdumptool -i wlan0 -w captura.pcapng -c 5c,21c,37c,53c,69c,85c

# O directamente por frecuencia, que evita la ambigüedad
$ sudo hcxdumptool -i wlan0 -w captura.pcapng -f 5975,6055,6135,6215,6295,6375
```

> [!important]+ La banda `c` exige kernel ≥ 5.10
> En el código fuente las letras `c`, `d` y `e` están dentro de un `#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 10, 0)`. <mark style="background: #FFB86CA6;">En un kernel anterior la opción de 6 GHz **ni siquiera se compila**</mark>, así que el binario rechaza `5c` sin explicar por qué.
>
> Y aunque compile, sigue en pie el problema de fondo: que la herramienta acepte la banda no significa que el **driver** sepa capturar en ella → la tabla de chipsets de arriba.

<mark style="background: #ADCCFFA6;">El valor por defecto de `-c` es `1a,6a,11a`</mark>: los tres canales no solapados de 2,4 GHz. <mark style="background: #8000E1A6;">Quien no cambie esa opción nunca toca 5 ni 6 GHz</mark>, lo que explica muchas capturas "vacías" contra despliegues modernos. `-F` recorre todas las frecuencias que la interfaz declare, y es la opción sensata para un reconocimiento inicial.

<mark style="background: #FFB8EBA6;">Nótese que ninguna de las cinco filas exige monitor mode en 6 GHz</mark>. El trabajo útil contra un despliegue de banda alta se hace desde la banda baja y desde el cliente, no en la banda alta.

# Los huecos del arsenal

1. **No hay captura fiable en monitor en 6 GHz.** Es el hueco raíz, y es de **drivers**, no de herramientas: `hcxdumptool` ya tiene la banda `c` y `iw` acepta las frecuencias, pero el driver no entrega las tramas. Hasta que MediaTek o Intel tengan monitor activo estable en el kernel, todo lo demás es teórico.
2. **Ninguna herramienta maneja MLO correctamente.** La cadena `hcxpcapngtool` → `hashcat -m 22000` toma las MAC de la cabecera; con MLO hay que tomarlas del cuerpo de la (Re)Association → [[02 - MLO y la superficie de Wi-Fi 7]]. <mark style="background: #FF5582A6;">El resultado es un hash que nunca casa, sin aviso</mark>.
3. **No hay decodificación cómoda de RNR.** `tshark` lo decodifica, pero extraer los BSSID anunciados a una tabla exige procesar la salida `-V` a mano. `wifi_db` no tiene columna para ello.
4. **No hay herramienta de prueba de capa de trama en 6 GHz.** Las tarjetas soportadas por FragAttacks son de 2020 y ninguna llega a la banda.
5. **No hay nada que pruebe la protección de beacons.** Wi-Fi 7 la exige, y comprobar que un AP la implementa de verdad requiere leer la captura a mano → [[04 - Los límites reales de PMF]].

<mark style="background: #FFB86CA6;">El hueco 2 es el que más va a costar a quien no lo sepa</mark>: es un fallo silencioso en la cadena de herramientas más usada del área, y se manifiesta como "la contraseña no estaba en el diccionario".

# Qué declarar en el informe

| Afirmación | Cómo redactarla |
| ---------- | --------------- |
| No se probó 6 GHz en monitor | <mark style="background: #8000E1A6;">Limitación técnica declarada</mark>, no omisión |
| Se enumeró 6 GHz vía RNR | Metodología válida, resultados fiables |
| Los clientes de 6 GHz se atacaron desde 2,4 GHz | Vector real, resultado real |
| No se probaron KRACK/FragAttacks en 6 GHz | Sin hardware soportado en el mercado |

Declarar la limitación es lo correcto y además es lo defendible: <mark style="background: #FFB8EBA6;">un informe que afirme haber auditado la capa de trama de un despliegue Wi-Fi 6E está afirmando algo que ningún hardware disponible permite hacer</mark>. El marco de entregables está en [[06 - Checklist y entregables del informe]].

> [!info]+ Fuentes de esta nota
> Toda la tabla de chipsets —los conocidos como funcionales, los no recomendados, las frases sobre `mt76`, Intel, Broadcom, Qualcomm y las tarjetas PCIe—, la política de no dar soporte a drivers fuera del kernel oficial, y la capacidad de capturar handshakes de clientes de 5/6 GHz desde 2,4 GHz con *"only one single M2"*, del [README de `ZerBea/hcxdumptool`](https://github.com/ZerBea/hcxdumptool) (último *push* 2026-12-01; `hcxtools`, 2026-12-06; API de GitHub el 2026-12-16).
>
> Las opciones de `hcxdumptool` se verificaron en `hcxdumptool.c` del mismo repositorio el 2026-12-16: la cadena de ayuda `-c <digit> : set channel (1a,2a,36b,...)` con su `default: 1a,6a,11a`, los avisos *"channel numbers are not unique"* e *"it is mandatory to add band information to the channel number (e.g. 12a)"*, la tabla de letras de banda (`a`=`NL80211_BAND_2GHZ`, `b`=5 GHz, `c`=6 GHz, `d`=60 GHz, `e`=S1GHZ) con `c`, `d` y `e` dentro de un `#if LINUX_VERSION_CODE >= KERNEL_VERSION(5, 10, 0)`, `-f <digit>`, `-F`, `--rcascan=<mode>` con sus modos `(a)ctive` y `(p)assive`, el diagnóstico *"no PROBERESPONSE, AP is out of RANGE, packet injection is broken"*, el error *"combination of --rcascan and -w is not allowed"* y el flujo recomendado que empieza por `--rcascan=active -F`.
>
> Las opciones de `iw` se verificaron el 2026-12-16 contra el código de [`iw`](https://git.kernel.org/pub/scm/linux/kernel/git/jberg/iw.git): la lista `mntr_flags` de `interface.c` (`none`, `fcsfail`, `plcpfail`, `control`, `otherbss`, `cook`, `active`, `skiptx`) y la sintaxis de `set freq` de `iw.h` (`<control freq> [5|10|20|40|80|80+80|160|320] [<center1_freq> [<center2_freq>]] [punct <bitmap>]`). El centro de 5985 MHz para un bloque de 80 MHz con primario en 5975 se calculó a partir de los cuatro canales que lo componen (5955-6015, bordes 5945 y 6025). La designación `Band 4` para 6 GHz en la salida de `iw list` es la que usa `nl80211` en el kernel de Linux.
