---
tags:
  - Wi-Fi/Operativa
  - Pentesting/Reporting
  - Tipo/Arsenal
Descripción: "La lista de comprobación completa por tipo de red, el orden correcto de las recomendaciones y qué evidencia hay que guardar de cada hallazgo"
Fecha de actualización: 2026-12-16
Nota previa: "[[05 - Firmware de router y el salto al dispositivo]]"
Nota siguiente: 
Area: "[[Operativa de campo.base|Operativa de campo]]"
---

<mark style="background: #ADCCFFA6;">Un informe de Wi-Fi flojo lista contraseñas rotas; uno bueno describe el estado del control de acceso inalámbrico y qué se alcanza desde él</mark>. La diferencia está en haber comprobado sistemáticamente lo mismo en cada red, incluido lo que salió bien.

# La lista, por tipo de red

## Toda red

| ☐ | Comprobación | Herramienta |
| - | ------------ | ----------- |
| ☐ | SSID, BSSID, canal, banda, fabricante | `airodump-ng --manufacturer` |
| ☐ | `wpa_version` y `akm_suites` | `wifi_db`, vista `SecurityAP` |
| ☐ | **`pmf`: Required / Capable / Disabled** | `wifi_db`, columna `pmf` |
| ☐ | ¿SSID oculto? | `cloaked` / `ssid_revealed` |
| ☐ | ¿El mismo SSID con cifrados distintos? | Vista `SummaryAP` |
| ☐ | Cobertura geográfica | `kismetdb_to_kml` → [[01 - Wardriving y cartografía de RF]] |
| ☐ | ¿Está en el inventario del cliente? | `JOIN` contra la lista declarada |
| ☐ | Potencia hacia el exterior | El mapa |

## WPA2-PSK

| ☐ | Comprobación | Nota |
| - | ------------ | ---- |
| ☐ | PMKID disponible | [[03 - PMKID en 2026 y los APs que siguen respondiendo]] |
| ☐ | Handshake completo capturable sin deauth | [[02 - Forzar el handshake sin romper la red]] |
| ☐ | `ft_80211r` activo y `mobility_domain_id` | Material `03`/`04` → [[04 - 802.11r Fast Transition como vector]] |
| ☐ | TKIP ofrecido | [[05 - TKIP y los ataques que sobrevivieron a WEP]] |
| ☐ | WPS activo y sus `config_methods` | [[12 - Arsenal y estado de WPS en 2026]] |
| ☐ | Resistencia de la PSK al diccionario | [[00 - Metodología del cracking de PSK]] |
| ☐ | **PSK legible desde un equipo** | [[03 - Robo de PSK desde máquinas comprometidas]] |

## WPA2/WPA3 y WPA3

| ☐ | Comprobación | Nota |
| - | ------------ | ---- |
| ☐ | ¿Modo transición (`PSK`+`SAE`)? | [[05 - WPA3 en modo transición y downgrade]] |
| ☐ | ¿`transition_disable` enviado? | [[00 - Superficie de ataque de WPA3]] |
| ☐ | **¿Modo compatibilidad (RSN overriding)?** | [[04 - RSN Overriding y el modo compatibilidad]] |
| ☐ | H2E frente a hunting-and-pecking (RSNXE bit 5) | [[03 - Dragonblood - canales laterales y downgrade de grupo]] |
| ☐ | Grupos SAE aceptados | [[02 - El intercambio SAE, trama a trama]] |
| ☐ | ¿SAE-PK (RSNXE bit 6)? | [[06 - SAE-PK y la red pública con contraseña conocida]] |
| ☐ | ¿SAE-EXT-KEY (AKM `:24`)? | [[01 - Reconocimiento de una red WPA3]] |

## Enterprise

| ☐ | Comprobación | Nota |
| - | ------------ | ---- |
| ☐ | Métodos EAP ofrecidos | [[07 - Reconocimiento de una red WPA2-Enterprise]] |
| ☐ | **Certificado del RADIUS: emisor, CN, `self_signed`** | `wifi_db`, vista `CertificateAP` |
| ☐ | ¿Los clientes validan el certificado? | [[08 - WPA2-Enterprise, evil twin y robo de credenciales]] |
| ☐ | ¿El perfil tiene `domain_suffix_match`? | El `<EAPConfig>` del equipo |
| ☐ | Identidad externa frente a interna | [[09 - EAP downgrade - enumerar y forzar el método]] |
| ☐ | Métodos heredados (`EAP-MD5`, LEAP) | [[12 - EAP-MD5 y los métodos heredados]] |
| ☐ | Bloqueo de cuentas ante spraying | [[08 - Password spraying contra 802.1X]] |
| ☐ | AKM `:12` y GCMP-256 (192 bits) | [[11 - WPA3-Enterprise y el modo de 192 bits]] |

## Abierta, OWE y portal

| ☐ | Comprobación | Nota |
| - | ------------ | ---- |
| ☐ | ¿OWE, o abierta de verdad? | [[08 - OWE - la arquitectura de Enhanced Open]] |
| ☐ | ¿OWE en transición? ¿BSSID del gemelo? | [[10 - OWE en modo transición - el BSSID oculto]] |
| ☐ | **Aislamiento de clientes** | [[04 - DHCP starvation y ataques a la infraestructura]] |
| ☐ | El jardín vallado del portal | [[01 - Reconocimiento del jardín vallado]] |
| ☐ | **¿IPv6 sin filtrar?** | [[00 - Anatomía de un portal cautivo]] |
| ☐ | ¿Sesión identificada sólo por MAC? | [[02 - Suplantación de MAC de un cliente autorizado]] |
| ☐ | ¿El portal va por HTTPS? | [[06 - Evil twin contra una red con portal]] |
| ☐ | **¿La VLAN de invitados llega a la corporativa?** | [[02 - Redes guest y portales cautivos]] |

## Infraestructura

| ☐ | Comprobación | Nota |
| - | ------------ | ---- |
| ☐ | Panel del AP accesible desde red de usuario | [[05 - Firmware de router y el salto al dispositivo]] |
| ☐ | Credenciales por defecto | Ídem |
| ☐ | Versión de firmware y CVE | Ídem |
| ☐ | VLAN de gestión separada | Ídem |
| ☐ | APs no inventariados | [[02 - La base de datos del engagement]] |
| ☐ | ¿Hay WIPS y detecta? | [[10 - Detección y evasión del evil twin]] |

# El orden de las recomendaciones

<mark style="background: #FFB86CA6;">Es lo que más distingue un informe senior, y casi nadie lo hace bien</mark>. El orden correcto no es por severidad del hallazgo, sino por **relación entre coste de implantación e impacto**:

| # | Recomendación | Coste | Qué cierra |
| - | ------------- | ----- | ---------- |
| 1 | **PMF obligatorio** (`MFPR=1`) | Bajo | La deauth, y con ella medio repertorio |
| 2 | **Aislar de verdad la VLAN de invitados** | Variable | El impacto de todo lo del portal |
| 3 | Desactivar WPS | Nulo | Un atajo completo |
| 4 | `domain_suffix_match` y CA en los perfiles | Bajo | El evil twin Enterprise |
| 5 | Desactivar LLMNR/NBT-NS; firma SMB | Bajo | La cosecha de NTLM |
| 6 | Gestión del AP fuera de las redes de usuario | Bajo | El pivote por el AP |
| 7 | **No ocultar SSID** | Nulo | La fuga de la PNL |
| 8 | Aislamiento de clientes en invitados | Bajo | El ataque entre usuarios |
| 9 | OWE en la red abierta | Medio | La escucha pasiva |
| 10 | Pasar PSK a 802.1X | **Alto** | La PSK compartida |
| 11 | WPA3-SAE con `transition_disable` | Alto | El downgrade |
| 12 | Passkeys en el IdP | Alto | El proxy inverso |

<mark style="background: #8000E1A6;">Las seis primeras son baratas y cierran la mayor parte de la superficie</mark>. Un informe que empieza por "migrar a WPA3" pone en primer lugar lo que el cliente no va a hacer este año, y entierra lo que podría aplicar el lunes.

# Evidencia por hallazgo

| Hallazgo | Evidencia mínima |
| -------- | ---------------- |
| PMF desactivado | Captura del beacon con `wlan.rsn.capabilities` y su decodificación |
| Handshake capturado | El `hc22000` y la salida de `hcxhashtool --info` |
| PSK recuperada | Salida de `hashcat` **más** verificación contra la red real |
| Modo transición | Beacon con ambos AKM; la fila de `SummaryAP` |
| Evil twin funcionó | Log de `hostapd` con MAC, hora y `POSSIBLE-PSK-MISMATCH` |
| Credenciales Enterprise | El reto y respuesta, sin la contraseña en claro en el informe |
| Portal saltado | Salida del guion de reconocimiento, antes y después |
| Cobertura excesiva | El KML sobre el plano |
| AP no inventariado | BSSID, OUI, canal, posición, y la lista declarada |

> [!important]+ El PSK recuperado necesita verificación
> Un handshake con *message pair* `00` (`challenge`, sólo M1+M2) prueba lo que el **cliente** cree que es la contraseña, no lo que la red acepta. <mark style="background: #FF5582A6;">Reportar una PSK sin haberla verificado contra la red real es afirmar algo que puede ser falso</mark>. El detalle está en [[02 - El formato 22000 y los message pairs]].

# Lo que también se escribe

| Sección | Por qué |
| ------- | ------- |
| **Qué se intentó y no funcionó** | Confirma que los controles existentes sirven |
| Alcance real cubierto | Qué SSID, qué horas, desde dónde |
| Ataques excluidos del alcance | Y qué se recomienda probar en el futuro |
| Inventario completo de lo audible | Aunque esté fuera de alcance: contexto |
| Limitaciones técnicas | *"No se pudo auditar 6 GHz por falta de soporte de AP en Linux"* |

La primera es la que más agradece un cliente maduro: <mark style="background: #FFB8EBA6;">"se intentó el downgrade de modo transición y falló porque `transition_disable` está activo" es un resultado positivo y hay que escribirlo</mark>. Un informe que sólo enumera fallos no permite saber qué parte del gasto en seguridad está funcionando.

> [!info]+ Fuentes de esta nota
> Las columnas y vistas citadas (`pmf`, `cloaked`, `ssid_revealed`, `SummaryAP`, `SecurityAP`, `CertificateAP`) son las de [`r4ulcl/wifi_db`](https://github.com/r4ulcl/wifi_db), según su README. Los bits 5 y 6 del RSNXE (SAE-H2E y SAE-PK) y el AKM `:24` (SAE-EXT-KEY), de `src/common/ieee802_11_defs.h` y `wpa_common.h` de hostap 2.12. Las utilidades `kismetdb_to_kml` y `hcxhashtool --info`, de sus respectivas documentaciones. El orden de las recomendaciones es criterio operativo propio, no una fuente externa.

# Limitaciones que hay que declarar

Hay cosas que ningún hardware disponible permite probar, y omitirlas es peor que declararlas:

| Limitación | Cómo redactarla |
| ---------- | --------------- |
| **Sin captura en monitor en 6 GHz** | Limitación de drivers, no de alcance → [[03 - Captura y herramientas en la banda alta]] |
| Sin pruebas de capa de trama en 6 GHz | No hay tarjeta soportada con radio de 6 GHz |
| Sin verificación de protección de beacons | Requiere análisis manual de la captura |
| Capturas filtradas al alcance autorizado | <mark style="background: #8000E1A6;">Es un requisito legal, no una carencia</mark> → [[03 - Arsenal, legalidad y detección del rastreo]] |

<mark style="background: #FF5582A6;">Un informe que afirme haber auditado la capa de trama de un despliegue Wi-Fi 6E está afirmando algo que ningún hardware disponible en 2026 permite hacer</mark>. La fila cuatro va al revés: es una buena práctica que conviene explicitar, porque demuestra que los datos de terceros se descartaron en el procesado y no sólo en la redacción.
