---
tags:
  - Wi-Fi/Operativa
  - Pentesting/Reporting
  - Tipo/Introduccion
  - Tipo/Playbook
Descripción: "Las cinco fases de una auditoría Wi-Fi, qué se entrega en cada una y las decisiones de alcance que hay que cerrar antes de encender una radio"
Fecha de actualización: 2026-12-29
Nota previa: 
Nota siguiente: "[[01 - Wardriving y cartografía de RF]]"
Area: "[[Operativa de campo.base|Operativa de campo]]"
---

Las notas de técnica dicen **cómo** se ataca. Ésta dice **en qué orden**, qué se escribe de cada paso y qué hay que haber acordado antes. <mark style="background: #ADCCFFA6;">Un engagement de Wi-Fi se diferencia de uno de red en tres cosas: el medio es compartido con terceros, muchos ataques son destructivos por naturaleza, y el alcance geográfico es difuso</mark>.

Ésas tres son las que hay que cerrar por escrito.

# Lo que se acuerda antes de encender nada

| Decisión | Por qué no se puede improvisar |
| -------- | ------------------------------ |
| **Qué SSID y qué BSSID** están en alcance | El SSID de la cafetería de al lado no lo está |
| **Perímetro físico** | Un AP se oye desde la calle; ¿se puede atacar desde allí? |
| **¿Se permite la desautenticación?** | <mark style="background: #FF5582A6;">Es denegación de servicio contra usuarios reales</mark> |
| ¿Se permite ingeniería social (portales)? | Casi siempre es un contrato aparte |
| ¿Se puede atacar a clientes (evil twin)? | Son personas, no sistemas |
| ¿Hay dispositivos críticos en la red? | Hospitales, industria: un DoS puede ser grave |
| Ventana horaria | Fuera de horario hay menos clientes que capturar |
| Contacto de emergencia | Para parar en treinta segundos si algo se rompe |

> [!danger]+ La desautenticación es el punto que más engagements rompe
> La mitad del repertorio clásico depende de echar clientes de la red. Eso es, literalmente, un ataque de denegación de servicio contra usuarios que no son el objetivo.
>
> <mark style="background: #FFB86CA6;">Con **PMF obligatorio** el problema desaparece solo</mark>, porque la deauth deja de funcionar. Pero en un parque mixto hay que decidirlo red por red. Las alternativas sin deauth están en [[02 - Forzar el handshake sin romper la red]].

# Las cinco fases

```mermaid
graph LR
    A["1· Cartografía<br/>pasiva"] --> B["2· Inventario<br/>y clasificación"]
    B --> C["3· Ataque<br/>por superficie"]
    C --> D["4· Post-acceso<br/>y pivote"]
    D --> E["5· Informe"]
    A -.->|"wardriving, GPS"| F["Mapa de RF"]
    B -.->|"base de datos"| G["Tabla de redes"]
    C -.->|"por tipo de cifrado"| H["Hallazgos"]
    D -.->|"¿llega a la interna?"| I["Impacto real"]
```

## Fase 1 · Cartografía pasiva

Sólo escuchar. No se emite nada, así que no hay riesgo ni ruido.

| Qué se obtiene | Herramienta |
| -------------- | ----------- |
| Todos los SSID y BSSID audibles, con canal y cifrado | `airodump-ng`, `kismet` |
| Cobertura geográfica de cada AP | GPS + `kismet` o `sparrow-wifi` → [[01 - Wardriving y cartografía de RF]] |
| Clientes asociados y sus probes | Lo mismo |
| APs no inventariados (rogues) | Comparar con la lista del cliente |

<mark style="background: #8000E1A6;">El entregable de esta fase es un mapa, y suele ser el hallazgo que más impresiona al cliente</mark>: ver hasta dónde llega su Wi-Fi en un plano, con la calle incluida, cambia la conversación sobre potencia de emisión y ubicación de los AP.

## Fase 2 · Inventario y clasificación

Convertir las capturas en una tabla consultable. Es el paso que casi todo el mundo salta y el que ahorra más tiempo después → [[02 - La base de datos del engagement]].

| Columna imprescindible | Decide |
| ---------------------- | ------ |
| `wpa_version` | Qué superficie aplica |
| `akm_suites` | PSK, SAE, 802.1X, o varios a la vez |
| **`pmf`** | <mark style="background: #FF5582A6;">Si la deauth funciona</mark> |
| `enterprise` | Si hay RADIUS que suplantar |
| WPS activo | Si hay un atajo |
| `ft_80211r` | Si hay material de FT → [[04 - 802.11r Fast Transition como vector]] |

## Fase 3 · Ataque por superficie

El orden lo marca la clasificación, no el gusto:

| Si la red es… | Se ataca con… |
| ------------- | ------------- |
| WEP | Lo que sea; cae siempre |
| WPS activo | Pixie Dust y PIN conocidos |
| WPA2-PSK | PMKID, handshake, FT → [[00 - Superficie de ataque de WPA y WPA2]] |
| WPA2/3 transición | Downgrade → [[05 - WPA3 en modo transición y downgrade]] |
| WPA3-SAE | Poco: reconocimiento y configuración → [[00 - Superficie de ataque de WPA3]] |
| Enterprise | Evil twin y spraying → [[06 - WPA2-Enterprise - la arquitectura que hay que atacar]] |
| Abierta con portal | Bypass → [[00 - Anatomía de un portal cautivo]] |

## Fase 4 · Post-acceso

Entrar en la red Wi-Fi **no es el hallazgo**: es el principio. Lo que convierte el informe en algo serio es qué se alcanza desde dentro.

| Pregunta | Cómo se responde |
| -------- | ---------------- |
| ¿La VLAN de invitados llega a la corporativa? | Escaneo desde dentro, rutas |
| ¿Hay NTLM que cosechar? | `responder` → [[07 - Portales hostiles y entrega de carga]] |
| ¿El AP es pivotable? | Panel de administración, firmware → [[05 - Firmware de router y el salto al dispositivo]] |
| ¿Se puede sacar la PSK de un equipo? | → [[03 - Robo de PSK desde máquinas comprometidas]] |

## Fase 5 · Informe

→ [[06 - Checklist y entregables del informe]].

# Señales · la tabla de decisión en una pantalla

| Observación en el beacon | Consecuencia inmediata |
| ------------------------ | ---------------------- |
| `MFPR=0` | Deauth disponible; todo el repertorio clásico |
| `MFPR=1` | <mark style="background: #FFB8EBA6;">Hay que capturar sin forzar</mark> |
| `PSK` y `SAE` juntos | Downgrade de transición |
| Sólo `PSK` | Puede ser **modo compatibilidad** → [[04 - RSN Overriding y el modo compatibilidad]] |
| `WPS` activo | Atajo inmediato |
| `ft_80211r` con MDID | Material `03`/`04` de 22000 |
| AKM `:12` y GCMP-256 | WPA3-Enterprise 192 bits |
| Red abierta con el mismo SSID que una OWE | OWE en transición |
| Deauth enviada y el cliente **no** se reconecta | `PMF` activo, o no estaba asociado de verdad: no repitas, relee el bit |
| `airodump-ng` escribe «WPA handshake» y `hcxpcapngtool` no saca par | tramas sueltas: la conversión manda, no la cabecera |
| Solo pares `M1M2ROGUE` | material de tu **AP falso**: la passphrase puede no ser la real → verificar |
| Clientes que responden `probe request` con SSIDs ausentes | PNL explotable: suplantación de perfil |
| Un cliente completa la asociación contra tu evil twin | su perfil **no valida el certificado** del RADIUS |
| `wifi_db` con `enterprise` a 1 y sin `pmf` | evil twin + spraying, y la deauth sigue disponible |

Esa tabla es, en la práctica, la fase 2 condensada. Rellenarla para cada BSSID es el trabajo real de una auditoría Wi-Fi.

# Lo que diferencia un informe senior

| Informe flojo | Informe senior |
| ------------- | -------------- |
| "Se obtuvo la contraseña `Verano2026`" | "La PSK es recuperable y además está en el perfil de cada equipo en claro" |
| "La red usa WPA2" | "El SSID corporativo corre en modo transición en 3 de 11 AP, lo que permite downgrade" |
| "Se recomienda WPA3" | "Se recomienda PMF obligatorio **primero**: cierra la deauth sin tocar el parque de clientes" |
| Lista de herramientas usadas | Qué se intentó y **qué no funcionó, y por qué** |
| Severidad del acceso Wi-Fi | Severidad del **alcance desde** la Wi-Fi |

<mark style="background: #8000E1A6;">La cuarta fila es la que más valor aporta y la que casi nadie escribe</mark>: documentar que el ataque X falló porque el cliente valida certificados, o porque PMF está activo, es una confirmación de que el control funciona. Un informe que sólo lista fallos no dice nada sobre lo que está bien.

# Cómo se recorre este sub-tema

1. [[01 - Wardriving y cartografía de RF]] — la fase 1 con GPS.
2. [[02 - La base de datos del engagement]] — la fase 2, con `wifi_db`.
3. [[03 - Robo de PSK desde máquinas comprometidas]] — el atajo que salta todo lo demás.
4. [[04 - DHCP starvation y ataques a la infraestructura]] — lo que queda cuando no hay cifrado que romper.
5. [[05 - Firmware de router y el salto al dispositivo]] — el AP como objetivo.
6. [[06 - Checklist y entregables del informe]] — la fase 5.

> [!info]+ Fuentes de esta nota
> Las columnas de clasificación (`wpa_version`, `akm_suites`, `pmf`, `enterprise`, `ft_80211r`) son las que produce [`r4ulcl/wifi_db`](https://github.com/r4ulcl/wifi_db) en su tabla `AP`, descritas en su README. La obligatoriedad de PMF desde la certificación Wi-Fi 6 está en la documentación de la Wi-Fi Alliance. El resto es metodología operativa, no documentación de producto.

# Criterio de abandono

El informe de esta auditoría necesita saber **qué no funcionó y por qué** (ver la cuarta fila de arriba), así que cada abandono se documenta, no se borra.

- <mark style="background: #FF5582A6;">`MFPR=1` en todas las redes del alcance, sin WPS y sin modo transición</mark> → el frente de cifrado está cerrado. Se va a **clientes** y a **infraestructura**: PNL, evil twin con consentimiento, firmware del AP, panel del controlador.
- Entraste y la fase 4 no alcanza nada corporativo → cierra con el impacto real y la confirmación de que la segmentación funciona. Es un hallazgo positivo que el cliente quiere por escrito.
- La única vía que queda exige deauth o portal y no están autorizadas → se documenta como **riesgo no probado**, con la razón contractual. No se ejecuta y no se insinúa que se podría haber hecho.
- Sin clientes en toda la ventana horaria → no se ha evaluado la superficie de cliente; pide ampliar la ventana antes de darla por cubierta.
- Dos pasadas de cartografía sin que el inventario cambie → la fase 1 está cerrada; pasa a la 3 con el orden que marque la clasificación, no el gusto.
- El PIN de WPS agota el keyspace (`pin not found`) → cierra WPS; no es un atajo en esa red.

> [!info]+ Notas que sostienen cada paso
> [[01 - Wardriving y cartografía de RF|01 · cartografía y GPS]] · [[02 - La base de datos del engagement|02 · inventario con wifi_db]] · [[03 - Robo de PSK desde máquinas comprometidas|03 · PSK desde el cliente]] · [[04 - DHCP starvation y ataques a la infraestructura|04 · infraestructura]] · [[05 - Firmware de router y el salto al dispositivo|05 · firmware del AP]] · [[06 - Checklist y entregables del informe|06 · entregables]] · [[02 - Forzar el handshake sin romper la red|captura sin deauth]] · [[00 - Metodología del cracking de PSK|cracking de PSK]] · [[00 - Superficie de ataque de WPA y WPA2|superficie WPA2]] · [[00 - Superficie de ataque de WPA3|superficie WPA3]] · [[05 - WPA3 en modo transición y downgrade|transición y downgrade]] · [[04 - RSN Overriding y el modo compatibilidad|RSN Overriding]] · [[06 - WPA2-Enterprise - la arquitectura que hay que atacar|Enterprise]] · [[00 - Anatomía de un portal cautivo|portal cautivo]] · [[07 - Portales hostiles y entrega de carga|portales hostiles]] · [[04 - 802.11r Fast Transition como vector|802.11r]].
