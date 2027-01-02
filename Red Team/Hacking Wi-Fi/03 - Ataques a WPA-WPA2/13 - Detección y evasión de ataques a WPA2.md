---
tags:
  - Wi-Fi/WPA
  - Wi-Fi/Enterprise
  - Tipo/Deteccion
Descripción: "Los tres planos de telemetría que ve un ataque a WPA2, qué firma deja cada herramienta y qué queda de la evasión cuando el WIDS está bien configurado"
Fecha de actualización: 2026-12-16
Nota previa: "[[12 - EAP-MD5 y los métodos heredados]]"
Nota siguiente: "[[14 - Arsenal de ataque a WPA y WPA2]]"
Area: "[[WPA2.base|WPA2]]"
---

Un ataque a WPA2 deja rastro en tres sitios que casi nunca se correlacionan entre sí, y esa falta de correlación es la mayor baza del atacante. <mark style="background: #ADCCFFA6;">El WIDS ve radio, el controlador ve asociaciones y el RADIUS ve autenticaciones; ninguno de los tres ve el ataque completo</mark>.

# Los tres planos

| Plano | Qué registra | Punto ciego |
| ----- | ------------ | ----------- |
| **RF / WIDS** | Tramas de gestión anómalas, BSSID no autorizados, potencias imposibles | Sólo lo que sus sensores oyen, en los canales que estén muestreando en ese instante |
| **Controlador / AP** | Asociaciones, desasociaciones, roaming, MAC de cliente | No ve nada que ocurra contra un AP que no es suyo |
| **RADIUS / IdP** | `Access-Request`, `Access-Reject`, identidad, política aplicada | <mark style="background: #FF5582A6;">Durante un evil twin **no ve absolutamente nada**</mark> |

La tercera fila es la clave estratégica de todo el sub-tema. Un robo de credenciales por AP falso no genera un solo registro en el servidor de autenticación: el usuario se autenticó contra el atacante. Si la detección de la organización se apoya en los logs del RADIUS —que es lo habitual—, el ataque es invisible.

# Qué dispara cada ataque

| Ataque | Firma principal | Dónde aparece |
| ------ | --------------- | ------------- |
| Deauth dirigida | `DEAUTHFLOOD` (umbral 5/min, 2/s en Kismet) | WIDS |
| Deauth de difusión | `BCASTDISCON` + `DEAUTHFLOOD` | WIDS, y el controlador ve la desconexión masiva |
| Evil twin | `APSPOOF` (SSID con BSSID no autorizado) | WIDS |
| Evil twin más cerca que el real | `OVERPOWERED` | WIDS, **si la alerta está habilitada** |
| Karma / MANA *loud* | `KARMAOUI` | WIDS |
| Downgrade de cifrado | `CRYPTODROP`, `ADVCRYPTCHANGE` | WIDS |
| Spraying 802.1X | Decenas de `Access-Reject` desde **una misma MAC** | RADIUS + controlador |
| PMKID | **Una asociación que no completa el 4-way handshake** | Controlador, si alguien mira |
| Captura pasiva | Nada | Ninguno |

> [!important]+ La firma del PMKID es la más fácil de detectar y la que nadie busca
> `hcxdumptool` se asocia, pide M1, recoge el PMKID y abandona. Desde el controlador eso es una **asociación incompleta**: autenticación 802.11 correcta, petición de asociación correcta, y después silencio — nunca llega el M2.
>
> Un cliente real que falla la contraseña produce M1, M2 y un rechazo. Un atacante de PMKID produce M1 y nada más. <mark style="background: #8000E1A6;">La métrica "asociaciones sin M2" es una firma limpia, de bajo falso positivo y que prácticamente ningún despliegue monitoriza</mark>. Es la primera recomendación de detección que debería llevar cualquier informe sobre este vector.

# Huellas de herramienta

Las herramientas se delatan por detalles que no cambian salvo que se toquen a mano:

| Herramienta | Huella concreta |
| ----------- | --------------- |
| `aireplay-ng -0` | Ráfagas de **64 tramas** con código de motivo `1` (`WLAN_REASON_UNSPECIFIED`) |
| `hcxdumptool` | **Desasociación**, no desautenticación, con motivo `8` (`WLAN_REASON_DISASSOC_STA_HAS_LEFT`); y no transmite nada contra APs con `MFPR=1` |
| `mdk4 d` | Deauth **y** disassoc mezcladas, a tasa muy alta |
| `mdk4 m` | Tráfico que provoca fallos de MIC en un AP TKIP → el AP registra el apagado de 60 s |
| `hostapd-mana` | Con `mana_loud=1`, decenas de SSID anunciados desde un BSSID: exactamente `KARMAOUI` |
| `EAPHammer` | AP Enterprise con certificado cuyo `Issuer` no coincide con la CA del dominio |

<mark style="background: #FFB8EBA6;">El código de motivo es la firma más barata de cambiar y la que más análisis desorienta</mark>: una deauth con motivo `3` suplantando al cliente parece un portátil cerrando la tapa, mientras que una con motivo `1` desde el BSSID del AP no se parece a nada que un AP haga por su cuenta.

# Evasión: lo que funciona y lo que es folklore

| Técnica | Eficacia real |
| ------- | ------------- |
| **No transmitir** (`--disable_disassociation`, captura pasiva) | Total. Es la única evasión perfecta |
| **Una sola trama dirigida** en vez de ráfaga | Alta: queda por debajo de los umbrales (5/min, 2/s) de `DEAUTHFLOOD` |
| **Código de motivo plausible** + suplantar al cliente | Alta contra análisis manual, media contra firmas |
| **Rotar MAC entre intentos** (spraying) | Alta contra la correlación "una MAC, muchas identidades"; no oculta el pico de `Access-Reject` |
| **Antena direccional y potencia mínima** | Alta: reduce qué sensores del WIDS oyen el ataque |
| **Elegir canal fuera de la rotación del WIDS** | Media-alta, y muy infravalorada (ver abajo) |
| **Operar en 6 GHz** | Alta hoy, por falta de sensores; se cierra cada año |
| **MAC aleatoria "para no ser identificado"** | **Baja**. Es folklore: la MAC es lo menos identificativo que emite una tarjeta |

> [!warning]+ Por qué randomizar la MAC no oculta al operador
> Una MAC aleatoria cambia un identificador y deja intactos los demás. Un atacante con `macchanger -r` sigue siendo correlacionable por:
>
> - **El OUI que elija**: muchas herramientas generan OUI inválidos o que no corresponden a ningún fabricante de tarjetas Wi-Fi.
> - **Los números de secuencia** de las tramas, que el firmware incrementa de forma continua aunque la MAC cambie.
> - **La huella de capacidades**: el conjunto de tasas soportadas, los elementos HT/VHT/HE anunciados y su orden identifican el chipset y el driver con bastante precisión.
> - **El patrón temporal**: la cadencia de *probe requests* de una herramienta no se parece a la de un sistema operativo.
>
> La MAC aleatoria sirve para **no dejar una MAC concreta en los logs**, que es útil, pero no para pasar desapercibido.

La rotación de canal del WIDS merece desarrollo porque es el punto ciego estructural: un sensor con una sola radio no puede escuchar 2,4 GHz, los 25 canales de 5 GHz y los de 6 GHz a la vez, así que los muestrea en secuencia. <mark style="background: #FFB86CA6;">Un ataque de treinta segundos en un canal que el sensor visita cada dos minutos tiene muchas papeletas de no ser visto</mark>. Los despliegues serios dedican radios completas a monitorización (*dedicated air monitor* en Aruba, *monitor mode AP* en Cisco) precisamente por esto, y es una recomendación concreta y verificable para el informe.

# Lado defensivo: cómo detectarlo de verdad

Lo que hay que configurar, por orden de impacto:

1. **Exigir PMF (`MFPR=1`) en todas las SSID que lo toleren.** No es detección, es prevención, y elimina de golpe toda la familia de deauth. El coste es que los clientes muy antiguos dejan de conectar, y ese inventario de clientes antiguos es por sí mismo un entregable.
2. **Habilitar las alertas que vienen desactivadas.** En Kismet, `OVERPOWERED`, `NONCEREUSE` y `NONCEDEGRADE` están deshabilitadas por defecto. `OVERPOWERED` es la que delata un evil twin más cercano que el AP real; `NONCEREUSE`/`NONCEDEGRADE` detectan reinstalación de clave (KRACK). Dejarlas apagadas y luego decir que el WIDS no vio nada es un fallo de configuración, no del producto.

   En `kismet_alerts.conf`, el formato es `alert=NOMBRE,tasa/unidad,ráfaga/unidad`, y una alerta se apaga poniendo la tasa a cero:

   ```text
   # Activar las tres que vienen apagadas
   alert=OVERPOWERED,5/min,1/sec
   alert=NONCEREUSE,5/min,1/sec
   alert=NONCEDEGRADE,5/min,1/sec

   # Inventario de SSID autorizados: sin esto, APSPOOF no dispara nunca
   apspoof=CorpWiFi:ssidregex="^CorpWiFi$",validmacs="00:11:22:aa:bb:cc,00:11:22:aa:bb:cd"
   ```

   <mark style="background: #FFB8EBA6;">`validmacs` admite varias direcciones separadas por comas</mark>, así que un SSID servido por 40 APs necesita las 40 — en una red grande esto se genera desde el inventario del controlador, no a mano. El catálogo completo de alertas está en [[02 - Alertas y uso como WIDS]].
3. **Alertar sobre asociaciones sin M2.** Es la firma del PMKID y no existe como regla de serie en casi ningún producto; hay que construirla sobre los eventos del controlador. Si lo que hay es una captura y no un WIDS, la misma firma se busca con dos pasadas de `tshark` y una diferencia de conjuntos:

   ```shell-session
   $ tshark -r sensor.pcapng -Y 'wlan.fc.type_subtype == 0x00' -T fields -e wlan.sa | sort -u > asociados.txt
   $ tshark -r sensor.pcapng -Y 'eapol.keydes.key_info.key_mic == 1' -T fields -e wlan.sa | sort -u > con_m2.txt
   $ comm -23 asociados.txt con_m2.txt
   ```

   Lo que sale es la lista de MAC que **pidieron asociación y nunca completaron el handshake**: ruido de cobertura marginal, o un `hcxdumptool` cosechando PMKID.
4. **Correlacionar silencio del RADIUS con presencia física.** Un usuario que lleva horas en el edificio y cuyo RADIUS deja de verlo durante diez minutos, mientras el controlador tampoco lo tiene asociado, estuvo conectado a **otra cosa**. Es la única señal fiable de evil twin desde el lado cableado.
5. **Telemetría del cliente.** Windows registra el certificado de servidor aceptado en una conexión 802.1X; recolectarlo por Intune o por el EDR y alertar cuando no coincide con la CA corporativa detecta el evil twin **desde el único punto que siempre está presente**: el propio equipo atacado.
6. **Inventario de SSID autorizados en el WIDS.** `APSPOOF` sólo funciona si el WIDS sabe qué BSSID son legítimos. Sin esa lista, la alerta no existe.

> [!danger]+ La contención automática de APs no autorizados tiene riesgo legal
> Casi todos los WIPS comerciales pueden "contener" un AP no autorizado emitiendo deauth contra él. Si el AP contenido resulta ser el de la cafetería de al lado, la organización está emitiendo una denegación de servicio contra una red de un tercero. En varias jurisdicciones eso es sancionable —la FCC ha multado a hoteles por ello— y en la UE entra en el mismo terreno que el *jamming*. La recomendación correcta es **contención manual, previa validación**, no automática por regla.

# Qué va en el informe

El umbral concreto bajo el que hay que mantenerse en cada fase está integrado en [[15 - Playbook de ataque a WPA2]].

Separar siempre dos cosas: **qué detectó el cliente durante la prueba** y **qué habría podido detectar**. Lo primero es un hecho del engagement; lo segundo es la recomendación. Un informe que sólo dice "el WIDS no nos detectó" sin explicar qué alerta concreta estaba deshabilitada, qué canal no se muestreaba y qué correlación falta, no es accionable.

> [!info]+ Fuentes de esta nota
> Nombres y umbrales de alerta, y cuáles vienen deshabilitadas: [documentación de alertas de Kismet](https://www.kismetwireless.net/docs/readme/alerts/) y la nota [[02 - Alertas y uso como WIDS]] de este vault. Códigos de motivo: `enum ieee80211_reasoncode` de `include/linux/ieee80211.h`. Comportamiento PMF-aware y motivo `8` de `hcxdumptool`: su código fuente, rama `master`, 2026-12-16. Conducta de `aireplay-ng` con `-0`: documentación de [aircrack-ng](https://www.aircrack-ng.org/doku.php?id=deauthentication). Sanciones por bloqueo de redes ajenas: expedientes de la [FCC sobre Wi-Fi blocking](https://www.fcc.gov/general/wi-fi-blocking).

Y el límite de la contramedida estrella: `MFPR=1` cierra la desautenticación y con ella la mitad del repertorio ruidoso, pero **no** el PMKID, ni la captura pasiva, ni el evil twin, ni los ataques de capa de trama. Las once filas del balance están en [[04 - Los límites reales de PMF]].
