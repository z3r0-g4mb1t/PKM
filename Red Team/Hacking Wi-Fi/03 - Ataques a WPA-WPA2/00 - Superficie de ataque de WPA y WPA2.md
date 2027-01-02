---
tags:
  - Wi-Fi/WPA
  - Wi-Fi/Enterprise
  - Tipo/Introduccion
Descripción: "Qué permite atacar cada combinación de AKM y cifrado de una red RSN, dónde corta PMF y por qué el reconocimiento decide el ataque antes de lanzar nada"
Fecha de actualización: 2026-12-16
Nota previa: 
Nota siguiente: "[[01 - Reconocimiento dirigido de una red WPA2]]"
Area: "[[WPA2.base|WPA2]]"
---

Atacar "WPA2" no es una técnica, es una familia de técnicas que dependen de **tres bits de información** que el AP publica en cada beacon: qué AKM acepta, qué cifrado negocia y si exige protección de tramas de gestión. <mark style="background: #ADCCFFA6;">El RSN Information Element contiene esos tres datos y es, literalmente, el árbol de decisión del ataque</mark>. La anatomía del elemento y la derivación de claves están en [[03 - RSN, WPA2 y el 4-way handshake]]; aquí interesa qué se hace con esa lectura.

# Del RSN IE al plan de ataque

```mermaid
graph TD
    A["Beacon / Probe Response<br/>RSN IE (elemento 48)"] --> B{"AKM"}
    B -->|"PSK · PSK-SHA256<br/>00-0F-AC:2 / :6"| C["Secreto compartido<br/>→ oráculo offline"]
    B -->|"FT-PSK<br/>00-0F-AC:4"| D["PSK + jerarquía PMK-R0/R1<br/>→ oráculo offline ampliado"]
    B -->|"802.1X<br/>00-0F-AC:1"| E["Sin PSK<br/>→ el objetivo son las credenciales"]
    B -->|"SAE / OWE<br/>00-0F-AC:8 / :18"| F["WPA3 → ver su sub-tema"]
    C --> G{"MFPR = 1?"}
    D --> G
    G -->|"No"| H["Deauth → M1M2M3M4<br/>+ PMKID si el AP responde"]
    G -->|"Sí"| I["Sin deauth: esperar asociación,<br/>PMKID, o AP falso"]
    E --> J{"Método EAP<br/>negociado"}
    J -->|"PEAP · TTLS"| K["Evil twin · EAP downgrade<br/>· PEAP relay"]
    J -->|"TLS"| L["Robo de certificado de cliente"]
    J -->|"MD5 · GTC"| M["Credencial en claro o<br/>reto crackeable directo"]
```

El procedimiento que recorre ese árbol durante un engagement —qué se lee antes de transmitir, qué rama toca y cuándo se abandona— está en [[15 - Playbook de ataque a WPA2]].

El árbol tiene una propiedad que conviene interiorizar: <mark style="background: #8000E1A6;">las dos mitades no comparten casi nada</mark>. Contra PSK se ataca una **contraseña**, y todo el trabajo acaba siendo criptoanálisis offline con [[11 - Arsenal de cracking Wi-Fi|hashcat]]. Contra 802.1X se ataca una **relación de confianza** —la que el suplicante tiene (o no tiene) con el servidor RADIUS—, y el trabajo es ingeniería de protocolo en tiempo real. Un operador que trate Enterprise como "WPA2 con más pasos" pierde el engagement.

# La mitad PSK: tres fuentes de material y un techo

Contra una red WPA2-PSK hay exactamente tres artefactos crackeables, y los tres se reducen al mismo cálculo PBKDF2:

| Artefacto | Cómo se obtiene | Qué demuestra al crackearlo |
| --------- | --------------- | --------------------------- |
| **M1+M2** (medio handshake) | Deauth, espera pasiva o AP falso | Lo que **el cliente** cree que es la contraseña |
| **M1+M2+M3(+M4)** | Deauth o espera pasiva | Que **el AP legítimo** comparte ese PMK |
| **PMKID** (en M1) | Una sola asociación, sin clientes | Que el AP conoce ese PMK |

La diferencia entre la primera fila y las otras dos es la que más informes arruina: un par capturado contra un AP falso prueba únicamente la creencia del cliente, y si el usuario tenía la red mal guardada se acaba crackeando una passphrase que la red real rechaza. `hcxtools` lo marca en el byte de *message pair*; el detalle está en [[02 - El formato 22000 y los message pairs]].

El techo es doble. El primero es <mark style="background: #FFB86CA6;">la entropía de la contraseña</mark>: 4096 iteraciones de PBKDF2-HMAC-SHA1 por candidata sitúan una RTX 4090 en 2,53 MH/s según el [benchmark de Chick3nman](https://gist.github.com/Chick3nman/e4fcee00cb6d82874dace72106d73fef), lo que hace inviable cualquier keyspace que no esté dirigido. El segundo es **PMF**.

> [!important]+ PMF es la frontera real del método clásico
> `802.11w` (*Protected Management Frames*) firma las tramas de desautenticación y desasociación con el `IGTK`, de modo que una deauth forjada se descarta sin más. Los dos bits que importan viven en `RSN Capabilities`: **`MFPC`** (*capable*, bit 7) y **`MFPR`** (*required*, bit 6).
>
> Lo que convierte esto en una frontera y no en un detalle es la certificación: **PMF es obligatorio para certificar Wi-Fi 6 desde 2020**, y Wi-Fi 7 añade *beacon protection*. En un parque de APs renovado en los últimos cinco años, <mark style="background: #FF5582A6;">la deauth ya no es la vía por defecto, es la excepción</mark>. Las alternativas —esperar la asociación natural, pedir el PMKID, o provocar el roaming— están en [[02 - Forzar el handshake sin romper la red]].

Con `MFPR=1` se pierde la deauth, pero **no** se pierde el PMKID: ese viaje ocurre dentro de M1, que es una trama de datos EAPOL y no una de gestión. Asociarse sigue siendo legítimo, así que un AP que incluya PMKID en M1 sigue entregándolo con PMF activo. Es la razón por la que la cadena `hcxdumptool` → `hcxpcapngtool` → `hashcat` sustituyó a `aireplay-ng` como procedimiento por defecto.

# La mitad Enterprise: qué se ataca realmente

En 802.1X el AP no valida nada: es un **autenticador** que reenvía EAP sobre RADIUS a un servidor de autenticación. El secreto que protege la red no es una passphrase, es la capacidad del suplicante de **distinguir al servidor legítimo del impostor**. Esa capacidad se configura en el cliente, con dos ajustes:

- **`ca_cert`** — qué CA debe haber firmado el certificado del servidor.
- **`domain_suffix_match`** (o `altsubject_match`) — qué nombre debe aparecer en ese certificado.

<mark style="background: #FF5582A6;">La ausencia de cualquiera de los dos *es* el hallazgo</mark>, y es el que habilita el resto del módulo: evil twin, EAP downgrade y relay son todos consecuencias de un suplicante que acepta a cualquiera que hable EAP. Un parque bien configurado reduce la superficie Enterprise a password spraying contra el portal de autenticación, que es ruidoso y suele chocar con el bloqueo de cuentas.

| Método EAP | Qué viaja y cómo | Lectura ofensiva |
| ---------- | ---------------- | ---------------- |
| **EAP-MD5** | Reto/respuesta MD5, **sin túnel TLS** | Crackeo offline directo; no soporta claves dinámicas, no debería existir en Wi-Fi |
| **PEAP-MSCHAPv2** | MSCHAPv2 dentro de TLS | Reto crackeable offline tras evil twin; relayable con `wpa_sycophant` |
| **EAP-TTLS/PAP** | Contraseña **en claro** dentro de TLS | Si se rompe el túnel, credencial directa |
| **EAP-GTC** | Contraseña o OTP en claro dentro de TLS | Igual que PAP; es el objetivo del *downgrade* |
| **EAP-TLS** | Certificado de cliente mutuo | Sin contraseña que robar; se ataca el almacén de certificados del host |
| **EAP-PWD** | PAKE sobre el mismo *dragonfly* de SAE | Vulnerable a los canales laterales del `CVE-2019-9495` |

# El cifrado: TKIP como hallazgo por sí solo

El tercer campo del RSN IE casi nunca cambia la táctica, pero sí el informe. `CCMP-128` es lo normal; `GCMP-256` aparece con WPA3-Enterprise de 192 bits. Encontrar **`TKIP`** significa tres cosas a la vez: el AP está configurado contra el estándar (deautorizado en 802.11-2012 y fuera de la certificación Wi-Fi desde 2014), está obligado a tasas heredadas de 54 Mbps porque 802.11n prohíbe TKIP con las tasas altas, y arrastra los ataques de [[05 - TKIP y los ataques que sobrevivieron a WEP|Beck-Tews y Ohigashi-Morii]].

> [!warning]+ Modo mixto: el AP anuncia lo peor que acepta
> Un AP en `wpa_pairwise=TKIP CCMP` deja que **el cliente** elija. Basta un suplicante que anuncie sólo TKIP para que la sesión entera caiga a RC4+Michael, y eso es trivial de forzar desde un cliente controlado. En el informe no es "soporta TKIP", es "permite negociar TKIP", que es un hallazgo de configuración, no de versión.

# Qué cambió entre 2018 y 2026

Tres desplazamientos explican por qué el material de formación envejece mal en este tema:

1. **La deauth dejó de ser el paso 1.** PMF obligatorio en Wi-Fi 6 y 7 movió el procedimiento por defecto hacia PMKID y espera pasiva.
2. **El roaming se volvió atacable.** `hashcat` y `hcxtools` 8.0.0 (octubre de 2026) añadieron soporte de **WPA-FT-PSK** con dos tipos de hash nuevos, `WPA*03` y `WPA*04`, que convierten el material de 802.11r en algo crackeable de primera clase — ver [[04 - 802.11r Fast Transition como vector]].
3. **Enterprise se movió a la nube.** Los RADIUS gestionados (Entra ID, JumpCloud, Cloudpath, Meraki) cambian dónde se aplica el bloqueo de cuentas y qué telemetría queda, no el hecho de que el suplicante siga siendo el eslabón débil.

> [!info]+ Fuentes de esta nota
> Formatos de hash y soporte FT-PSK verificados en el código de hashcat (`src/modules/module_22000.c`) y en el `changelog` de [hcxtools](https://github.com/ZerBea/hcxtools/blob/master/changelog) y [hcxdumptool](https://github.com/ZerBea/hcxdumptool/blob/master/changelog), rama `master` consultada el 2026-12-16. Requisitos de certificación PMF: programas Wi-Fi CERTIFIED 6 y 7 de la [Wi-Fi Alliance](https://www.wi-fi.org/discover-wi-fi/security). Rendimiento de GPU: gist de benchmarks de Chick3nman para hashcat.

# Lo que esta sección no cubre

Todo lo de aquí ataca **cómo se acuerda la clave**. Los ataques que atacan el tratamiento de la trama ya cifrada —reinstalación de clave, fragmentación, agregación, el vaciado del búfer al disociar— son otra familia, están en [[00 - Por qué WPA3 no arregla la capa de trama]], y tienen una propiedad que conviene saber desde el principio: <mark style="background: #8000E1A6;">funcionan exactamente igual contra WPA3</mark>, porque CCMP y GCMP no cambiaron entre una versión y otra.
