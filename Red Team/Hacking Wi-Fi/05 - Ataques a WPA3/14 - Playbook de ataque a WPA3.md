---
tags:
  - Wi-Fi/WPA3
  - Pentesting/Explotacion
  - Tipo/Playbook
Descripción: "El procedimiento de WPA3 - clasificar bien cuando el RSNE miente, buscar la opción de compatibilidad antes que la criptografía y qué se reporta cuando el control aguanta"
Fecha de actualización: 2027-01-02
Nota previa: "[[13 - Arsenal de ataque a WPA3]]"
Nota siguiente: ""
Area: "[[WPA3.base|WPA3]]"
---

WPA3 invierte el oficio. Contra WPA2 se captura material y se trabaja en casa; aquí **no hay nada que llevarse**, así que todo el valor está en clasificar bien y en encontrar la opción de compatibilidad que el despliegue dejó abierta. El procedimiento de engagement completo está en el [[00 - El engagement Wi-Fi corporativo|playbook corporativo]]; aquí se resuelve un BSSID que anuncia SAE u OWE.

> [!important]+ Las tres reglas
> **1 · El RSNE puede estar mintiendo.** Desde `hostapd` 2.12 (agosto de 2026) existe el RSN Overriding: un AP WPA3 se anuncia como WPA2-Personal a propósito y pone la verdad en elementos *vendor-specific*. <mark style="background: #FF5582A6;">Clasificar por la columna `AUTH` de `airodump-ng` en 2026 produce informes equivocados en la dirección más vergonzosa posible</mark>: decir que una red bien configurada está mal configurada.
>
> **2 · No hay oráculo offline, así que todo ocurre delante del AP.** La evasión deja de ser sigilo y pasa a ser **ritmo**: los umbrales del WIDS son de tasa, no de presencia. Y rotar la MAC, que en WPA2 es un reflejo inofensivo, aquí hace el ataque *más* visible — la MAC entra en la derivación del PWE, así que cada dirección nueva obliga al AP a rehacer trabajo, que es exactamente la firma del DoS.
>
> **3 · El hallazgo casi nunca es criptográfico.** Es `transition_disable=0`, es `sae_pwe=0`, es un BSS abierto gemelo emitiendo al lado del OWE, es la misma SSID en 2,4 GHz sin SAE. Se audita configuración, no curvas.

```mermaid
flowchart TD
    B["Beacon: RSNE (48) + RSNXE (244)<br/>+ vendor 221 OUI 50-6F-9A"] --> O{"¿Override<br/>0x29 / 0x2b?"}
    O -->|Sí| OV["El RSNE es un disfraz:<br/>leer el override y reclasificar"]
    O -->|No| AKM{AKM}
    OV --> AKM

    AKM -->|":2 y :8 juntos"| T["Modo transición<br/>→ ofrecer SOLO PSK"]
    AKM -->|":8 / :24 solos"| H{"¿RSNXE bit 5<br/>H2E?"}
    AKM -->|":18 OWE"| W{"¿Elemento WFA<br/>OWE Transition?"}
    AKM -->|":5 / :12 / :13"| E["Enterprise:<br/>el procedimiento es el de WPA2"]

    T --> HS["M1+M2 · message pair *00<br/>→ hashcat -m 22000"]
    H -->|"No, o status_code 0"| HNP["PWE por HnP:<br/>canal lateral documentable"]
    H -->|"Sí"| PK{"¿RSNXE bit 6<br/>SAE-PK?"}
    PK -->|Sí| CLAVE{"¿Conoces<br/>la contraseña?"}
    PK -->|No| CLAVE
    CLAVE -->|"Sí (red pública)"| ET["Evil twin SAE legítimo<br/>→ MITM completo"]
    CLAVE -->|No| BANDA["Geometría: caer a 2,4 GHz<br/>· lista corta online · documentar"]
    ET -->|"SAE-PK activo"| MUERTO["El evil twin muere:<br/>sin la clave privada no firma"]

    W -->|Sí| GEM["Localizar el BSS abierto gemelo<br/>→ escuchar, sin atacar nada"]
    W -->|No| OMIT["AP abierto con el mismo SSID,<br/>SIN el elemento → el cliente no sabe"]
    GEM --> R[Triaje y reporte]
    OMIT --> R
    HS --> R
    HNP --> R
    BANDA --> R
    MUERTO --> R
    E --> R
```

# Señales

| Lo que ves | Lo que significa | Qué haces |
| - | - | - |
| `wlan.tag.oui == 0x506f9a` con tipo `0x29` o `0x2b` | **RSN Overriding**: el RSNE del beacon no describe la red | Reclasificar leyendo el override, antes de escribir una línea de informe |
| Tipo `0x2a` | RSNE Override 2 | Wi-Fi 7 con MLO: AKM `SAE-EXT-KEY` |
| Tipo `0x2c` en un Association Request | RSN Selection: la STA declara qué juego eligió | Revela si los clientes están usando el camino fuerte o el disfraz |
| Falta el RSNXE por completo en una red SAE | `rsn_override_omit_rsnxe=1` | No concluyas «no soporta H2E»: lee el **RSNXE Override** |
| `wlan.fixed.auth.alg == 3` | SAE en uso | La firma más barata de «aquí hay WPA3 de verdad» |
| `status_code == 0` en el Commit de un AP que anuncia H2E | Esa asociación derivó el PWE **por hunting-and-pecking** | <mark style="background: #FF5582A6;">`sae_pwe=2`: el AP soporta H2E y sigue habiendo clientes medibles</mark> |
| `status_code == 126` | H2E usado de verdad en esa asociación | Sin canal lateral y con Rejected Groups activo |
| `status_code == 127` | SAE-PK en uso | El evil twin con contraseña conocida está muerto |
| `status_code == 76` | El AP pide anti-clogging token | La fuerza bruta online acaba de encarecerse una ida y vuelta por intento |
| `status_code == 77` desde el BSSID legítimo, con un grupo que ese AP sí soporta | Un **suplantador** haciendo downgrade de grupo | Si no eres tú, hay otro operador en el aire — o el cliente tiene un incidente |
| `status_code == 123` | Identificador de contraseña desconocido | Hasta hostapd 2.11 esto tiraba a un cliente concreto |
| Elemento `rejected_groups` presente | H2E activo y la sal del keyseed protegida | El downgrade de grupo se detecta solo |
| Sin `rejected_groups` en ningún Commit | `sae_pwe=0` | **Ni canal lateral cerrado ni detección de downgrade de grupo**: las dos vías con la misma palanca |
| `SAE: counter = NNN` en un log con `-dd` | El número de vueltas del bucle HnP | Es la fuga de Dragonblood, visible en laboratorio propio |
| `SAE: Confirm mismatch` | Contraseña incorrecta | Es el oráculo de la fuerza bruta online, y la evidencia que el AP ya está generando |
| `SAE: Tried to use EXT-KEY AKM without H2E` | AKM `:24` sin H2E | hostapd lo rechaza: no insistas por ahí |
| `AP-STA-POSSIBLE-PSK-MISMATCH` en tu AP falso | El cliente completó M2 con **su** PSK | El downgrade funcionó: tienes material |
| `*00` como *message pair* del `hc22000` | M1+M2 marcado `challenge` | <mark style="background: #FFB86CA6;">Prueba lo que el cliente cree, no lo que la red acepta</mark>: verifícalo asociándote |
| La STA no se asocia a tu AP SAE y `hostapd` no registra nada | Falta `ieee80211w=2` | El cliente descarta el AP **antes** de enviar el Commit: no hay error porque no hubo intercambio |
| `wlan.ext_tag.owe_dh_parameter.group` = 20 o 21 | OWE con curva fuerte | Comprueba `owe_ptk_workaround`: con `1`, el PTK cae a SHA-256 y la ventaja desaparece |
| `wlan.wfa.ie.owe.bssid` con un BSSID | **Las coordenadas del gemelo** | Ese BSS va en claro: el objetivo es ése, no el OWE |
| `OWE: PMKID - hexdump` en tu log | Identificador del cliente que se asoció a tu AP | Es la evidencia por cliente que va al informe, no una captura de pantalla |
| `OWE: Using PMKSA caching` | El cliente volvió sin rehacer el DH | Picó más de una vez — y el PMKID rastrea visitas aunque rote la MAC |
| `MFPR=0` en un BSSID con AKM `:18` o `:8` | PMF relajado donde el estándar lo exige | Hallazgo de configuración por sí mismo, antes que una oportunidad |
| `MFPR=0` en modo transición | <mark style="background: #8000E1A6;">No es un fallo: es lo que lo hace posible</mark> | El hallazgo es «existe modo transición», no «PMF no obligatorio» |
| `mac80211_hwsim` en la salida de `airmon-ng` | Estás midiendo sobre radios virtuales | **Ninguna cifra de rendimiento de ahí vale** para un engagement |
| `sae_anti_clogging_threshold` en un `hostapd.conf` del cliente | Directiva deprecada en 2.12 | Esa línea ya no se interpreta: el umbral real es el de serie |
| `sae_accept_h2e_without_use=1` | Desactivaron la detección de downgrade de PWE | El propio comentario de hostapd dice que *"weakens SAE downgrade protection"* |
| Mismo SSID en 6 GHz, 5 GHz y 2,4 GHz, con distinto AKM | La política de seguridad no es uniforme | La banda baja es el objetivo: el cliente elige por señal, no por seguridad |

> [!danger]+ Control antes de transmitir
> - **El reconocimiento de WPA3 es pasivo entero** salvo la sonda de grupos. No hay motivo para transmitir en la fase 0.
> - **El DoS está fuera de alcance por defecto.** `dragondrain`, el módulo de fuzzing de `WPAxFuzz` y los dos plugins de `airgeddon` no se lanzan sin autorización escrita y ventana acordada: afectan a todos los clientes del BSSID, y el fuzzing puede dejar el AP en un estado del que solo se sale reiniciándolo. Eso es un incidente, no un hallazgo.
> - **El collider es un DoS con un portal encima.** Degrada el servicio de toda la celda y depende de que el usuario elija otra red a mano. Llámalo por su nombre en el informe.
> - **`dragontime` no es un detector.** Su propio README dice que fue creado *"to carry out attacks, not to detect whether an implementation is vulnerable"*, exige una Atheros con `ath_masker` fuera del árbol y devuelve medidas crudas que hay que analizar a mano. En una ventana corta se documenta la condición, no se mide.
> - **`git clone` de `hostapd-mana` te da la 2.10.** `master` declara `VERSION_STR "2.10"`; hace falta `git checkout 2.12` o no hay 6 GHz ni 802.11be. Es un error silencioso: compila, arranca, y luego los clientes de 6 GHz no conectan sin que nada lo explique.
> - **Suplantar la MAC de un cliente legítimo es contraproducente.** El cliente real empieza a fallar, alguien llama al soporte y el engagement se quema.

# 0 · Clasificar bien, que es la mitad del trabajo

Tres elementos, y `airodump-ng` solo interpreta el primero a medias:

```shell-session
$ sudo hcxdumptool -i wlan0 -c 1a,6a,11a,36b,100b,37c -w recon.pcapng --bpf=alcance.bpf

# AKM, PMF y capacidades extendidas
$ tshark -r recon.pcapng -Y 'wlan.fc.type_subtype == 8' -T fields \
    -e wlan.bssid -e wlan.ssid -e wlan.rsn.akms.type \
    -e wlan.rsnx.sae_hash_to_element -e wlan.rsnx.sae_pk \
    -e wlan.rsn.capabilities.mfpr | sort -u

# ¿El RSNE está mintiendo?
$ tshark -r recon.pcapng -Y 'wlan.tag.number == 221 && wlan.tag.oui == 0x506f9a' \
    -T fields -e wlan.bssid -e wlan.tag.vendor.oui.type | sort -u
```

El filtro de modo transición tiene un idiotismo que conviene conocer: `wlan.rsn.akms.type == 2 && wlan.rsn.akms.type == 8` **funciona** porque el campo es multivalor y en el lenguaje de Wireshark basta con que *alguna* ocurrencia valga 2 y *alguna* valga 8. No es una contradicción: es la forma idiomática de decir «esta trama anuncia ambos».

Y hay cuatro cosas que no se averiguan en pasivo, con su coste:

| Dato | Cómo se obtiene | Coste |
| - | - | - |
| Grupos que acepta el AP | Enviar un `Commit` con grupo 22/23/24 y leer el `status_code` | Transmisión; no existe herramienta que lo recorra |
| Umbral de anti-clogging | Observar cuándo empieza a pedir token | Transmisión sostenida |
| Si se envía `transition_disable` | Va **cifrado**, en el EAPOL del 4-way | Solo desde un cliente ya autenticado |
| Grupo DH de OWE | Ver al menos una asociación real | Paciencia: no se anuncia en el beacon |

<mark style="background: #FFB86CA6;">El tercero importa para el informe</mark>: no se puede afirmar «no usan `transition_disable`» desde una captura pasiva. Lo que sí se puede afirmar es que *el downgrade funcionó contra el cliente X*, que implica lo mismo y es un hecho observado.

# 1 · Rama transición — la que más rinde, y no es criptográfica

El AP anuncia PSK y SAE con la misma contraseña detrás. No hay que romper SAE ni ponerse en medio de nada: **basta con ofrecer la opción peor**.

```config
interface=wlan1
ssid=CORP-WIFI
channel=1
wpa=2
wpa_key_mgmt=WPA-PSK
rsn_pairwise=CCMP
auth_algs=1
wpa_passphrase=cualquiercosa
```

`wpa` es un **mapa de bits**, no un número de versión: `1` = WPA original, `2` = RSN, `3` = ambos. WPA3 no es `wpa=3`, es `wpa=2` + `wpa_key_mgmt=SAE` + `ieee80211w=2`. Y la passphrase del AP falso es irrelevante a propósito: que **no** coincida es justo lo que produce el aviso de éxito, porque el AP falso solo necesita llegar hasta M2.

```shell-session
$ sudo macchanger -m 9C:9A:03:39:BD:7A wlan1
$ sudo hcxdumptool -i wlan0 -c 1a --bpf=alcance.bpf -w medio.pcapng &
$ sudo hostapd hostapd.conf        # esperar AP-STA-POSSIBLE-PSK-MISMATCH
$ hcxpcapngtool -o hash.hc22000 medio.pcapng
```

El resultado lleva `*00`: es un `challenge`, y solo M3 confirmaría que el AP legítimo comparte ese PMK — cosa que un AP falso jamás puede emitir. Si el usuario tenía la red mal guardada, se craquea una passphrase que la red real rechaza.

## El downgrade de banda, que no necesita ningún ataque

WPA3 es obligatorio en 6 GHz, pero la misma red suele existir en 5 y en 2,4, donde no lo es. Un cliente tri-banda elige por calidad de señal, no por seguridad, así que **operar desde una distancia a la que 6 GHz no llegue** hace que el cliente caiga solo a la banda donde la red probablemente acepta PSK. <mark style="background: #8000E1A6;">No hace falta protocolo: basta con geometría</mark>. En el informe se traduce en una recomendación barata y concreta: misma política en todas las bandas del mismo SSID, o SSID distintos con expectativas distintas.

# 2 · Rama SAE puro — qué queda, con su precio

| Vía | Coste real | Cuándo |
| - | - | - |
| **Comprobar si está en modo compatibilidad** | Leer un elemento | <mark style="background: #FF5582A6;">Siempre primero</mark>: es gratis y cambia la clasificación |
| Canal lateral (HnP) | Atheros + `ath_masker` + análisis propio | Laboratorio; en engagement se documenta |
| Fuerza bruta online | 20 intentos/s contra un AP real | Solo con lista corta y dirigida |
| Evil twin con la contraseña conocida | Trivial | Redes públicas, de invitados, de hotel |
| Collider | DoS | Último recurso, pactado |

La aritmética de la fuerza bruta es la que corta la discusión. El README de `wacker` documenta **79,41 intentos/s**, pero sobre `mac80211_hwsim`: sin propagación, sin colisiones, sin reintentos y sin el coste real de que un SoC barato construya su `Commit`. Contra un AP real se está entre 5 y 20:

| Ritmo | `rockyou` completo | Con 4 interfaces |
| - | - | - |
| 79,4/s (laboratorio) | 50,2 h | 12,5 h |
| 20/s (AP real) | 8,3 días | 49,8 h |
| 5/s (con anti-clogging) | 33,2 días | 8,3 días |

<mark style="background: #8000E1A6;">No es un ataque de diccionario, es un ataque de lista corta</mark>: 50.000 candidatas dirigidas se agotan en ~42 minutos a 20/s; `rockyou` no se agota nunca dentro de una ventana de cinco días. `--freq` va en MHz, no en número de canal.

## El evil twin cuando sí se conoce la contraseña

Es la rama más infravalorada. SAE no autentica al AP más que por posesión de la contraseña, así que en una red cuya clave está en un cartel **cualquiera puede levantar un AP indistinguible del real**. WPA3 cifra contra terceros; no protege contra quien tiene la clave.

```config
wpa=2
wpa_key_mgmt=SAE
rsn_pairwise=CCMP
ieee80211w=2
sae_password=lacontrasenadelcartel
sae_pwe=2
```

Cuatro parámetros y tres trampas: `sae_password` (no `wpa_passphrase`, o `hostapd` cae al camino WPA2), `sae_pwe=2` (con `0`, un cliente que solo hable H2E no entra) y sobre todo `ieee80211w=2`. Olvidarlo mata el 90 % de los intentos, y en silencio.

Lo único que cierra esta vía es **SAE-PK**, el único mecanismo de WPA3-Personal que autentica al AP: la passphrase *es* una codificación de la huella de su clave pública, así que un gemelo que conozca la contraseña no tiene la privada y su firma no valida. Donde cede es en el presupuesto de bits — la parte que de verdad liga contraseña y clave es `19·λ/4 − 5`, es decir **52 bits con la passphrase mínima de 14 caracteres**, y crece 19 por cada grupo de cuatro que se añada. Si la red reparte una clave que no encaja en el patrón base32 de grupos de cuatro con `len % 5 == 4`, **no es SAE-PK** por mucho que el AP lo anuncie.

# 3 · Rama OWE — el objetivo es el BSS abierto

OWE es el único mecanismo de WPA3 contra el que el evil twin clásico funciona **sin ninguna adaptación**: no hay contraseña que no se sepa, ni certificado que validar, ni clave que firmar. El atacante es un extremo legítimo del Diffie-Hellman y descifra el tráfico porque es suyo.

Pero antes de montar nada, el elemento de transición:

```shell-session
$ tshark -r recon.pcapng -T fields -e wlan.bssid -e wlan.ssid \
    -e wlan.wfa.ie.owe.bssid -e wlan.wfa.ie.owe.ssid \
    -e wlan.wfa.ie.owe.channel_info -e wlan.wfa.ie.owe.band_info | sort -u
```

Si devuelve algo, hay un **BSS realmente abierto** emitiendo al lado, y su BSSID, SSID y canal vienen anunciados en claro en el beacon del visible. <mark style="background: #FFB8EBA6;">Un BSS OWE «oculto» no está oculto en ningún sentido operativo</mark>: el *cloaking* solo evita que aparezca en la lista de redes de un móvil. Localizado el par, el objetivo es el abierto, y escuchar ahí no requiere ningún ataque.

Contra un cliente que sí habla OWE, la vía limpia no es romper nada sino **quitar información**: levantar un AP abierto con el mismo SSID y **sin** el elemento de transición. El cliente no tiene forma de saber que existe una versión cifrada, no hay advertencia y el usuario ve la misma barra de señal. Por eso se usa `--auth open`, no `--auth owe-transition`: este último levantaría el par completo y los clientes con OWE se irían al cifrado, que es lo contrario del objetivo.

Para montar el AP OWE, `EAPHammer` es la vía corta —es su único soporte de WPA3— pero **la mitad de la configuración no está en la CLI**: la sección `[owe]` de `settings/core/hostapd.ini` declara literalmente que esos valores *"can only set using this file"*. Es la causa más habitual de «la opción no hace nada» con esa herramienta.

Y lo que se obtiene, para no prometer de más: **no se obtiene TLS**. Lo que recoge un AP hostil es el tráfico que ya iba en claro —HTTP residual, DNS, mDNS, descubrimiento SMB, telemetría de dispositivos— y los metadatos: SNI, resoluciones, patrones. Es mucho y basta para un informe; «credenciales de cualquier servicio» es falso.

# 4 · Rama Enterprise — el procedimiento es el de WPA2

WPA3-Enterprise no cambia EAP, no cambia RADIUS y no arregla el problema real. La variante básica es, en la práctica, **WPA2-Enterprise con PMF obligatorio**: la diferencia entre una y otra es un único bit, `MFPR`, y un informe que las distinga sin mirarlo está adivinando.

De los siete ataques del repertorio Enterprise, **cinco siguen funcionando sin un solo cambio** —evil twin, downgrade, relay, cosecha de identidades, spraying—; solo caen la deauth y el crackeo del 4-way, que ya era inútil. El procedimiento entero está en [[15 - Playbook de ataque a WPA2]].

La excepción es el modo de 192 bits (`00-0F-AC:12`), y su efecto real no es la criptografía sino el **inventario**: al restringir los métodos EAP al perfil CNSA cierra el downgrade por construcción y fuerza EAP-TLS con certificados P-384. Entonces el ataque cambia de sitio: deja de ser la radio y pasa a ser el certificado de cliente, con ADCS detrás. <mark style="background: #FF5582A6;">Pasar a 192 bits sin endurecer la PKI mueve el problema, no lo resuelve</mark>.

# 5 · Mantenerse por debajo del umbral

Atacar WPA3 es **más ruidoso** que atacar WPA2, y por diseño. Lo que funciona:

| Técnica | ¿Sirve? | Por qué |
| - | - | - |
| Bajar el ritmo | **Sí** | Los umbrales son de tasa: 3 intentos/minuto no llegan a ninguno |
| Canal no muestreado | Sí | Un sensor con una radio deja ventanas ciegas la mayor parte del tiempo |
| Atacar desde 2,4 GHz | Sí | Menos sensores, y es donde vive el modo transición |
| No transmitir | Trivialmente | El reconocimiento es pasivo entero salvo la sonda de grupos |
| Rotar la MAC | **No** | El AP cuenta fallos globales, y con HnP cada MAC nueva le cuesta un bucle: parece un ataque de agotamiento |
| Suplantar a un cliente legítimo | Contraproducente | El cliente real falla y alguien llama al soporte |

Y el hueco de detección que conviene conocer porque es material directo para el informe: **tres firmas de WPA3 no existen como regla de serie en ningún producto** —`Confirm mismatch` agregados por MAC, `status_code = 77` emitido por un BSSID propio, y un BSS abierto cuyo SSID coincida con el de una red OWE propia—, y las tres se construyen sobre eventos que el AP ya emite.

# 6 · Triaje y reporte

| Lo demostrado | Cómo se escribe |
| - | - |
| Downgrade de transición | El hallazgo es **`transition_disable` sin configurar**, no el downgrade en sí |
| `sae_pwe=0` o clientes con `status_code = 0` | «El AP deriva el PWE por hunting-and-pecking, expuesto al canal lateral de CVE-2019-9494; la corrección es `sae_pwe=1`». No «WPA3 es vulnerable a Dragonblood» |
| BSS abierto gemelo de una red OWE | Alta, con el elemento WFA capturado **y** tráfico en claro de ese BSS |
| Clientes capaces de OWE conectados al abierto | <mark style="background: #ADCCFFA6;">El argumento que cierra la recomendación</mark>: el modo transición ya no sirve para nada y se puede retirar sin romper a nadie |
| Misma SSID con distinto AKM por banda | Política de seguridad no uniforme; se arregla en el controlador, no en los clientes |
| Chipset con CVE de DoS conocido | Chipset identificado + CVE + versión de firmware + referencia pública. **Sin lanzarlo** |
| SAE puro que aguantó | **El control funcionó**: dilo, y acota a las preguntas de configuración que sí dan hallazgo |

Y la asignación de CVE, porque se cita mal en todas partes: **`CVE-2019-9494` cubre los dos canales laterales de WPA3**, el de caché y el de tiempo; `9495` es de **EAP-pwd**, no de SAE. El downgrade de modo transición **no tiene CVE**: tiene `VU#871675`, compartido con el downgrade de grupo y el DoS.

El control que de verdad hace inviable la fuerza bruta online no es criptográfico: es la **detección**. Un AP que no alerta tras diez mil intentos fallidos regala tiempo ilimitado, y esa frase, con la cifra medida durante la prueba al lado, es el hallazgo más accionable que sale de un engagement WPA3.

## Límites de alcance

- El DoS y el fuzzing afectan a **todos** los clientes del BSSID. En un hospital, una planta o un almacén automatizado hay dispositivos críticos sobre Wi-Fi.
- El collider degrada la celda entera, no al objetivo, y un AP con firmware anterior a agosto de 2026 puede caer con dos tramas forjadas por el vector del identificador de contraseña.
- Un evil twin OWE en una red de invitados intercepta tráfico de **terceros que no son el cliente**: visitas, proveedores, clientes finales. Acotar a dispositivos propios o trabajar con consentimiento explícito.
- La contención automática de APs no autorizados sigue siendo una emisión hostil contra una red ajena, fracase o no por PMF. Contención manual previa validación.
- Las ondas no respetan el perímetro: sin `--bpf`, una captura en un edificio compartido es una interceptación de redes de terceros.

# Criterio de abandono

1. SAE puro con H2E confirmado (`status_code = 126` en todas las asociaciones), `MFPR=1`, sin modo transición y sin elementos de override. No hay vía técnica: pasa a documentar configuración.
2. SAE-PK activo y la contraseña no es pública. El evil twin está cerrado por construcción y la precomputación excede cualquier ventana razonable salvo con passphrase de 14 caracteres publicada hace mucho.
3. El canal lateral requiere `dragontime`, no hay una Atheros con `ath_masker` en el maletín y no hay laboratorio con el mismo modelo de AP. Se documenta la condición desde el RSNXE y el `status_code`; medirla queda fuera.
4. La fuerza bruta online llevaría más que la ventana del engagement con el ritmo real medido contra ese AP (no el del README). Cierra con la cifra medida, que es en sí misma un entregable.
5. La red está en modo compatibilidad pero el RSNE de respaldo **no** acepta PSK real: el disfraz es inocuo y no hay downgrade. Repórtalo como configuración correcta.
6. OWE sin elemento de transición, `MFPR=1` y sin clientes que se asocien en la ventana. Sin tráfico que interceptar no hay demostración.
7. El DoS es la única vía que queda y no está autorizado por escrito con ventana. No es abandono: es un hallazgo documentado sin ejecutar.
8. Toda la superficie que queda es Enterprise y el sub-tema correspondiente ya se agotó. Cierra aquí y remite al procedimiento de WPA2, sin duplicar el trabajo.

> [!info]+ El sub-tema completo
> **Clasificar** · [[00 - Superficie de ataque de WPA3]] · [[01 - Reconocimiento de una red WPA3]] · [[02 - El intercambio SAE, trama a trama]] · [[04 - RSN Overriding y el modo compatibilidad]]
> **SAE** · [[03 - Dragonblood - canales laterales y downgrade de grupo]] · [[05 - Evil twin contra SAE y el collider]] · [[06 - SAE-PK y la red pública con contraseña conocida]] · [[07 - Denegación de servicio contra SAE]]
> **OWE** · [[08 - OWE - la arquitectura de Enhanced Open]] · [[09 - Reconocimiento y suplantación de OWE]] · [[10 - OWE en modo transición - el BSSID oculto]]
> **Enterprise y las dos caras del oficio** · [[11 - WPA3-Enterprise y el modo de 192 bits]] · [[12 - Detección y evasión de ataques a WPA3]] · [[13 - Arsenal de ataque a WPA3]]
> **Transversales** · [[15 - Playbook de ataque a WPA2|Playbook de WPA2]] · [[05 - WPA3 en modo transición y downgrade|El downgrade, paso a paso]] · [[06 - WPA3-SAE - fuerza bruta online y sus límites|La aritmética de la fuerza bruta]] · [[00 - Por qué WPA3 no arregla la capa de trama|La capa de trama]] · [[02 - Alertas y uso como WIDS|Alertas de Kismet]] · [[02 - El formato 22000 y los message pairs|El formato 22000]]
