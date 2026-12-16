---
tags:
  - Wi-Fi/Operativa
  - Pentesting/Enumeracion
Descripción: "Convertir capturas en SQLite consultable con wifi_db: las diez vistas que produce, la columna pmf que decide el plan y las consultas que hacen el informe solo"
Fecha de actualización: 2026-12-16
Nota previa: "[[01 - Wardriving y cartografía de RF]]"
Nota siguiente: "[[03 - Robo de PSK desde máquinas comprometidas]]"
Area: "[[Operativa de campo.base|Operativa de campo]]"
---

El paso que casi todo el mundo salta: <mark style="background: #ADCCFFA6;">convertir las capturas en una base de datos consultable antes de atacar nada</mark>. Con veinte AP y doscientos clientes, mirar el CSV de `airodump-ng` a ojo no escala, y las preguntas que importan —¿cuáles tienen PMF?, ¿cuáles corren en modo transición?— no se responden mirando.

La herramienta es `r4ulcl/wifi_db`, y es de las que marcan la diferencia y HTB apenas menciona.

# Qué extrae

Su propia descripción es un inventario de lo que una auditoría necesita:

| Extrae | Tabla / formato |
| ------ | --------------- |
| **Handshakes en formato 22000** | `Handshake`, columna `hashcat` |
| Identidades de 802.1X (MGT) | `Identity` |
| **Pares reto/respuesta de EAP-MD5** | `EAPMD5` → `hashcat -m 4800` |
| **Certificados X.509** de EAP-TLS/PEAP/TTLS | `Certificate`, servidor y cliente |
| Desglose RSN/WPA por AP | `AP` |
| **Estado de PMF** | `AP.pmf` |
| Capacidades 802.11r/k/v, MBSSID, CSA | `AP` |
| Información de WPS, decodificada | `AP` |
| Clientes con **MAC aleatorizada**, y su *fingerprint* por IE de probe | `Probe` |

<mark style="background: #FFB86CA6;">La fila de los certificados es la más valiosa y no la tiene ninguna otra herramienta</mark>: guarda el `cert_type`, el *common name* de sujeto y emisor, las fechas de validez, el algoritmo y tamaño de clave, el flag `self_signed` y la huella `sha256_fingerprint`. Eso es exactamente lo que hace falta para clonar el RADIUS en un evil twin Enterprise → [[07 - Reconocimiento de una red WPA2-Enterprise]].

# Montaje

La captura, con los tres flags que la herramienta necesita:

```shell-session
$ sudo airodump-ng wlan0mon -w scan --manufacturer --wps --gpsd
```

Y el procesado. Vía Docker, que es lo que su README recomienda:

```shell-session
$ touch db.SQLITE && chmod a+rw db.SQLITE
$ docker run -t -v $PWD/db.SQLITE:/app/db.SQLITE -v /ruta/capturas:/captures/ r4ulcl/wifi_db
```

O con la instalación manual, sobre un fichero o sobre una carpeta entera:

```shell-session
$ python3 wifi_db.py scan-01
$ python3 wifi_db.py -d database.sqlite carpeta-de-capturas
```

> [!warning]+ Sólo lee capturas de `airodump-ng`
> Las secciones **Kismet** y **Wigle** de su README están marcadas como `TODO`. <mark style="background: #FF5582A6;">Una captura hecha con `kismet` no se puede importar</mark>, lo que obliga a decidir la herramienta de captura antes de salir al campo, no después.
>
> Si se quiere lo mejor de ambos, hay que capturar en paralelo con dos radios: una con `kismet` para el WIDS y la base de datos de alertas, otra con `airodump-ng` para alimentar `wifi_db`.

# Las diez vistas

Son el verdadero producto: consultas ya escritas sobre el modelo.

| Vista | Para qué sirve en un engagement |
| ----- | ------------------------------- |
| **`SummaryAP`** | <mark style="background: #8000E1A6;">La vista madre: agrupa por SSID **y** cifrado</mark> |
| `SecurityAP` | `wpa_version`, `akm_suites`, cifrados, `enterprise`, `mfpc`, `mfpr` por BSSID |
| `CapabilitiesAP` | `ft_80211r`, `mobility_domain_id`, `rrm_80211k`, `bss_transition_80211v`, `mbssid`, `csa` |
| **`CertificateAP`** | Los certificados del RADIUS, con `self_signed` y huella |
| `IdentityAP` | Identidades 802.1X capturadas, con el método |
| **`HandshakeAP`** | Handshakes por AP, con la línea de hashcat lista |
| `HandshakeAPUnique` | Lo mismo, agrupado por SSID |
| `ConnectedAP` | Qué cliente está en qué AP, con fabricante |
| `ProbeClients` | Qué SSID pide cada cliente → la PNL cosechada |
| **`ProbeClientsConnected`** | Probes de clientes **excluyendo** el SSID al que ya están conectados |

## Por qué `SummaryAP` es la importante

Agrupa por SSID **y** por cifrado, de modo que *"the same SSID running different security settings shows up as separate rows (handy for spotting mixed or downgraded configurations)"*.

<mark style="background: #FF5582A6;">Eso detecta de un vistazo el fallo más rentable del parque moderno</mark>: el mismo SSID corriendo WPA2 en unos AP y WPA3 en otros, o en modo transición. Dos filas con el mismo nombre y distinta columna `wpa_version` es el hallazgo, y encontrarlo a mano en un CSV de doscientas líneas es improbable.

Cada fila trae además el recuento de AP, el de clientes distintos, todos los fabricantes vistos y si el SSID está oculto.

## `ProbeClientsConnected`, la que nadie usa

Filtra los probes para **excluir** el SSID al que el cliente ya está conectado. Lo que queda es: qué **otras** redes busca cada dispositivo presente.

| Lo que aparece | Qué significa |
| -------------- | ------------- |
| Un SSID de otra sede | El dispositivo viaja entre oficinas |
| Un SSID doméstico | Un portátil corporativo que se lleva a casa |
| Un SSID **oculto** | Objetivo de evil twin inmediato → [[01 - La lista de redes preferidas como superficie]] |
| Nada | Parque moderno y bien configurado |

# Las consultas que hacen el informe

```sql
-- Redes sin PMF obligatorio: la deauth funciona contra todas
SELECT ssid, bssid, wpa_version, akm_suites, pmf
FROM AP WHERE pmf != 'Required' AND encryption IS NOT NULL
ORDER BY ssid;
```

```sql
-- El mismo SSID con configuraciones distintas: modo transición o parque inconsistente
SELECT ssid, COUNT(DISTINCT encryption) AS variantes
FROM AP WHERE ssid != '' GROUP BY ssid HAVING variantes > 1;
```

```sql
-- APs con WPS activo: atajo disponible
SELECT ssid, bssid, wps_version, wps_config_methods_text
FROM AP WHERE wps_version IS NOT NULL;
```

```sql
-- Certificados de RADIUS autofirmados: los clientes no pueden validar nada
SELECT ssid, bssid, subject_common_name, issuer_common_name, self_signed
FROM CertificateAP WHERE self_signed = 1;
```

```sql
-- Material 802.11r: handshakes de tipo 03/04 en formato 22000
SELECT ssid, bssid, mobility_domain_id FROM AP WHERE ft_80211r = 1;
```

<mark style="background: #FFB8EBA6;">La primera consulta es la que decide el plan entero de la fase de ataque</mark>, y la cuarta es un hallazgo de severidad alta escrito solo: un certificado autofirmado significa que `domain_suffix_match` no puede funcionar y que el evil twin Enterprise está abierto → [[08 - WPA2-Enterprise, evil twin y robo de credenciales]].

# Los campos decodificados

Dos columnas traen la interpretación hecha, y ahorran consultar la especificación:

| Columna | Ejemplo |
| ------- | ------- |
| `rsn_capabilities_text` | `0x00c0` → `MFPR, MFPC` |
| `wps_config_methods_text` | `0x218c` → `Label, PushButton, Keypad, Virtual Display PIN` |

La segunda importa para elegir el ataque de WPS: <mark style="background: #8000E1A6;">un AP que anuncia `PushButton` pero no `Label` no tiene PIN de etiqueta que atacar</mark>, y eso descarta Pixie Dust antes de intentarlo.

# Lo que no cubre

| Hueco | Alternativa |
| ----- | ----------- |
| No importa capturas de Kismet | Capturar también con `airodump-ng` |
| No procesa PMKID | `hcxpcapngtool` → [[00 - La suite hcx]] |
| No correlaciona con el inventario del cliente | `JOIN` manual contra una tabla propia |
| No hace nada con las coordenadas | `kismetdb_to_kml` por separado |

El segundo es el relevante: <mark style="background: #FF5582A6;">el PMKID, que es la vía de ataque sin cliente más usada contra WPA2, no está en el modelo</mark>. La cadena `hcx` sigue siendo necesaria en paralelo → [[03 - PMKID en 2026 y los APs que siguen respondiendo]].

# Correlacionar con el inventario

El valor extra está en comparar lo capturado con lo declarado:

```sql
ATTACH DATABASE 'inventario.sqlite' AS inv;

-- APs audibles que el cliente NO tiene inventariados
SELECT a.ssid, a.bssid, a.manuf, a.channel
FROM AP a LEFT JOIN inv.autorizados i ON a.bssid = i.bssid
WHERE i.bssid IS NULL AND a.ssid != '';
```

Esa consulta produce la lista de **APs no autorizados**, que es uno de los hallazgos más limpios de reportar y el que justifica por sí solo haber montado la base de datos.

> [!info]+ Fuentes de esta nota
> Todas las tablas, columnas, vistas, los ejemplos de decodificación (`0x00c0` → `MFPR, MFPC`; `0x218c` → `Label, PushButton, Keypad, Virtual Display PIN`), el comando de captura recomendado, los dos modos de instalación y el estado `TODO` de las secciones Kismet y Wigle, del [README de `r4ulcl/wifi_db`](https://github.com/r4ulcl/wifi_db), consultado el 2026-12-16 (rama `master`, último *push* 2026-12-07). Las consultas SQL de ejemplo son propias, escritas contra el esquema que ese README documenta. Modo `4800` de hashcat para EAP-MD5, de su lista oficial de modos.
