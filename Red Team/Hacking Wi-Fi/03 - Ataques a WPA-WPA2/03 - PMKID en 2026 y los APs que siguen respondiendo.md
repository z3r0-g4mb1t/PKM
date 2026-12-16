---
tags:
  - Wi-Fi/WPA
  - Pentesting/Explotacion
Descripción: "El ataque sin cliente ocho años después: qué hace vulnerable a un AP, por qué 802.11r nunca fue requisito y cómo encaja el PMKID en el formato 22000 actual"
Fecha de actualización: 2026-12-16
Nota previa: "[[02 - Forzar el handshake sin romper la red]]"
Nota siguiente: "[[04 - 802.11r Fast Transition como vector]]"
Area: "[[WPA2.base|WPA2]]"
---

En agosto de 2018, Jens Steube publicó en el foro de hashcat un hallazgo que cambió el procedimiento por defecto: <mark style="background: #ADCCFFA6;">no hace falta capturar un 4-way handshake completo si el AP incluye el **PMKID** en el primer mensaje</mark>. Basta con asociarse. Ocho años después el ataque sigue vivo, pero casi todo lo que se repite sobre él es inexacto: ni requiere 802.11r, ni funciona contra "la mayoría de routers modernos", ni usa el modo de hash que todavía enseñan los tutoriales.

# Qué es exactamente el PMKID

El PMKID identifica una **PMKSA cacheada**: la asociación de seguridad que AP y cliente ya negociaron una vez y que permite saltarse la autenticación completa al volver. Su cálculo, tal y como lo publicó Steube:

```text
PMKID = HMAC-SHA1-128(PMK, "PMK Name" || MAC_AP || MAC_STA)
```

Tres propiedades operativas salen de esa fórmula:

1. **El PMK es el mismo** que el del 4-way handshake, luego el coste de crackeo es idéntico: 4096 iteraciones de PBKDF2 por candidata, sin atajo.
2. **Depende del par de direcciones**, así que un PMKID no es reutilizable entre APs ni entre clientes. Un parque de 40 APs con la misma PSK produce 40 PMKID distintos y cualquiera sirve.
3. **La función hash depende del AKM negociado.** Es SHA-1 en el caso general, pero **SHA-256** con `00-0F-AC:5/6/14/16` y **SHA-384** con `:13/15/17`. <mark style="background: #FF5582A6;">Un ataque que asuma SHA-1 contra una red `PSK-SHA256` falla sin decir por qué</mark>.

> [!warning]+ Los modos 16800 y 16801 están muertos en la práctica
> El post original daba el modo `16800` (y `16801` para PMK precomputadas). Ambos **siguen compilando** en hashcat 8.1.0, pero con `OPTS_TYPE_AUTODETECT_DISABLE`, y ninguna herramienta de la cadena produce ya su formato de entrada: `hcxpcapngtool` sólo escribe líneas `hc22000`, y `hcxhashtool` marca la exportación a `hccapx` como *"deprecated hccapx file"*. <mark style="background: #FFB8EBA6;">El modo correcto desde 2020 es `-m 22000`</mark> (`WPA-PBKDF2-PMKID+EAPOL`), que unifica PMKID y EAPOL en un solo formato. Ver [[02 - El formato 22000 y los message pairs]].

# El mito de 802.11r

La versión que circula —"el PMKID sólo funciona si el AP tiene Fast Transition activado"— viene de la propia frase de Steube: *"we think it will work against all 802.11i/p/q/r networks with roaming functions enabled (most modern routers)"*. Era una hipótesis de 2018, no una conclusión.

Óscar Alfonso Díaz (autor de `airgeddon`) la desmontó en NCC Group en diciembre de 2024 con una prueba de concepto directa: compiló `hostapd` con `CONFIG_IEEE80211R=n` y modificó `src/ap/wpa_auth.c` para que respondiera con PMKID igualmente. El resultado es que <mark style="background: #8000E1A6;">la vulnerabilidad está en cómo el AP gestiona las peticiones de PMKID, no en la presencia de 802.11r</mark>.

> [!important]+ El matiz que sí importa del artículo de NCC
> Sin 802.11r, Díaz observa que *"se requiere tráfico de red para obtener el PMKID"*: en su PoC el PMKID no aparece en una asociación forzada en seco, sino durante intentos de autenticación reales de un móvil. Es decir, **sin FT el PMKID sigue existiendo pero es más difícil de provocar a demanda**; con FT el AP lo expone con más facilidad.
>
> Su conclusión para el campo es prudente y conviene copiarla al informe tal cual: *"todavía es posible encontrar algunos APs vulnerables"*. El artículo **no** aporta cifras, ni modelos probados, ni porcentajes — fue una demostración controlada, no un estudio de campo. Cualquier tabla de "porcentaje de routers vulnerables" que se cite por ahí no viene de esta investigación.

# Provocar y recoger

```shell-session
# Un solo AP, canal fijo con banda, filtro de alcance, salida al primer PMKID
$ hcxdumptool --bpfc="wlan addr3 aabbccddeeff" > objetivo.bpf
$ sudo hcxdumptool -i wlan0 -c 36b -w pmkid.pcapng \
    --bpf=objetivo.bpf --rds=2 --exitoneapol=2
```

`--rds=2` muestra en tiempo real la columna `P` que marca los AP de los que ya se tiene PMKID. `--exitoneapol` acepta un tipo; conviene mirar su ayuda antes de elegirlo, porque la diferencia entre "salir con PMKID" y "salir con handshake completo" cambia por completo el tiempo de permanencia en el sitio.

La conversión y el filtrado:

```shell-session
$ hcxpcapngtool -o objetivo.hc22000 pmkid.pcapng
$ hcxhashtool -i objetivo.hc22000 --type=1 -o solo-pmkid.hc22000
$ hashcat -m 22000 -a 0 solo-pmkid.hc22000 wordlist.txt
```

`--type=1` aísla las líneas `WPA*01`, que son las de PMKID. El resto de tipos y lo que significa cada uno está en la nota del formato 22000.

> [!success]+ Interpretar el resumen de `hcxpcapngtool`
> La salida de conversión trae contadores por categoría. Los que deciden si merece la pena seguir:
>
> - `PMKID(s) written to combi hash file` — material aprovechable.
> - `EAPOL M1 messages` alto pero `PMKID` a cero — el AP responde a la asociación pero **no cachea PMKSA** o no lo publica: no es vulnerable a esta vía, hay que volver al handshake.
> - `PMKID(s) from access point (not zeroed)` — el filtro importante: algunos APs emiten un PMKID de **ceros**, que no sirve para nada y que las versiones antiguas de la cadena llegaban a escribir igualmente.

# El PMKID bajo PMF y bajo FT

Dos escenarios donde el comportamiento sorprende:

| Escenario | Qué ocurre |
| --------- | ---------- |
| **`MFPR=1`** | El PMKID **sigue siendo accesible**: viaja en M1, que es EAPOL sobre datos, no una trama de gestión. Asociarse es legítimo y PMF no lo impide |
| **AKM `FT-PSK`** | El PMKID que viaja ya no es el clásico: es el **`PMK-R1-Name`** de la jerarquía de roaming, y se craquea como tipo `WPA*03`, no `WPA*01` |

El segundo caso es nuevo y es la razón de que `hcxtools` 8.x cambiara la semántica del campo de *message pair* de las líneas `WPA*01`:

```text
0000 = reservado
0001 = PMKID tomado del AP
0010 = PMKID tomado del AP, posible PSK256 o FT-PSK
0100 = PMKID tomado del CLIENTE
1000 = PMKID tomado del CLIENTE, FT-PSK
```

<mark style="background: #FFB86CA6;">El bit `0010` es el aviso de que la derivación puede no ser SHA-1</mark>: si el crackeo de un PMKID marcado así falla con una contraseña que se sabe correcta, el problema es el AKM, no el diccionario. El desarrollo del caso FT está en [[04 - 802.11r Fast Transition como vector]].

# PMKID tomado del cliente

Un detalle poco explotado: un **cliente** también puede emitir un PMKID, en el M2 de una reasociación con PMKSA cacheada. `hcxpcapngtool` lo marca con el bit `0100`, y las versiones 8.x fusionaron la antigua opción separada de "PMKID de cliente" en la salida normal de PMKID. Operativamente significa que un AP falso bien construido puede cosechar PMKID de los clientes que intenten reasociarse contra él —material del mismo valor que un M1M2— sin tocar el AP legítimo.

# Qué se reporta

El hallazgo no es "la red es vulnerable a PMKID". Es, en este orden:

1. **El AP publica el PMKID en M1 sin autenticación previa**, lo que permite obtener material crackeable sin ningún cliente conectado y sin generar interrupciones detectables.
2. **La passphrase resistió o no resistió** el presupuesto de cómputo pactado — con el keyspace y el tiempo escritos, no "no se pudo crackear".
3. **La remediación concreta**: la configuración del AP rara vez expone un interruptor de "PMKID"; en la práctica se mitiga desactivando el cacheo de PMKSA donde el firmware lo permita, y de forma definitiva **migrando a WPA3-SAE**, que elimina el oráculo offline por diseño.

> [!info]+ Fuentes de esta nota
> Fórmula, requisitos originales y modos `16800`/`16801`: [hilo 7717 del foro de hashcat](https://hashcat.net/forum/thread-7717.html), post de `atom` del 2018-08-04. Desmontaje del requisito de 802.11r, PoC con `CONFIG_IEEE80211R=n` y la cita sobre tráfico de red: Óscar Alfonso Díaz, [*PMKID attacks: debunking the 802.11r myth*](https://www.nccgroup.com/research/pmkid-attacks-debunking-the-80211r-myth/), NCC Group, 2024-12-12. Semántica del bitmask de PMKID y deprecación de `hccapx`: [changelog de hcxtools](https://github.com/ZerBea/hcxtools/blob/master/changelog), entradas del 2026-10-03 y 2026-11-18. Estado de los módulos `16800`/`22000` verificado en `src/modules/` de hashcat, rama `master`, 2026-12-16.
