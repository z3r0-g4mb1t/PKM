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
