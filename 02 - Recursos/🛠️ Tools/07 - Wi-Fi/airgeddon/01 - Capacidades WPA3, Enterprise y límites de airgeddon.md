---
tags:
  - Wi-Fi/WPA3
  - Pentesting/Explotacion
Descripción: "Qué hace airgeddon contra WPA3 y Enterprise, cuáles de esas funciones son plugins o de pago, y las cinco cosas que no cubre en absoluto"
Fecha de actualización: 2026-12-16
Nota previa: "[[00 - airgeddon]]"
Nota siguiente: 
Area: "[[airgeddon.base|airgeddon]]"
---

La parte de WPA3 y Enterprise de `airgeddon` es la que más confusión genera, porque buena parte está **en plugins** y una función está detrás de un patrocinio. <mark style="background: #ADCCFFA6;">Saber qué viene de serie y qué no evita planificar un ataque con una capacidad que no está instalada</mark>.

# WPA3: cinco funciones, tres en plugin

| Función | ¿De serie? |
| ------- | ---------- |
| *"Downgrade attack over WPA2/WPA3 Transitional networks (Mixed mode)"* | **Sí** |
| *"MFP status analysis (disabled, capable or required)"* | **Sí** |
| *"WPA3 online dictionary attack"* | **Plugin** |
| *"WPA3 Dragon Drain DoS"* | **Plugin** |
| *"WPA3 Cookie Guzzler DoS"* | **Plugin** |

<mark style="background: #FFB86CA6;">El análisis de MFP es la función más útil de las cinco y la que menos se usa</mark>: responde de un vistazo a la pregunta que decide el plan entero —¿funciona la deauth?— y lo hace sin emitir nada. Es el equivalente por menú de leer `wlan.rsn.capabilities` en la captura.

El downgrade de modo transición es el ataque rentable y el único que no necesita nada extra → [[05 - WPA3 en modo transición y downgrade]].

> [!warning]+ Los ataques de DoS de WPA3 son plugins, y son DoS
> *"Dragon Drain"* es la inundación de `Commit` de [`vanhoefm/dragondrain-and-time`](https://github.com/vanhoefm/dragondrain-and-time), que **exige una tarjeta Atheros con el módulo `ath_masker`**. Empaquetarlo en un menú no elimina ese requisito de hardware.
>
> <mark style="background: #FF5582A6;">Y son denegación de servicio, no ataques de acceso</mark>: necesitan ventana acordada → [[07 - Denegación de servicio contra SAE]].

# Lo que **no** cubre de WPA3

| Hueco | Confirmación |
| ----- | ------------ |
| **Evil twin contra SAE** | No aparece: conceptualmente no puede → [[05 - Evil twin contra SAE y el collider]] |
| **OWE** | La palabra no aparece en su documentación |
| **OWE en transición** | Tampoco |
| SAE-PK | Tampoco |
| **RSN overriding / modo compatibilidad** | Tampoco: es de agosto de 2026 → [[04 - RSN Overriding y el modo compatibilidad]] |
| La palabra "SAE" | <mark style="background: #8000E1A6;">No aparece en toda su página de Features</mark> |

La última fila es significativa: la documentación habla de "WPA3" pero nunca de SAE, lo que encaja con que su cobertura sea el downgrade y el DoS, no el protocolo en sí. Para cualquier cosa de SAE hay que ir a `hostapd` directamente → [[13 - Arsenal de ataque a WPA3]].

# Enterprise

| Función | Nota |
| ------- | ---- |
| *"Fake AP using "smooth" and "noisy" modes capturing enterprise hashes and plaintext passwords"* | El evil twin Enterprise |
| Creación de certificado personalizado | Para que el cliente no sospeche |
| Captura asistida de identidades | La identidad externa |
| Análisis de certificado Enterprise | Reconocimiento del RADIUS |
| Descifrado de contraseñas Enterprise | `john`, `crunch`, `asleap`, `hashcat` |

<mark style="background: #FFB8EBA6;">Los modos "smooth" y "noisy" son la distinción operativa que importa</mark>: el primero intenta no romper la conectividad del cliente, el segundo prioriza la captura. En un engagement con usuarios reales trabajando, "smooth" es lo acordable.

El contexto completo —qué se captura, qué se craquea y las contramedidas— está en [[08 - WPA2-Enterprise, evil twin y robo de credenciales]].

# El portal cautivo y sus extras

| Extra | Disponibilidad |
| ----- | -------------- |
| Portal avanzado *"including vendor logos"* | De serie |
| Mitigación del aviso *"suspicious network"* de Samsung | De serie |
| Portal personalizable | **Plugin** `customportals` |
| **Soporte SSL/TLS en el portal** | <mark style="background: #FF5582A6;">*"via sponsor-only plugin"*</mark> |

La última es la limitación práctica más relevante: <mark style="background: #8000E1A6;">el portal de `airgeddon` sirve por HTTP plano salvo que se tenga el plugin de patrocinadores</mark>. Contra un portal legítimo que use HTTPS, el clon se delata en la barra del navegador. Para un clon con TLS hay que ir a `EAPHammer --portal-cert` o montarlo a mano → [[06 - Evil twin contra una red con portal]].

# Los cinco límites, resumidos

1. **Nada de SAE ni OWE.** Para WPA3 real, `hostapd`.
2. **TLS en el portal es de pago.** Para un clon creíble, `EAPHammer`.
3. **6 GHz es parcial.** Un parque Wi-Fi 6E queda fuera → [[00 - Lo que cambia para el atacante en 6 GHz|Wi-Fi 6E, 7 y MLO]].
4. **Los DoS de WPA3 heredan el requisito de Atheros.** El menú no cambia el hardware.
5. **Es un menú.** No se guioniza, no se versiona y no explica los fallos.

<mark style="background: #FFB86CA6;">Ninguno de los cinco es una crítica al proyecto</mark>: es el framework mejor mantenido del ecosistema y cubre más superficie que cualquier otro. Son el mapa de cuándo hay que dejarlo y pasar a la pila a mano.

> [!info]+ Fuentes de esta nota
> Todas las funciones, su condición de *plugin* o *sponsor-only*, los modos "smooth"/"noisy" y las frases citadas, de la [página de Features del wiki de airgeddon](https://github.com/v1s1t0r1sh3r3/airgeddon/wiki/Features), consultada el 2026-12-16. La ausencia de "SAE" y "OWE" en esa página se verificó buscándolos en el texto. El requisito de tarjeta Atheros y del módulo `ath_masker` de `dragondrain`, de su propio [README](https://github.com/vanhoefm/dragondrain-and-time).
