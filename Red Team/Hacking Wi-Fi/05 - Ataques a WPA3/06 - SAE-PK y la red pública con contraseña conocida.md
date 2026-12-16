---
tags:
  - Wi-Fi/WPA3
  - Wi-Fi/Evil-Twin
  - Pentesting/Explotacion
Descripción: "El único mecanismo de WPA3 que autentica al AP: cómo se codifica la clave pública en la propia contraseña, qué presupuesto de bits tiene cada longitud y dónde cede"
Fecha de actualización: 2026-12-16
Nota previa: "[[05 - Evil twin contra SAE y el collider]]"
Nota siguiente: "[[07 - Denegación de servicio contra SAE]]"
Area: "[[WPA3.base|WPA3]]"
---

SAE resuelve el crackeo offline pero deja intacto un problema más viejo: <mark style="background: #ADCCFFA6;">en una red cuya contraseña conoce todo el mundo, cualquiera que la sepa puede montar un AP indistinguible del legítimo</mark>. Una cafetería, un hotel, un aeropuerto de pago, una red de invitados con la clave en un cartel: WPA3 cifra el tráfico contra terceros y no hace absolutamente nada contra el que tiene la clave.

**SAE-PK** (*SAE Public Key*) es la respuesta, y es el único mecanismo de toda la familia WPA3-Personal que **autentica al AP**. Entender cómo lo hace es lo que permite saber cuándo deja de hacerlo.

# La idea: la contraseña *es* la huella

En SAE-PK el AP tiene un par de claves ECDSA, y la passphrase que se reparte a los usuarios **no es arbitraria: es una codificación de la huella de la clave pública**. El cliente, al leerla, ya sabe qué clave debe firmar el intercambio.

```mermaid
graph LR
    A["Par de claves del AP"] --> B["hash de la clave pública"]
    B --> C["Fingerprint:<br/>Sec octetos de ceros ‖ PasswordBase"]
    C --> D["Contraseña en base32:<br/>abcd-efgh-ijkl"]
    D --> E["El usuario la teclea"]
    E --> F["El cliente deriva la huella<br/>y exige esa firma"]
```

<mark style="background: #8000E1A6;">El AP ya no demuestra sólo que conoce la contraseña: demuestra que posee la clave privada correspondiente</mark>. Un evil twin que conozca la contraseña no tiene la clave privada, su firma no valida y el cliente rechaza la conexión.

# El formato de la contraseña, verificado

`hostapd` valida la passphrase en `sae_pk_valid_password()`, y las reglas son estrictas:

| Regla | Valor exacto |
| ----- | ------------ |
| Alfabeto | base32 en minúsculas: `abcdefghijklmnopqrstuvwxyz234567` |
| Estructura | Grupos de **4 caracteres separados por guiones** |
| Longitud | `len >= 14` **y** `len % 5 == 4` → 14, 19, 24, 29, 34… |
| Último carácter | Es un **dígito de control**, no entropía |
| Bit `Sec_1b` | El bit 4 del primer carácter de cada grupo debe coincidir en todos |

Una contraseña SAE-PK mínima es de la forma `fmck-d6ps-m2bk`: tres grupos, 14 caracteres. Si una red reparte una clave que no encaja en ese patrón, **no es SAE-PK** por mucho que el AP lo anuncie.

> [!important]+ Cómo reconocer SAE-PK en el aire
> Dos señales, ambas verificables en una captura pasiva:
> - **RSNXE bit 6** (`WLAN_RSNX_CAPAB_SAE_PK`): `wlan.rsnx.sae_pk == 1` en el beacon.
> - **`status_code = 127`** (`WLAN_STATUS_SAE_PK`) en el `Commit`, que indica que esa asociación concreta lo está usando.
>
> La primera dice que el AP lo soporta; la segunda, que se usa. <mark style="background: #FFB8EBA6;">La diferencia importa</mark>: un AP puede soportar SAE-PK y seguir aceptando SAE normal, en cuyo caso un cliente al que se le niegue SAE-PK puede caer a SAE y quedarse sin autenticación del AP. El bit `0x02` de `transition_disable` existe exactamente para cerrar esa puerta.

# El presupuesto de bits, que es donde cede

La seguridad de SAE-PK se reduce a cuántos bits de la huella están realmente atados a la contraseña. `hostapd` lo calcula así:

```text
lambda           = len - len/5                      (caracteres base32, sin guiones)
Sec              = 3 o 5                            (codificado en el bit alto del primer octeto)
fingerprint_bits = 8·Sec + 19·lambda/4 − 5
```

Aplicando la fórmula a las longitudes válidas:

| Longitud | λ | `Sec=3` | `Sec=5` |
| -------- | - | ------- | ------- |
| **14** (mínima) | 12 | **76 bits** | 92 bits |
| 19 | 16 | 95 bits | 111 bits |
| 24 | 20 | 114 bits | 130 bits |
| 29 | 24 | 133 bits | 149 bits |
| 34 | 28 | 152 bits | 168 bits |

Los `8·Sec` primeros bits son **octetos de ceros** que el AP legítimo tuvo que conseguir generando pares de claves hasta dar con uno cuyo hash empezara así: es una prueba de trabajo impuesta al dueño de la red, no entropía de la contraseña. <mark style="background: #FFB86CA6;">La parte que de verdad liga la contraseña a la clave es `19·λ/4 − 5`</mark>: **52 bits** con la contraseña mínima de 14 caracteres.

El ataque natural contra eso es la **precomputación**: generar pares de claves hasta encontrar uno cuya huella coincida con una contraseña corta ya publicada, y montar entonces un evil twin que firme válidamente. El trabajo total es el de encontrar una colisión sobre `fingerprint_bits`, y crece 19 bits por cada grupo de cuatro caracteres añadido.

> [!info]+ El análisis académico
> Vanhoef y coautores publicaron en [ACNS 2024](https://papers.mathyvanhoef.com/acns2024.pdf) un análisis de SAE-PK que documenta ataques de precomputación contra passphrases cortas, y en 2026 apareció en [ePrint 2026/348](https://eprint.iacr.org/2026/348) un análisis de seguridad demostrable de SAE y SAE-PK que reporta una debilidad de diseño frente a diccionario offline y propone correcciones mínimas. <mark style="background: #FF5582A6;">No he podido leer el texto de ninguno de los dos para extraer sus cifras concretas</mark>, así que las cifras de la tabla de arriba son las que se derivan de la fórmula de `hostapd`, no las de los papers. Conviene leerlos antes de afirmar un coste de ataque en un informe.

# Qué recomendar

| Medida | Efecto |
| ------ | ------ |
| **Usar SAE-PK en toda red con contraseña pública** | Es la única defensa real contra el evil twin en ese escenario |
| **Contraseña de 24 caracteres o más** (5 grupos) | 114 bits frente a los 76 de la mínima |
| `Sec=5` en vez de `Sec=3` | 16 bits más, a cambio de más coste al generar la clave |
| `transition_disable=0x02` | Prohíbe a los clientes ya autenticados volver a SAE sin PK |
| Rotar la clave si la contraseña se publicó mucho tiempo | La precomputación es un ataque que se paga una vez |

La segunda es la que más rinde y la que peor se aplica: <mark style="background: #FF5582A6;">una contraseña de 14 caracteres es la mínima que el estándar acepta, no la recomendada</mark>, y es exactamente la que generará cualquier interfaz que ofrezca "la más corta posible".

# Dónde no ayuda SAE-PK

| Escenario | ¿Protege? |
| --------- | --------- |
| Evil twin en red con contraseña pública | **Sí**, es su razón de ser |
| Red corporativa con PSK secreta | Marginal: el atacante no tiene la contraseña de todos modos |
| Modo transición WPA2/WPA3 | **No**: el downgrade a PSK esquiva SAE por completo |
| Fuerza bruta online de la contraseña | **No**: es ortogonal |
| DoS contra el intercambio SAE | **No**, y añade coste de firma al AP → [[07 - Denegación de servicio contra SAE]] |

La tercera fila es la importante y la más olvidada: **SAE-PK protege el intercambio SAE, y el downgrade de modo transición no pasa por SAE**. Una red con SAE-PK y modo transición activo sigue entregando un handshake WPA2 crackeable a quien ofrezca sólo PSK, y el usuario no ve ninguna advertencia. Detalle en [[05 - WPA3 en modo transición y downgrade]].

> [!info]+ Fuentes de esta nota
> Formato de la contraseña y reglas de validación leídas de `sae_pk_valid_password()` en [`src/common/sae_pk.c`](https://github.com/sensepost/hostapd-mana/blob/2.12/src/common/sae_pk.c) de hostap 2.12, igual que el alfabeto base32 (`sae_pk_base32_table`), la fórmula `fingerprint_bits = 8·Sec + 19·λ/4 − 5`, el cálculo `lambda = len - len/5` y el hecho de que `Sec` sólo toma los valores 3 y 5 (`tmp->sec = (pw[0] & BIT(7)) ? 3 : 5`). Las cifras de la tabla están calculadas aplicando esa fórmula. `WLAN_RSNX_CAPAB_SAE_PK = 6` y `WLAN_STATUS_SAE_PK = 127`, de `src/common/ieee802_11_defs.h`. Bits de `transition_disable`, de `hostapd/hostapd.conf`. Campo `wlan.rsnx.sae_pk`, de la [Display Filter Reference de `wlan`](https://www.wireshark.org/docs/dfref/w/wlan.html).
