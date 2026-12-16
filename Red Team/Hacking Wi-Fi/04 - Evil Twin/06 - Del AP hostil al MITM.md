---
tags:
  - Wi-Fi/Evil-Twin
  - Pentesting/Post-Explotacion
Descripción: "Qué se puede hacer de verdad con el tráfico de un cliente capturado en 2026, por qué el sslstrip clásico ya no rinde y dónde sigue habiendo material"
Fecha de actualización: 2026-12-16
Nota previa: "[[05 - La infraestructura del AP hostil]]"
Nota siguiente: "[[07 - Portales hostiles y entrega de carga]]"
Area: "[[Evil Twin.base|Evil Twin]]"
---

Ser el gateway de un cliente es una posición privilegiada, pero mucho menos de lo que era. <mark style="background: #ADCCFFA6;">En 2026, la mayor parte del tráfico de un dispositivo es TLS con HSTS precargado, certificate pinning en las apps móviles y DNS cifrado</mark>. El "veo todo lo que hace" de los tutoriales de 2015 ya no describe la realidad.

Lo que sí hay es un conjunto concreto y acotado de material, y conviene saber cuál es antes de montar nada.

# Qué se ve sin romper nada

| Material | Valor | ¿Sigue disponible? |
| -------- | ----- | ------------------ |
| **Metadatos de conexión** | A qué servicios habla el dispositivo | **Sí, siempre** |
| **SNI del TLS handshake** | El nombre del host, en claro | Sí, salvo con ECH |
| **Consultas DNS** | Historial de navegación casi completo | Sí, si no usa DoH/DoT |
| **mDNS, LLMNR, NBT-NS** | Nombre de equipo, usuario, dominio AD | **Sí** |
| **Tráfico en claro residual** | NTP, algunos IoT, actualizaciones de firmware | Sí |
| **Contenido HTTPS** | Lo que el usuario ve y escribe | **No**, sin un certificado de confianza |

<mark style="background: #FFB86CA6;">Las filas 1, 2, 3 y 4 son suficientes para un informe serio</mark>: inventario del dispositivo, servicios corporativos que usa, nombre de la máquina y del dominio. Eso es reconocimiento interno obtenido desde el aparcamiento.

```shell-session
# SNI de todo el TLS que pase
$ sudo tshark -i wlan1 -Y 'tls.handshake.extensions_server_name' \
      -T fields -e ip.src -e tls.handshake.extensions_server_name

# Nombres y dominios que el cliente grita solo
$ sudo tshark -i wlan1 -Y 'mdns || llmnr || nbns' \
      -T fields -e ip.src -e dns.qry.name
```

# El material que de verdad vale: NTLM

Un cliente Windows asociado a tu red **busca recursos solos**: unidades de red mapeadas, impresoras, WPAD. Y cuando no resuelve un nombre por DNS, cae a LLMNR y NBT-NS, que son multicast en la red local — tu red.

```shell-session
$ sudo responder -I wlan1 -wv
```

| Lo que hace | Resultado |
| ----------- | --------- |
| Responde a LLMNR/NBT-NS/mDNS | El cliente cree haber encontrado el recurso |
| Levanta SMB, HTTP, LDAP, MSSQL falsos | El cliente **autentica automáticamente** |
| Captura el intercambio NTLMv2 | Hash `NetNTLMv2` crackeable offline |

<mark style="background: #8000E1A6;">Esto es, con diferencia, lo más rentable de un evil twin en un entorno corporativo</mark>: no requiere que el usuario haga nada, no requiere romper TLS, y el resultado es un hash de una cuenta de dominio. Con `-w` además levanta el proxy WPAD, que fuerza autenticación HTTP y suele producir material incluso en clientes que no tocan SMB.

```shell-session
$ hashcat -m 5600 netntlmv2.txt /usr/share/wordlists/rockyou.txt
```

El modo `5600` es `NetNTLMv2`. El tratamiento completo —relay en vez de crackeo, mitigaciones, firma SMB— está en [[MITM de red.base|MITM de red]] y en el área de Active Directory.

# Por qué sslstrip ya casi no rinde

`sslstrip` reescribe `https://` por `http://` en las respuestas para que el cliente hable en claro con el atacante. Tres cosas lo neutralizaron:

| Defensa | Efecto |
| ------- | ------ |
| **HSTS** | El navegador recuerda que el dominio es HTTPS y no acepta la degradación |
| **Lista HSTS precargada** | Para miles de dominios no hace falta ni haberlos visitado |
| **HTTPS por defecto en Chrome y Firefox** | La navegación arranca en HTTPS aunque se escriba el dominio pelado |

<mark style="background: #FFB8EBA6;">Queda una grieta: los dominios **sin** HSTS a los que se llega escribiendo el nombre a pelo</mark>, y las aplicaciones no-navegador que no validan. `bettercap` implementa `sslstrip2`, que combina la reescritura con suplantación de nombres (`wwww.` por `www.`) para esquivar el HSTS del dominio exacto. Rinde contra sitios internos mal configurados, y poco más. Detalle en [[08 - SSL Stripping]].

# La alternativa real: proxy con certificado propio

Para ver contenido HTTPS hace falta que el cliente confíe en tu CA. Hay exactamente tres vías, y las tres son caras:

```mermaid
graph TD
    A["Quiero ver HTTPS"] --> B["1· El usuario instala<br/>tu CA manualmente"]
    A --> C["2· Controlas el MDM<br/>o un host del dominio"]
    A --> D["3· La app no valida<br/>el certificado"]
    B --> E["Requiere ingeniería social<br/>y, en Android 7+, no vale<br/>para apps por defecto"]
    C --> F["Ya has ganado:<br/>no necesitas el Wi-Fi"]
    D --> G["Pasa en IoT y apps<br/>internas, no en navegadores"]
```

<mark style="background: #FF5582A6;">La vía 3 es la que produce hallazgos</mark>: dispositivos IoT, apps corporativas internas y clientes de API que no validan la cadena. `mitmproxy` lo detecta en minutos:

```shell-session
$ sudo nft add rule ip evil pre tcp dport 443 redirect to :8080
$ mitmproxy --mode transparent --showhost
```

Todo lo que aparezca descifrado en `mitmproxy` sin haber instalado nada en el cliente **es un hallazgo reportable**: esa aplicación acepta cualquier certificado.

# Qué montar según el objetivo

| Objetivo | Montaje |
| -------- | ------- |
| Inventario y reconocimiento | `tshark` sobre `wlan1`, sin tocar el tráfico |
| Credenciales de dominio | `responder -I wlan1 -wv` |
| Encontrar apps que no validan TLS | `mitmproxy --mode transparent` |
| Robo de sesión con MFA | `evilginx` → [[08 - evilginx y el robo de sesión con MFA]] |
| Entrega de carga sin interacción | Portal hostil → [[07 - Portales hostiles y entrega de carga]] |

El orden importa: <mark style="background: #FFB8EBA6;">el reconocimiento pasivo se hace primero y no rompe nada</mark>, mientras que `responder` y los proxies transparentes degradan la experiencia del usuario y generan telemetría en el endpoint. En un engagement con una sola ventana, media hora de escucha pasiva suele dar más contexto que dos horas de MITM agresivo.

# Lo que ve el defensor

| Artefacto | Dónde aparece |
| --------- | ------------- |
| Respuestas LLMNR/NBT-NS desde una IP nueva | EDR, y reglas de Sysmon para `Responder` |
| Cambio de gateway y de DNS | Telemetría del endpoint, inventario de red |
| Certificado desconocido en el almacén | EDR, o un fallo de validación registrado |
| Autenticación NTLM a un host no inventariado | Event ID 4624/4776 en el DC |

La última es la detección más fiable y la menos evadible: <mark style="background: #8000E1A6;">el intento de autenticación queda registrado en el controlador de dominio, no en la red del atacante</mark>. Se desarrolla en [[10 - Detección y evasión del evil twin]].

> [!info]+ Fuentes de esta nota
> Modo `5600` de hashcat para `NetNTLMv2`, de su lista oficial de modos. Comportamiento de `responder` con `-w` (proxy WPAD) y `-v`, de su propia ayuda. Mecánica de `sslstrip2` y el truco del subdominio, de la documentación de [`bettercap`](https://www.bettercap.org/modules/ethernet/spoofers/) recogida en [[00 - bettercap - suite de MITM]]. Filtros `tls.handshake.extensions_server_name`, `mdns`, `llmnr` y `nbns` verificados en la Display Filter Reference de Wireshark. Modo transparente de `mitmproxy`, de su [documentación](https://docs.mitmproxy.org/stable/concepts-modes/).
