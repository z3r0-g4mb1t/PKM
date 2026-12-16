# CWPE — notas operativas, erratas de HTB y estado de herramientas

Leer antes de extraer o editar cualquier módulo Wi-Fi.

#### CWPE — notas operativas

- **Legacy borrado (2026-08-01)**: `Hacking Wi-Fi/001 - Introducción/Fundamentos.md` era una traducción automática cruda de las secciones 1-3 del módulo 222 ("marcos de balizas", "Cuadros IEEE", "el marco MAC") sin cumplir ningún estándar del vault. Se rehízo desde cero. Igual con `Referencias.md` (dos URLs sueltas sin frontmatter), integradas como fuentes citadas.
- **Regulación del espectro**: el canal y la potencia legales dependen del **dominio regulatorio** (`iw reg get` / `crda`). En la UE rige la **ETSI EN 300 328** (2,4 GHz) y **EN 301 893** (5 GHz, DFS+TPC obligatorios); en 6 GHz, la Decisión (UE) 2021/1067 abre 5945-6425 MHz sólo para LPI/VLP en interiores. Un `iw reg set BO` para desbloquear canales/potencia es **ilegal** fuera del laboratorio y además delata al operador.
- **Marco legal español**: interceptar tráfico Wi-Fi ajeno encaja en el **art. 197 bis CP** (acceso a sistemas) y en el **art. 197.1 CP** (interceptación de telecomunicaciones); descifrar una PSK ajena agrava. En un engagement hace falta autorización escrita del titular **y** que el alcance geográfico esté acotado (las ondas no respetan el perímetro del cliente — riesgo de captar redes de terceros).
- **HTB usa herramientas obsoletas en todo el path.** Los módulos se apoyan casi por completo en `iwconfig`/`iwlist`/`ifconfig` (`wireless-tools` está deprecado y habla WEXT, que **no entiende 802.11ac/ax ni 6 GHz**) y en `dhclient` (ISC DHCP descontinuado en diciembre de 2022). Las notas usan `iw`, `ip`, `dhcpcd`/`nmcli` y traen una tabla de equivalencias en `04 - Interfaces, chipsets y drivers`.
- **`mdk3` → `mdk4`**: el módulo 222 enseña `mdk3` (muerto, fuera de los repos) para la fuerza bruta de SSID ocultos; el 186 ya usa `mdk4`. Todo el vault usa `mdk4`.

##### Erratas de HTB detectadas y corregidas en 222/186/185

- **222 · deauth bidireccional**: afirma que las tramas de desasociación/desautenticación "se envían **del AP al cliente**". Es falso —son bidireccionales— y su propia captura de ejemplo muestra una que va del cliente al AP.
- **222 · `PMF` no se menciona nunca**: presenta la deauth como vía estándar de captura de handshake sin decir que `802.11w` la invalida, y que **`PMF` es obligatorio para certificar desde Wi-Fi 6 (2020)** y Wi-Fi 7 exige además *beacon protection*. Es el desfase más grave del módulo.
- **222 · "monitor mode, también conocido como modo promiscuo"**: son cosas distintas (asociado + tramas Ethernet vs. RFMON + tramas 802.11 crudas con radiotap).
- **222 · autenticación**: presenta `Shared Key` como el sistema de WPA/WPA2. `Shared Key` es de **WEP**; WPA/WPA2/WPA3 usan `Open System` en la fase 802.11 y su seguridad está en el RSN posterior.
- **222 · columna `PWR` de airodump-ng**: dice "cuanto más alto, mejor". Es RSSI en **dBm negativos**, y **`-1` significa que el driver no reporta potencia**, no señal pésima.
- **222 · ad-hoc/IBSS**: afirma que los sistemas mesh domésticos lo usan para el backhaul. Falso: usan 802.11s, EasyMesh o enlaces propietarios.
- **222 · tipos de trama**: da el tipo `11` por reservado. Desde 802.11ad-2012 es **Extension** (DMG Beacon, S1G Beacon).
- **222 · config WPA-Enterprise**: el `wpa_supplicant.conf` que enseña **no fija `eap`, `ca_cert` ni `domain_suffix_match`** — es exactamente la configuración vulnerable a evil twin, y no lo señala.
- **222 · WPA3**: indica que basta `key_mgmt=SAE`. Falta `ieee80211w=2` (obligatorio) y `sae_password` en vez de `psk`.
- **222/186 · `aircrack-ng -K`**: usa KoreK sin explicar que **PTW es el método por defecto y necesita 10× menos IVs** (20-40k frente a 250k-1,5M). El 185 sí lo explica bien.
- **186 · `wps_locked: 2`**: dice que significa "no bloqueado". Verificado en `src/libwps/libwps.h` de reaver: el enum es `UNLOCKED=0, WPSLOCKED=1, UNSPECIFIED=2` — el `2` es **"sin especificar"**, no una confirmación.
- **186 · OneShot en modo monitor**: lo pone en monitor con `airmon-ng`, pero OneShot opera sobre `wpa_supplicant`, que **no funciona en modo monitor**.
- **185 · script de fuerza bruta**: `if int(output.split('\n')[5][-1]) > 0` toma **el último carácter** de la línea; con 10 paquetes descifrados la línea acaba en `0` y **descarta la clave correcta**. Corregido con regex por etiqueta en `10 - Cracking - PTW, FMS y KoreK`.
- **Imagen rota en el propio HTB**: `/storage/modules/185/Diagrams/wep__3.png` devuelve **404**. No incrustada.

##### Erratas de HTB detectadas y corregidas en 312/305 (2026-08-04)

- **312 · tabla de protocolos**: empareja `802.11b` con WEP, `802.11g/n` con WPA y `802.11n/ac` con WPA2. Confunde **enmiendas de capa física** con **enmiendas de seguridad**; son ejes independientes.
- **312 · `?b`**: da `?l?u?d?s` como ejemplo, copiado de la fila de `?a`. `?b` es **`0x00`–`0xff`**.
- **312 · `--hook-threads`**: lo describe como "los hilos de CPU que usa hashcat". La ayuda oficial dice *"threads for a hook (per compute unit)"* — **no aplica a `-m 22000`**, que no tiene hook. El control real de hilos es `-T`.
- **312 · máscara de ejemplo**: el desglose de `?u?l?l?l?l?l?l?l?a?d?d?d?d?d` afirma que `?a` cubre "los últimos seis caracteres" cuando hay **un solo** `?a` en posición 9.
- **312 · combinator**: la salida `awk` de ejemplo imprime `wordpassword` en vez de `worldpassword`, y los ficheros del comando (`file1`/`file2`) no coinciden con los del ejemplo (`wordlist1`/`wordlist2`).
- **312 · precomputación**: la prosa dice "cracked in 0.6 seconds" cuando su propia salida marca **0.06**. Y presenta el precómputo como aceleración sin contar que **generar la tabla cuesta el mismo PBKDF2 que crackear**, y que hashcat ya amortiza la sal (= el ESSID) entre hashes de la misma red.
- **312 · nube**: propone `8 × NVIDIA Tesla K80` en GCP. **Deprecada 2023-05-01 y apagada 2024-05-01**; además Kepler quedó fuera de las versiones de CUDA que hashcat necesita. La receta es literalmente irreproducible.
- **312 · OUI**: `grep` sólo sobre `oui.txt` cubre **MA-L (24 bits)**. MA-M (28) y MA-S (36) viven en `oui28/mam.txt` y `oui36/oui36.txt`; con esos bloques, los 24 primeros bits **no identifican al fabricante**.
- **312/305 · `drygdryg/wpspin` y `drygdryg/OneShot`**: ambos **404** (ya documentado el 2026-08-01, reconfirmado). HTB los enlaza en dos módulos distintos. Fork vivo: `fulvius31/OneShot`.
- **312 · `wpapcap2john`**: enlazado desde el fork de terceros `willstruggle/john`. Es parte de **`openwall/john`** (`src/wpapcap2john.c`) y viene con el paquete.
- **305 · "ad-hoc"**: llama repetidamente *ad-hoc setup* a varios AP anunciando el mismo SSID. Eso es un **ESS** con roaming; ad-hoc/IBSS es lo contrario (sin AP). Mismo error conceptual que el módulo 222.
- **305 · `wpa=3`**: lo usa para un AP Enterprise justo tras hablar de WPA3. En `hostapd` `wpa` es un **mapa de bits**: `3` = WPA1+WPA2, no WPA3.
- **305 · `enable_mana`**: lo describe como *"the KARMA beacon attack"*. MANA ≠ KARMA, y `mana_loud` por defecto es **`0`**, no `1`.
- **305 · comandos `openssl` del cert MANA**: **rotos**. El `req -x509 -keyout ca-key.pem` sobrescribe la clave generada antes con `genpkey`; se pasa `-passin` a una clave sin cifrar; y `private_key_passwd` declara contraseña para una clave que no la tiene.
- **305 · WPA3**: nunca nombra **Dragonblood** (Vanhoef & Ronen, IEEE S&P 2020) ni las contramedidas `transition_disable` y `sae_pwe`, cuyos valores por defecto (`0` en ambos) son los vulnerables.
- **305 · `wps_locked: 2`**: reconfirmado contra `src/libwps/libwps.h` — `UNLOCKED=0, WPSLOCKED=1, UNSPECIFIED=2`. El `2` es "sin especificar".
- **305 · `sed -i` sobre `/opt/wordlist.txt`**: modifica **en el sitio** el diccionario compartido, dejándolo con el prefijo `admin:` pegado para cualquier ataque posterior.
- **305 · `route -n`**: la salida de ejemplo da `200.200.200.1` como destino de una ruta `/24`; debería ser `200.200.200.0`.
- **305 · `sslstrip`/SSL Intercept**: presentados como viables. Con HSTS y su lista de precarga están muertos contra cualquier sitio real; sólo funcionan contra el propio portal cautivo, que es HTTP por diseño.
- **305 · identidad EAP**: presenta la fuga de `DOMINIO\usuario` como universal. Sólo ocurre **sin identidad externa anónima** (`anonymous_identity`), y esa ausencia **es** el hallazgo.
- ⚠️ **Todo el laboratorio del path corre sobre `mac80211_hwsim`** (visible en su propia salida de `airmon-ng`: *"HTB Chipset of 802.11 radio(s) for mac80211"*). **No hay capa física**: sin propagación, colisiones, reintentos ni rate limiting real. Por eso la fuerza bruta online contra WPA3-SAE "funciona al cabo de un rato" — no extrapolar esos tiempos a un engagement.

##### Pasada de revisión (2026-08-04) — errores propios detectados y qué enseñan

Revisión de las 47 notas de la sesión. Igual que con *Attacking Network Protocols* y con el bloque de perímetro, **lo encontrado no vino de HTB sino de la redacción propia**, y el patrón se repite:

1. **Leer el nombre de la opción en vez de su ayuda.** Usé `hcxdumptool --essidlist` como control de alcance en **7 notas**. Su ayuda dice *"initialize ESSID list with these ESSIDs"*: alimenta el anillo de ESSID que la herramienta **transmite** en `PROBERESPONSE`, junto a `--proberesponsetx`. Es una opción **ofensiva**, no un filtro. <mark style="background: #FF5582A6;">El único control de alcance de la 7.x es `--bpf`</mark>. Mismo error de método que el de `eapolftpskwrittencount` → "FT-PSK".
2. **Cita mal atribuida.** Di `2.600 kH/s` para la RTX 4090 en `-m 22000` "según el benchmark de Chick3nman". El gist dice **2.533,3 kH/s**; el 2.600 venía de un resumen de terceros. Recalculada toda la tabla de keyspaces. Regla: **si se cita una fuente, el número sale de la fuente, no de un resumen**.
3. **Cifra plausible pero falsa.** Escribí que `aircrack-ng` va a "cientos de miles de claves por segundo" en CPU. La aritmética lo desmiente: ~16.000 compresiones SHA-1 por candidata sitúan la CPU en **miles**, dos o tres órdenes de magnitud bajo la GPU. Sustituido por el cálculo, que además explica el porqué.
4. **Salida de consola inventada… al corregir el punto anterior.** Al reescribir el bloque metí un `2043.71 k/s` de ejemplo que contradecía el aviso que acababa de escribir tres líneas más abajo. Eliminado. <mark style="background: #FF5582A6;">La regla del vault —toda salida se calcula o se ejecuta, nunca se estima— se incumple con más facilidad justo cuando se está arreglando otra cosa.</mark>
5. **Incoherencia numérica entre notas propias.** `Redes/03` decía "decenas de miles de intentos/s en GPU" mientras el resto de la sesión usaba 2,5 MH/s. Unificado, y aprovechado para añadir la comparación con NTLM (**288,5 GH/s**: ~114.000×), que explica mejor el punto que cualquiera de las dos cifras sueltas.
6. **Comando de otro sistema.** Cité `update-oui` para refrescar la base OUI; en Debian moderno es **`update-ieee-data`** (`update-oui` es el nombre de jessie). De paso: el paquete `ieee-data` trae los **cuatro** registros (`oui`, `mam`, `oui36`, `iab`) en `.txt` y `.csv`, así que la búsqueda MA-M/MA-S se puede hacer offline.
7. **Backtick dentro de un *code span* en una celda de tabla.** La fila de `?s` incluía `` ` `` y `|`, lo que cortaba el bloque y rompía la celda. Movido a bloque de código aparte. Verificar el renderizado, no sólo el texto.
8. **Afirmar lo que la documentación no dice.** Di por hecho que los híbridos aceptan `-j`/`-k`; la wiki no lo documenta. Reformulado como lo que sí es verificable —y más útil—: comprobarlo con `--stdout` antes de lanzar.
9. **Trampa de shell.** `hcxpmktool -l "$(cat fichero)"` rompe si el fichero tiene más de una línea, que es el caso normal. Corregido a `head -1` en las tres notas.
10. **Enlaces entrantes a cero.** Las 47 notas nuevas tenían **0 backlinks** desde el vault existente: sólo eran alcanzables por su `.base` y su cadena. <mark style="background: #FFB86CA6;">Escribir enlaces salientes no es integrar</mark>. Añadidos desde los predecesores naturales (fundamentos Wi-Fi, Aircrack-ng, ataques a contraseñas, arsenales de WPS y WEP) → 24 de 47 con entrada.

Y una corrección a una nota **preexistente**: `00 - Fundamentos/03 - Métodos de autenticación y cifrado` citaba `CVE-2019-9494/9495/9496` como "los canales laterales de SAE". Según el registro oficial, sólo el **9494** (y el `13377` con Brainpool) lo es: el **9495 es de EAP-pwd** y el **9496 es un DoS** por validación de estado ausente en el *confirm* de SAE.

##### Verificaciones que salvaron de introducir erratas propias

Tres veces la comprobación contra fuente primaria **desmintió una sospecha mía** y evitó "corregir" algo que estaba bien:

1. **`-O` no recorta la contraseña en `-m 22000`.** `module_22000.c` devuelve `pw_max = 63` sin variante optimizada. La regla "`-O` limita a 31" es cierta en otros modos, no en WPA.
2. **Las reglas de rechazo `>N`/`<N` de HTB son correctas.** La wiki oficial: `<N` rechaza longitud **mayor** que N y `>N` rechaza **menor** que N.
3. **Los formatos de John para Cisco son los que dice HTB.** `Raw-SHA256` acepta la cadena base64 de 43 caracteres del tipo 4 (con o sin prefijo `$cisco4$`, verificado en `rawSHA256_common_plug.c`), y los tipos 8 y 9 se detectan por sus prefijos.

Y un error **propio** detectado a tiempo: deduje "FT-PSK" del nombre de la variable `eapolftpskwrittencount` de `hcxpcapngtool`, cuando su ayuda dice que `-f` escribe *"WPA-PBKDF2-PMKID+EAPOL (hashcat -m 37100)"* para reutilizar el PBKDF2 entre PMKID y EAPOL. **Leer la ayuda, no el nombre de la variable.** (Y `37100` no existe todavía en hashcat: 0 coincidencias en su repositorio.)

##### Estado del ecosistema de herramientas (verificado 2026-08-01 contra la API de GitHub)

*(Ampliado el 2026-08-04 con los módulos 312/305.)* **`hashcat` va por la 7.1.2** (ago-2025; HTB usa 6.1.1/6.2.5) · **`hcxtools` y `hcxdumptool`, 7.1.2** (feb-2026) · `Kismet` **2025-09-R1** · `hostapd` **2.11** (jul-2024) · `EAPHammer` **v1.14.1** (sep-2024) · `nmap` **7.99** (HTB muestra 7.80, de 2019) · **`cowpatty`/`genpmk` muertos**: último commit **2018-12-04** · `wifiphisher` y `hostapd-mana` tienen **repo activo pero última release de 2018 y 2019** — se instalan desde `git` · `wacker` (WPA3-SAE online) último push jul-2023 · `JuicyPotato` sin tocar desde dic-2021 y **su vector está cerrado desde Windows 10 1809 / Server 2019** · `CeWL` 6.2.1 · `username-anarchy` v0.6 · **`CUPP` sin releases y su `-a` apunta a la Alecto DB, muerta** · `air-hammer` sin releases y ejecutado con `python2` · `wlangenpmkocl` **retirado de `hcxtools`**.

`hcxdumptool` (rel. 7.1.2, feb-2026) y `airgeddon` (jul-2026) son lo más activo · `pixiewps` activo en `master` (rel. 1.4.2 de 2018) · `reaver` t6x activo en `master`, **release v1.6.6 de marzo de 2020** · `aircrack-ng` **1.7 de mayo de 2022**, sin release desde entonces · `bully` **estancado desde octubre de 2023** · `Default-wps-pin` **abandonado desde 2014, Python 2** · **`drygdryg/OneShot` y `drygdryg/wpspin` han desaparecido de GitHub** — el fork vivo es `fulvius31/OneShot`. Aviso en las notas: un nombre de repositorio huérfano es blanco de suplantación.

##### Sesión 2026-12-16 — módulo 282 y actualización del ecosistema

**Los cinco módulos pendientes (282, 291, 304, 299, 298) son Tier III y están bloqueados** (500 cubos). De ellos sólo se puede obtener el **índice real de secciones** por `GET /api/v3/modules/<id>/sections`, que sí responde sin desbloquear; `GET /api/v2/modules/<id>/sections/<sid>` devuelve **403**. El contenido se redacta desde fuentes primarias, no desde HTB. Índices ya extraídos:

- **282** (15 secc.): WPA overview · Personal (recon+bruteforce, MIC 4-way, PMKID) · Enterprise (overview, recon, bruteforce, EAP downgrade ×2, evil twin, **PEAP relay**, EAP-TLS, EAP-MD5) · skills assessment.
- **291** (16): intro · manual evil twin (WPA2, Karma&Mana, WPA3, Enterprise) · automatizado (Fluxion, Airgeddon, WifiPhisher, EAPHammer) · MiTM (overview, DNS spoofing ×2, **evilginx2/MFA**, SSL intercept) · **evil portals con Flipper Zero**.
- **304** (16): WPA3 overview · OWE (overview, recon, *handshake en Python*, evil twin, **OWE Collider**, transition mode) · SAE (overview, recon, downgrade, brute online, **SAE Collider**, evil twin, DoS) · Enterprise.
- **299** (17): intro+lab+recon · indirecta (MAC spoof, **VPN bypass**, ARP hijack, intercepción HTTP ×2, hostile portal) · hijacking de clientes ×3 · directa (brute, XSS/cmdi, host header+upload, LFI+excepción propia).
- **298** (30): recon (airodump, GPSD, Kismet WebUI, KismetDB, Sparrow-Wifi, wifi_db, LinSSID, WiGLE) · brute (air-hammer, reaver, WifiBF, wacker) · auto (Fern, H4rpy, Wifite2) · evil twin auto (EAPHammer, Airgeddon, Wirespy, Wifipumpkin3) · cracking (aircrack, cowpatty, pyrit, pmkidcracker) · MiTM (ettercap, bettercap) · misc (DHCP starvation, firmware de router, **robo de PSK de máquinas comprometidas**).

###### Erratas **propias** corregidas en esta sesión

- **`hostapd-mana` ya no está congelado en 2019.** `09/07 - Karma y MANA` afirmaba que su última versión etiquetada era la **2.6.5 (ene-2019)** y que "no soporta SAE, OWE ni 6 GHz". Falso desde el **2026-08-16**: se publicaron la 2.10 y la **2.12**, esta portada al `hostapd` 2.12 (2026-08-07), con soporte declarado de **802.11be y 6 GHz** y los 16 modos EAP de intercepción pasando su test suite. El porte obligó a rehacer la integración con el manejo de sondas por los cambios de MLO/MBSSID. Corregido y marcado como "verificar en laboratorio".
- **El modo 37100 no es "pendiente de aterrizar": se retiró.** `07/03` decía que `hcxpcapngtool -f` escribía para un `-m 37100` aún no implementado en hashcat. El changelog de `hcxtools` del **2026-10-03** dice *"removed 37100 test mode"*. Lo que aterrizó en su lugar es otra cosa (ver abajo).

###### Estado del ecosistema — reverificado el 2026-12-16 (API de GitHub y `w1.fi/releases`)

| Herramienta | Antes (nota de ago-2026) | Ahora |
| - | - | - |
| `hashcat` | 7.1.2 (2025-08-23) | **8.1.0** (2026-11-30); 8.0.0 el 2026-10-25 |
| `hcxdumptool` / `hcxtools` | 7.1.2 (2026-02-08) | **8.1.0** (2026-11-30) |
| `hostapd` / `wpa_supplicant` | 2.11 (jul-2024) | **2.12** (2026-08-07) |
| `hostapd-mana` | 2.6.5 (ene-2019) | **2.12** (2026-08-16) |
| `airgeddon` | jul-2026 | **v12.10** (2026-11-12) |
| `fluxion` | — | **v6.39** (2026-11-06) |
| `bettercap` | — | **v2.42.0** (2026-11-21) |
| `wifite2` | — | 2.2.5 (2018-09), repo con push en 2026-08 → instalar de `git` |
| `wpa_sycophant` | — | v1.0 (2019-03), push 2026-10. Sólo *"Basic PEAP using MSCHAPv2"* |
| `mdk4` | — | 4.2 (2021-10), push 2026-05 |
| `EAPHammer` | v1.14.1 (2024-09) | sin cambios: **estancado** |
| `aircrack-ng` | 1.7 (2022-05) | sin release nueva; push 2026-10 |
| `air-hammer` | "sin releases, python2" | **último commit 2016-10-07**. Repo `Wh1t3Rh1n0/air-hammer` (no `blark/`) |
| `asleap` | — | **archivado** (sólo lectura) el 2026-09-09 |
| `eapmd5pass` | — | último push 2017-08-04 |
| `berate_ap` (SensePost) | — | push 2026-08-27 |
| `WPAxFuzz` | — | muy activo (2026-12-14), fuzzing de SAE/DoS → útil para el módulo 304 |
| `macstealer` (CVE-2022-47522) | — | push 2025-12-17 |
| `fragattacks` | — | push 2025-04-29 |
| Repos corregidos | `Tylous/Wirespy`, `MiningMasters/pmkidcracker` no existen | **`aress31/wirespy`** (push 2022-10) y **`n0mi1k/pmkidcracker`** (push 2023-06) |

###### El cambio técnico del año: FT-PSK crackeable (`WPA*03` / `WPA*04`)

`hashcat`, `hcxtools` y `hcxdumptool` **8.0.0** (2026-10-25) añadieron **soporte de WPA-FT-PSK** a los modos `2200x`. Verificado en `src/modules/module_22000.c`:

- Tipos de línea nuevos **`WPA*03`** (PMKID de FT = `PMKR1Name`) y **`WPA*04`** (MIC de handshake FT), con **12 campos** frente a los 9 de `WPA*01`/`WPA*02`: los extra son **MDID, R0KH-ID y R1KH-ID**. El parser rechaza líneas FT que no traigan los tres (`token_cnt != 12` → `PARSER_SALT_VALUE`).
- La derivación que implementa coincide con `wpa_derive_pmk_r0()`/`wpa_derive_pmk_r1_name()` de hostap: `PMK-R0 = KDF-384(XXKey,"FT-R0", SSIDlen||SSID||MDID||R0KHlen||R0KH-ID||S0KH-ID)` y `PMKR1Name = Truncate-128(SHA-256("FT-R1N"||PMKR0Name||R1KH-ID||S1KH-ID))`. **`XXKey` es la PSK** en FT-PSK, de ahí que todo cuelgue de la passphrase.
- **Rompe la compatibilidad hacia atrás**: *"not(!) backwards compatible with hashcat before commit 6847f77"*. Mantener los tres binarios en la misma rama mayor.
- `hcxhashtool` tuvo el soporte FT **roto y desactivado a propósito** del 2026-11-15 al 11-18; arreglado en 8.1.0.
- `pw_max = 63` sigue sin variante optimizada (reconfirmado).
- Otros cambios 8.x: `whoismac` **retirada** (→ `hcxhashtool --show-vendor=<MAC>`), perfiles movidos a `~/.local/share/hcxtools`, límite EAPOL 512 B internos / 255 en el fichero 22000, `-T` (parar el salto de canal al detectar AP), `--bpfo` (optimización del BPF), `--rdt` (desactivar `TIOCGWINSZ`).
- Desde 7.0.0, **el GPS salió de `hcxdumptool` a `hcxnmealog`**, y `-c` **exige letra de banda** (`a`=2,4 GHz, `b`=5, `c`=6, `d`=60, `e`=902 MHz): `-c 36` a secas falla al armar la interfaz.
- `hcxdumptool` es **PMF-aware**: no transmite DISASSOCIATION a APs con `MFP_REQUIRED`, y el motivo que emite es `WLAN_REASON_DISASSOC_STA_HAS_LEFT` (**8**), no el `1` de `aireplay-ng`.

###### Verificaciones contra fuente primaria que sostienen el módulo 282

- **MSK → PMK**: `ieee802_1x_get_keys()` de hostap construye `aaaEapKeyData = MS-MPPE-Recv-Key || MS-MPPE-Send-Key` y toma `PMK_LEN` bytes. Los atributos son de RFC 2548, transportados según RFC 3579 §4.1.
- **EAP-MD5 no puede sostener WPA2**: la tabla de *Security Claims* de RFC 3748 §5.4 da `Key derivation: No`. Sólo sirve como método **interno** de PEAP/TTLS o en 802.1X cableado.
- **Relay de PEAP**: el PMK se deriva del **túnel externo** cuando el *crypto-binding* está desactivado (SensePost, 2019-06-25), y éste **viene desactivado por defecto en Windows, Android e iOS**.
- **EAP-TLS sobre TLS 1.2 filtra la identidad del cliente**: el `Certificate` del cliente viaja antes del `ChangeCipherSpec`. RFC 9190 (EAP-TLS 1.3) lo confirma por contraste: mejora la privacidad *"never disclosing the peer identity"*.
- **El mito de 802.11r en el PMKID**: desmontado por Óscar Alfonso Díaz (autor de `airgeddon`) en NCC Group, **2024-12-12**, con un `hostapd` compilado con `CONFIG_IEEE80211R=n`. Su artículo **no aporta cifras ni modelos**; cualquier porcentaje de "routers vulnerables" atribuido a él es inventado.
- **Campos de filtro de Wireshark** verificados en la *Display Filter Reference*: `wlan.rsn.akms.type`, `wlan.rsn.pcs.type`, `wlan.rsn.capabilities.mfpc`/`.mfpr`, `wlan.rsn.ie.pmkid`, `wlan.mobility_domain.mdid`, `wlan.mobility_domain.ft_capab.ft_over_ds`, `eap.code`, `eap.type`, `eap.identity`, **`eap.desired_type`** (el tipo que pide un Legacy Nak).
- **Números de método EAP** tomados del registro de IANA, no de memoria: `17` es *EAP-Cisco Wireless* (LEAP), `26` *MS-EAP-Authentication*, `29` *EAP-MSCHAP-V2*, `52` *EAP-pwd*, `55` *TEAP*.
- **`mdk4` modo `m`**: *"AP will then shutdown for a whole minute"*; `-j` usa el exploit de QoS con pocos paquetes. Por defecto 70 paquetes/ráfaga cada 10 s a 400 pps.

##### Sesión 2026-12-16 (cont.) — módulos 291, 304, 299, 298 y la ampliación senior

Con esto la CWPE queda **completa** (10/10). Alta de 5 Level-2 nuevos y 8 carpetas en `Tools/07 - Wi-Fi/`; ver ADR 046 y 047.

###### Nombres de repositorio que la literatura cita mal

Comprobados con `gh api search/repositories`. Los cuatro primeros dan **404** con el nombre que circula:

| Nombre que circula | Nombre real | Estado |
| - | - | - |
| `sensepost/wifi_db` | **`r4ulcl/wifi_db`** | Vivo (2026-12-07). Rama por defecto **`master`**, no `main` |
| `ThomasHabets/sparrow-wifi` | **`ghostop14/sparrow-wifi`** | Vivo (2026-11-20) |
| `vanhoefm/dragondrain-tool` | **`vanhoefm/dragondrain-and-time`** | 2022-08-04 |
| `MS-WEB/h4rpy` | — | **No encontrado** |

###### Erratas propias detectadas y corregidas

- **El canal lateral de Dragonblood sí tiene herramienta**: `dragontime`, en `dragondrain-and-time`. El hueco que afirmaba lo contrario en `05/13 - Arsenal de ataque a WPA3` estaba mal y se reescribió: existe **explotador**, no **detector** (sus autores: *"was created to carry out attacks, not to detect whether an implementation is vulnerable"*).
- **Flag inventado**: `--redirect-to-hostile-portal` no existe en `core/cli.py` de eaphammer. Los reales son `--pivot`, `--lport`, `--payload`, `--portal-template`, `--portal-cert`, `--captive-portal-server-only`, y el clonador `--create-template --url --name --add-download-form --dl-form-message`.
- **Errata de EAPHammer, no mía**: la ayuda de `--payload` dice *"defaults to payload.msi test file"*; el valor por defecto en el código es **`profile.msi`**.
- **`--transition-ssid` / `--transition-bssid` de EAPHammer son OWE en transición**, no el downgrade de WPA3-SAE. Dos notas de `Tools/EAPHammer/` lo decían mal.
- **Flags incompatibles de `berate_ap`**: `--eap --mana --mana-wpe` juntos no valen. El README especifica que las WPE *"have to be enabled seperatly"* y que `--mana-wpa` *"currently requires that mana attacks be disabled"*.

###### Hechos verificados que sostienen la ampliación senior

- **FragAttacks son 11 CVE**, no 12: 3 de diseño (`24586` fragment cache, `24587` mixed key, `24588` A-MSDU) y 8 de implementación (`26139`, `26140`, `26142`-`26147`). Extraídos del texto del README.
- **WPA3 no cierra nada de la capa de trama**: *"the attacks are identical against WPA2 and WPA3 because their CCMP and GCMP encryption ciphers are identical"*. Es el hecho que vertebra el Level-2 `10`.
- **Falso negativo silencioso**: con una tarjeta no soportada, FragAttacks *"might say a device is secure although it's not"*. Única con 5 GHz y los dos modos sin firmware parcheado: **Alfa AWUS036ACM**.
- **`hcxdumptool` captura handshakes de clientes de 5/6 GHz desde 2,4 GHz**, con *"only one single M2"*. Es el atajo que evita necesitar radio de 6 GHz.
- **Los chipsets con 6 GHz son los que peor funcionan**: `mt76` *"active monitor mode is broken"*; Intel *"Monitor mode and frame injection problems"*; Broadcom ni monitor ni inyección; Qualcomm sin inyección. Los funcionales (`ath9k_htc`, `rt2800usb`) son *"old chipset"* y no ven la banda. **No hay captura fiable en monitor en 6 GHz en 2026.**
- **PSC**: 15 canales, `5 + 16n` → 5, 21, 37, 53, 69, 85, 101, 117, 133, 149, 165, 181, 197, 213, 229. Son el canal primario de 20 MHz de cada canal de 80 MHz, y no sirven si el AP tiene el primario fuera de un PSC.
- **RNR** (etiqueta **201**): un AP de 2,4/5 GHz colocalizado anuncia canal y clase de operación de sus radios de 6 GHz. <mark>Permite enumerar 6 GHz de forma **pasiva e indetectable** sin radio para la banda.</mark>
- **MLO**: la PTK se deriva **una vez** con las MAC del **MLD**; GTK, IGTK y BIGTK son **por enlace**. El 4-way y 802.1X usan la MLD MAC; las de gestión, la link MAC. La autenticación ocurre en **un solo enlace de establecimiento**. Consecuencia: la cadena `hcxpcapngtool` → `hashcat -m 22000` toma las MAC de la cabecera y produce un hash que **nunca casa**, sin aviso.
- **Rye y Levin, IEEE S&P 2024**: el servicio de posicionamiento de Apple devuelve hasta **400 BSSID vecinos no solicitados** por consulta, sin autenticar ni limitar la tasa. Corpus del paper: **490 940 552** BSSID. <mark>La cifra de "2 000 millones" que circula es de fuentes secundarias, no del paper.</mark>
- **Aleatorización de MAC**: Vanhoef, Matte y Piessens (AsiaCCS 2016) agrupan por huella de elementos de información y la combinan con **números de secuencia incrementales**; hay además dos ataques que revelan la MAC real. Los ataques de temporización están en el WiSec 2016 del mismo grupo.
- **Lo que PMF deja fuera**: gestión pre-asociación, **tramas de control** (sin protección en ninguna versión → CTS flood con `Duration/ID` de hasta 32 767 µs, sin contramedida en el estándar) y beacons salvo `beacon_prot=1`. De once vectores del área, **seis sobreviven** a `MFPR=1`.
- **MacStealer** (`CVE-2022-47522`): *"The attack is identical against Enterprise WPA1, WPA2 and WPA3"*, y *"our attack cannot bypass VLANs"* — de ahí que la recomendación estructural sea segmentación por VLAN y no "client isolation". Sólo tiene sentido **si el aislamiento está activado**; sin él, basta ARP poisoning.

###### Decisión sobre el arsenal del módulo 298

Las ~22 herramientas del módulo no reciben carpeta cada una. Ocho la tienen (`wifi_db`, `airgeddon`, `Fluxion`, `Wifite`, `sparrow-wifi`, `iodine`, `evilginx`, `berate_ap`); las muertas o redundantes (`cowpatty` sin commit desde **2018-12-04**, `wirespy` desde **2022-10-15**, `pmkidcracker`, `pyrit`, `Fern`, `wifipumpkin3`, `LinSSID`) se cubren en la tabla *"Lo que los temarios siguen citando y ya no existe"* de `00/10 - Arsenal de herramientas Wi-Fi`, donde su **estado** es la información. `wacker` y `air-hammer` se mantienen destacados por ser insustituibles (SAE online y spraying 802.1X).

###### Huecos del arsenal declarados en las notas

1. No hay herramienta empaquetada de **Kr00k** (procedimiento manual con `aireplay-ng` + `airdecap-ng -k 00…00`).
2. **Ninguna herramienta maneja MLO** correctamente (el fallo silencioso del hash 22000).
3. No hay captura fiable en **monitor en 6 GHz**: es de drivers.
4. No hay prueba de **Beacon Protection**.
5. No hay implementación de la **huella de IE** ni del seguimiento por número de secuencia ni de los ataques de temporización.
6. No hay **higiene automática de capturas** (filtrar al alcance autorizado al guardar, no al redactar).

### Ronda de verificación de comandos (2026-12-16, cierre)

Se verificó **todo** comando de los bloques `10`-`12` contra fuente primaria. Siete erratas propias encontradas y corregidas:

| Errata | Realidad verificada | Fuente |
| - | - | - |
| `macstealer.py --test-isolation` | No existe. Son `--ping`, `--other-bss`, `--c2c <if>`, `--c2c-eth <if>`, `--server`, `--config`. Las dos `--c2c` exigen **dos tarjetas** | README del repo |
| `fragattack.py wlan0 ping I,P --ap` | `--ap` va **antes** del comando y significa *probar un cliente* (monta un AP `testnetwork`/`abcdefgh`). Para probar un AP se usa `research/client.conf` y **no** se pone `--ap` | README §5-6 |
| `airdecap-ng -k 00…00` para Kr00k | <mark>No descifra nada</mark>: `-k` toma la **PMK** y `calc_ptk(st_cur, opt.pmk)` deriva la PTK; descifra con `ptk+32`. Kr00k usa una **TK** de ceros, saltándose la derivación. No hay herramienta pública | `src/airdecap-ng/airdecap-ng.c` |
| `hcxdumptool -w X --rcascan=active` | Incompatibles: *"combination of --rcascan and -w is not allowed"*. Son dos pasos | `hcxdumptool.c` |
| `hcxpcapngtool --filtermode=2 --filterlist_ap=` | **No existen** en ninguno de los dos binarios. El filtrado actual es BPF: `--bpfc` compila, `--bpf` aplica, límite `BPF_MAXINSNS` | `hcxdumptool.c` + `hcxpcapngtool.c` |
| `tshark -Y 'wlan.fc.type_subtype == 0x000d'` como FILS Discovery | `0x0D` es `MGT_ACTION` entero. FILS Discovery es Public Action: `wlan.fixed.category_code == 4 && wlan.fixed.publicact == 34` | `packet-ieee80211.c` |
| `iw set freq 5975 80 6025` | El tercero es el **centro**, no el borde: el bloque 5945-6025 centra en **5985**. 6025 lo rechaza el kernel | `iw.h` |
| `mdk4 a` como "DoS de tramas de control" | Modo `a` = *"Authentication Denial-Of-Service"*. **Ninguno** de sus diez modos toca el NAV ni inunda con CTS | README de mdk4 |

Hechos nuevos incorporados en la misma ronda:

- **`krack-ft-test.py`** existe y es el que audita el handshake FT de un **AP** (`CVE-2017-13082`). No es un fallo de la especificación: *"if the state machine as shown in Figure 13-15 of the 802.11-2016 standard is faithfully implemented, the AP will not reinstall"*. No necesita MITM **porque la FT Reassociation Request no lleva contador de repetición**. Firma en captura: paquetes 779-1127 de `example-ft.pcapng` con **IV de CCMP = 1**.
- Parámetros reales de `krack-test-client.py`: `--replay-broadcast`, `--group`, `--tptk`, `--tptk-rand`, `--gtkinit`, `--debug`. Dos exclusiones mutuas. El código avisa de que `--group --gtkinit` es poco fiable y de que **una clave de todo ceros invalida la prueba del group key handshake**. Requiere `disable-hwcrypto.sh`.
- **Letras de banda de `hcxdumptool`**: `a`=2,4 GHz, `b`=5 GHz, **`c`=6 GHz**, `d`=60 GHz, `e`=902 MHz; `c`/`d`/`e` sólo con **kernel ≥ 5.10**. Por defecto `-c 1a,6a,11a`, lo que explica capturas "vacías" contra despliegues modernos.
- **`kismet --override wardrive` es el modo equivocado para rastrear**: pone `dot11.ap_only_survey=true`, `dot11.keep_ietags=false` (mata la huella de IE), `dot11.fingerprint.enabled=false`, `dot11.keep_eapol=false` y `filter_mgmt,true`. Sirve para contar redes, no para seguir dispositivos.
- Esquema completo de `devices` en KismetDB, de `kis_databaselogfile.cc`: incluye `avg_lat`/`avg_lon`, el rectángulo `min_lat`…`max_lon`, `bytes_data`, `phyname`, `device BLOB` y `UNIQUE(phyname, devmac)`. Tipos exactos (`Wi-Fi AP`, `Wi-Fi Client`, …), de `phy_80211.cc`.
- Flags de `iw set monitor`: `none`, `fcsfail`, `plcpfail`, `control`, `otherbss`, `cook`, `active`, `skiptx`.
- `Duration/ID`: el límite de 32 767 µs se **deriva** de que los bits 0-14 dan la duración cuando el bit 15 es 0 (con el bit 15 a 1 el campo es un AID).
