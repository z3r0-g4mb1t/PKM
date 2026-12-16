---
tags:
  - Wi-Fi
  - Pentesting/Explotacion
  - Tipo/Introduccion
Descripción: "El framework Wi-Fi mejor mantenido de 2026: sus cuatro modos de evil twin, el DoS Pursuit mode que sigue al AP de canal, y los trucos contra iOS y Samsung"
Fecha de actualización: 2026-12-16
Nota previa: 
Nota siguiente: "[[01 - Capacidades WPA3, Enterprise y límites de airgeddon]]"
Area: "[[airgeddon.base|airgeddon]]"
---

<mark style="background: #ADCCFFA6;">`airgeddon` es un menú en Bash sobre toda la pila de Wi-Fi: `aircrack-ng`, `hostapd`, `dnsmasq`, `mdk4`, `bettercap`, `hashcat`, `reaver` y `bully`</mark>. Eso suena a envoltorio prescindible, y lo sería si no fuera el proyecto **mejor mantenido** del ecosistema y el único que empaqueta cosas que nadie más tiene.

| | |
| - | - |
| Repositorio | [`v1s1t0r1sh3r3/airgeddon`](https://github.com/v1s1t0r1sh3r3/airgeddon) |
| Versión | **v12.10** (2026-11-12) |
| Último *push* | 2026-11-17 |
| Estrellas | 8 220 |
| Bandas | 2,4 y 5 GHz completo; **6 GHz parcial** |

# Los cuatro modos de evil twin

Su documentación es honesta sobre la pila que levanta cada uno:

| Modo | Pila | Para qué |
| ---- | ---- | -------- |
| *"Only Rogue/Fake AP mode to sniff using external sniffer"* | Hostapd + DHCP + DoS | Captura cruda; el análisis es tuyo |
| *"Simple integrated sniffing"* | + **Ettercap** | MITM básico |
| *"Integrated sniffing, sslstrip2"* | + **Bettercap** | MITM con degradación de TLS |
| *"...and BeEF Browser Exploitation Framework"* | + Bettercap + BeEF | Enganche de navegador |

Y el portal cautivo: *"Captive portal with "DNS blackhole" to capture wifi passwords (Hostapd + DHCP + DoS + Dnsspoff + Lighttpd)"*.

<mark style="background: #FFB86CA6;">El "DNS blackhole" es el `address=/#/<ip>` de `dnsmasq`</mark>: responde a cualquier consulta con la IP del atacante, de modo que toda petición acaba en el portal → [[05 - La infraestructura del AP hostil]].

# Las tres funciones que no tiene nadie más

| Función | Por qué importa |
| ------- | --------------- |
| **"DoS Pursuit mode"** | Sigue al AP si cambia de canal, *"including band changes"* |
| **ESSID stripping con carácter invisible** | Evita que iOS agrupe tu SSID con el legítimo |
| **Mitigación del aviso de Samsung** | Los Galaxy avisan de "red sospechosa"; esto lo suaviza |

La primera es la más valiosa y la menos conocida: <mark style="background: #8000E1A6;">un AP corporativo que detecta interferencia salta de canal, y una deauth fijada a un canal se queda hablando sola</mark>. El modo de persecución sigue el salto, y está disponible también durante los ataques de evil twin, no sólo en el DoS puro.

La segunda resuelve un problema práctico que arruina muchos evil twin contra iPhone: iOS agrupa en la lista las redes con el mismo nombre, así que el gemelo no aparece como opción separada. Un carácter invisible en el ESSID lo separa visualmente sin que el usuario note la diferencia.

# WEP, WPS y handshakes

| Área | Lo que trae |
| ---- | ----------- |
| **WEP** | *"All-in-One attack"*: Chop-Chop, Caffe Latte, ARP Replay, Hirte, Fragmentación y asociación falsa; más `besside-ng` |
| **WPS** | `wash`, PIN personalizado, **Pixie Dust**, fuerza bruta, **Null PIN**, PIN conocidos con base de datos autoactualizada |
| Algoritmos de PIN | ComputePIN, EasyBox, Arcadyan, *"etc."*; también generación offline |
| Handshake y PMKID | Captura asistida, limpieza y optimización de los ficheros |
| Crackeo | `aircrack`, `hashcat` y `crunch`; enterprise con `john`, `asleap` |

<mark style="background: #FF5582A6;">La base de datos de PIN conocidos con autoactualización es una ventaja real</mark>: muchos AP siguen usando PIN derivados del BSSID por algoritmo de fabricante, y tener la lista al día ahorra horas → [[12 - Arsenal y estado de WPS en 2026]].

# Operativa

| Opción | Efecto |
| ------ | ------ |
| *"Controlled Exit"* | Limpia las interfaces al salir; opcionalmente deja el modo monitor |
| Autodetección `iptables`/`nftables` | Funciona en distros modernas sin tocar nada |
| Soporte Wayland, xRDP, **tmux** | Se puede usar sin escritorio |
| Multi-instancia | Varios ataques en paralelo |
| Sistema de *plugins* | Extensible; así se añaden los ataques de WPA3 |
| Imagen **Docker** | Evita el infierno de dependencias |
| Decloaking de ESSID oculto | Por deauth **o por diccionario** |

El decloaking por diccionario es la opción para una red oculta cuando no se puede desautenticar: <mark style="background: #FFB8EBA6;">prueba nombres candidatos enviando probes dirigidos, en vez de esperar a una reasociación</mark>. Es lento pero silencioso, y no depende de PMF.

# Cuándo usarlo y cuándo no

| Situación | ¿airgeddon? |
| --------- | ----------- |
| Auditoría amplia, parque mixto, varias técnicas | **Sí**: es la opción por defecto |
| Hay que documentar el ataque de forma reproducible | No: un menú no se guioniza → `berate_ap` o `hostapd` |
| Depurar por qué un cliente no se asocia | No: hace falta `hostapd -dd` |
| Evil twin contra WPA3-SAE | **No**: no lo soporta |
| OWE | **No**: no aparece en su documentación |
| 6 GHz | Parcial |

<mark style="background: #8000E1A6;">La segunda fila es la razón por la que un operador senior no lo usa como herramienta principal</mark>: cuando el ataque falla, un menú dice "failed" y poco más. Sirve para cubrir terreno rápido; el trabajo fino se hace con la pila a mano → [[04 - Frameworks automatizados y cuál usar]].

Las capacidades concretas sobre WPA3 y Enterprise, con sus límites, están en [[01 - Capacidades WPA3, Enterprise y límites de airgeddon]].

> [!info]+ Fuentes de esta nota
> Todos los nombres de ataque, modos, funciones y frases citadas, de la [página de Features del wiki de airgeddon](https://github.com/v1s1t0r1sh3r3/airgeddon/wiki/Features). Versión v12.10 (2026-11-12), último *push* (2026-11-17) y estrellas, de la API de GitHub el 2026-12-16.
