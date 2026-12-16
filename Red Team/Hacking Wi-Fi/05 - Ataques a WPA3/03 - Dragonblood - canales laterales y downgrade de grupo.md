---
tags:
  - Wi-Fi/WPA3
  - Pentesting/Explotacion
Descripción: "Las cinco vías de Dragonblood con su CVE real, por qué el canal lateral convierte SAE en atacable offline y qué queda vivo en 2026 con sae_pwe=0 todavía por defecto"
Fecha de actualización: 2026-12-16
Nota previa: "[[02 - El intercambio SAE, trama a trama]]"
Nota siguiente: "[[04 - RSN Overriding y el modo compatibilidad]]"
Area: "[[WPA3.base|WPA3]]"
---

*Dragonblood* es el nombre que Mathy Vanhoef y Eyal Ronen dieron en 2019 a un conjunto de fallos de WPA3 y de EAP-pwd. <mark style="background: #ADCCFFA6;">Lo relevante no es que rompiesen SAE, sino que encontraron la forma de **devolverle a WPA3 el oráculo offline que su diseño eliminaba**</mark>: con suficientes medidas de tiempo, la contraseña vuelve a ser atacable con un diccionario y una GPU.

# El reparto real de CVE

El material divulgativo mezcla los CVE de WPA3 con los de EAP-pwd, que son fallos distintos en un protocolo distinto. El reparto literal del sitio de los autores:

| Afecta a | Identificador | Fallo |
| -------- | ------------- | ----- |
| **WPA3-SAE** | `CVE-2019-9494` | Canal lateral **por caché** contra el handshake Dragonfly |
| **WPA3-SAE** | `CVE-2019-9494` | Canal lateral **por tiempo** contra el handshake Dragonfly |
| **WPA3-SAE** | `CVE-2019-13377` | Canal lateral por tiempo **con curvas Brainpool** |
| **WPA3-SAE** | `VU#871675` | Downgrade de modo transición → diccionario |
| **WPA3-SAE** | `VU#871675` | Downgrade de **grupo criptográfico** |
| **WPA3-SAE** | `VU#871675` | Consumo de recursos (DoS) |
| EAP-pwd | `CVE-2019-9495` | Canal lateral por caché en hostapd/wpa_supplicant |
| EAP-pwd | `CVE-2019-9497` | Ataque de reflexión |
| EAP-pwd | `CVE-2019-9498` / `9499` | Curva inválida (servidor / cliente) |
| EAP-pwd | `CVE-2019-11234` / `11235` | Lo mismo contra FreeRADIUS |

> [!warning]+ Dos erratas que se repiten en todas partes
> La primera: <mark style="background: #FF5582A6;">`CVE-2019-9494` cubre **los dos** canales laterales de WPA3</mark>, el de caché y el de tiempo. Los autores asignan un único CVE a ambos, así que citar "9494 para caché y 9495 para tiempo" es incorrecto — **9495 es de EAP-pwd**. La segunda: el downgrade de modo transición **no tiene CVE**, tiene un número de CERT (`VU#871675`) compartido con el downgrade de grupo y el DoS. Los autores lo dicen explícitamente: no todos los productos vulnerables recibieron CVE.

# El canal lateral, en concreto

El fallo está en el bucle de *hunting-and-pecking* que deriva el `PWE` (ver [[02 - El intercambio SAE, trama a trama]]):

```text
para counter = 1, 2, 3, ...:
    pwd-seed  = HMAC-SHA256(MAX(a1,a2) ‖ MIN(a1,a2), password ‖ counter)
    si pwd-seed sirve: salir
```

<mark style="background: #FFB86CA6;">El número de vueltas es una función de la contraseña y de las dos MAC</mark>. Como las MAC las elige el atacante (basta cambiar la propia), se puede obtener el número de iteraciones para muchos pares de direcciones distintos con la misma contraseña. Cada medida descarta candidatas:

```mermaid
graph LR
    A["Atacante fija MAC_1"] --> B["Mide tiempo del Commit del AP"]
    B --> C["Deduce nº de iteraciones"]
    C --> D["Repite con MAC_2, MAC_3, ..."]
    D --> E["Filtra el diccionario offline:<br/>¿qué contraseñas producen<br/>esa secuencia de iteraciones?"]
    E --> F["Contraseña recuperada<br/>sin volver a tocar el AP"]
```

La fuga por caché es la misma idea desde dentro del dispositivo: un proceso sin privilegios en el mismo host observa qué entradas de tabla toca la derivación y deduce la iteración. Es relevante en un móvil con una app maliciosa, no en un ataque desde el aire.

## Lo que lo mantiene vivo en 2026

La contramedida es **hash-to-element**, que no tiene bucle. `hostapd` la controla con `sae_pwe`, y su documentación es tajante sobre el valor de serie:

```text
# SAE mechanism for PWE derivation
# 0 = hunting-and-pecking loop only (default without password identifier)
# 1 = hash-to-element only (default with password identifier)
# 2 = both hunting-and-pecking loop and hash-to-element enabled
# Note: The default value is likely to change from 0 to 2 once the new
# hash-to-element mechanism has received more interoperability testing.
#sae_pwe=0
```

<mark style="background: #FF5582A6;">Siete años después de la publicación, el valor por defecto sigue siendo el vulnerable</mark>, y el propio comentario del proyecto sigue diciendo que *"es probable"* que cambie. Esto no es un descuido de `hostapd`: H2E rompe la compatibilidad con clientes antiguos, y el proyecto prioriza que la red funcione.

Comprobar `sae_pwe` es, por tanto, **la pregunta de auditoría que más rinde contra un despliegue WPA3**. Y hay un matiz que casi nadie señala: con `sae_pwe=2` el AP acepta ambos, así que basta con que *un* cliente no use H2E para que ese cliente siga siendo medible. Cómo se comprueba en una captura está en el callout del `status_code` de [[02 - El intercambio SAE, trama a trama]].

# El downgrade de grupo

La segunda vía no toca la criptografía sino la negociación. Los grupos que SAE puede usar son los de la registro IPsec de IANA, y no todos valen lo mismo:

| Grupo | Curva / campo | Estado |
| ----- | ------------- | ------ |
| 19 | NIST P-256 | **Obligatorio.** Único habilitado si no se configura `sae_groups` |
| 20, 21 | NIST P-384, P-521 | Opcionales, más fuertes |
| 1, 2, 5 | MODP 768/1024/1536 | <mark style="background: #FF5582A6;">Desaconsejados</mark> por el propio `hostapd` (RFC 8247) |
| 22, 23, 24 | MODP con subgrupo pequeño | Desaconsejados; aquí vivía el downgrade |
| 27–30 | Brainpool | `CVE-2019-13377`: fuga de tiempo propia |

El ataque consistía en que el atacante, suplantando al AP, respondía `status_code = 77` (*finite cyclic group not supported*) hasta empujar a la STA al grupo más débil que ambos admitiesen, y luego atacaba ese grupo.

> [!success]+ Cómo lo cerró el estándar, y por qué sólo con H2E
> La contramedida es el elemento **Rejected Groups**: la STA declara en su `Commit` qué grupos le han rechazado, y esa lista **entra como sal en la derivación del `keyseed`**. El AP legítimo, que nunca rechazó nada, deriva otra sal, otro `keyseed` y otro `Confirm`; la verificación falla y la manipulación se detecta sola.
>
> <mark style="background: #8000E1A6;">El detalle crítico es que el elemento Rejected Groups **sólo se envía cuando se usa H2E**</mark>. Con `sae_pwe=0` no hay lista, no hay sal, y por tanto **no hay detección del downgrade de grupo**. Las dos vías de Dragonblood se cierran con la misma palanca, y se dejan abiertas con la misma.

```shell-session
# ¿Alguien está rechazando grupos en esta captura?
$ tshark -r captura.pcapng -Y 'wlan.ext_tag.rejected_groups.group' \
      -T fields -e wlan.sa -e wlan.ext_tag.rejected_groups.group

# ¿Alguien responde 77 a un Commit?
$ tshark -r captura.pcapng -Y 'wlan.fixed.auth.alg == 3 && wlan.fixed.status_code == 77' \
      -T fields -e wlan.sa -e wlan.da -e wlan.fixed.finite_cyclic_group
```

El segundo comando es el **detector del ataque**: un `77` desde el BSSID legítimo con un grupo que el AP sí soporta es un suplantador.

# Qué hacer con esto en un engagement

La herramienta existe: `dragontime`, del repositorio [`vanhoefm/dragondrain-and-time`](https://github.com/vanhoefm/dragondrain-and-time), es la PoC de los propios autores.

```shell-session
$ ./dragontime -d wlan0 -c 1 -a 11:22:33:44:55:66 -g 27 -i 250 -t 750 -o medidas.txt
```

`-g 27` selecciona una curva Brainpool, `-i` espera 250 ms tras cada respuesta y `-t` retransmite si no llega nada en 750 ms. Pero su propio README pone dos límites duros:

| Límite | Consecuencia |
| ------ | ------------ |
| *"created to carry out attacks, not to detect whether an implementation is vulnerable"* | No sirve como comprobación de auditoría |
| Exige tarjeta **Atheros** con el módulo `ath_masker` | No funciona con el hardware habitual de un maletín de pentest |
| La salida son medidas crudas: *"can be processed by plotting them or performing statistical analysis"* | El análisis es trabajo propio, no automático |

<mark style="background: #FFB8EBA6;">Por eso, en un engagement con ventana corta, lo que se hace es documentar la condición, no medirla</mark>:

| Comprobación | Evidencia | Hallazgo |
| ------------ | --------- | -------- |
| RSNXE sin bit H2E | Captura de beacon | El AP no soporta H2E: canal lateral explotable por diseño |
| Asociaciones con `status_code = 0` | Captura de `Auth` | Hay clientes derivando por HnP aunque el AP soporte H2E |
| `sae_groups` incluye 22/23/24 | Prueba activa con un `Commit` | Grupos desaconsejados habilitados |
| Sin elemento Rejected Groups | Captura de `Commit` | Sin protección contra downgrade de grupo |

Un informe que diga *"el AP deriva el PWE con hunting-and-pecking, lo que lo expone al canal lateral de CVE-2019-9494; la corrección es `sae_pwe=1`"* es accionable. Uno que diga *"WPA3 es vulnerable a Dragonblood"* no lo es.

# Lo que se publicó después

| Trabajo | Fecha | Qué aporta |
| ------- | ----- | ---------- |
| [*Dragonblood*](https://wpa3.mathyvanhoef.com/) (Vanhoef, Ronen) | 2019, IEEE S&P 2020 | Las cinco vías de esta nota |
| [Análisis de SAE-PK](https://papers.mathyvanhoef.com/acns2024.pdf) (ACNS 2024) | 2024 | Precomputación contra passphrases SAE-PK cortas → [[06 - SAE-PK y la red pública con contraseña conocida]] |
| [*What a Mesh*](https://arxiv.org/abs/2603.23352) (Metere, Lilli, Arnaboldi, Riccobene) | 24 mar 2026 | Verificación formal de SAE en ProVerif y ASMETA; sus hallazgos produjeron *"several official revisions of the standard"* |

> [!info]+ Fuentes de esta nota
> Uso y límites de `dragontime`, de su [README](https://github.com/vanhoefm/dragondrain-and-time), que lo describe como *"experimental"* y creado *"to carry out attacks, not to detect"*. Asignación de CVE y de `VU#871675` tomada del sitio de los autores, [wpa3.mathyvanhoef.com](https://wpa3.mathyvanhoef.com/), que es la fuente primaria y la única que reparte correctamente los identificadores entre WPA3 y EAP-pwd. El bloque de `sae_pwe` está citado literalmente de [`hostapd/hostapd.conf`](https://github.com/sensepost/hostapd-mana/blob/2.12/hostapd/hostapd.conf) de hostap 2.12, igual que la advertencia sobre los grupos 1, 2, 5, 22, 23 y 24 y el hecho de que sin `sae_groups` sólo se habilita el 19. La sal del `keyseed` y su dependencia de las listas de grupos rechazados, de `sae_derive_keys()` en [`src/common/sae.c`](https://github.com/sensepost/hostapd-mana/blob/2.12/src/common/sae.c). `WLAN_STATUS_FINITE_CYCLIC_GROUP_NOT_SUPPORTED = 77` de `src/common/ieee802_11_defs.h`. El paper de verificación formal, de su página en arXiv (v1, 24 de marzo de 2026); no describe un ataque concreto, sino correcciones al estándar.
