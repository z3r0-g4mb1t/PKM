---
tags:
  - Wi-Fi/Evil-Twin
  - Pentesting/Explotacion
  - Tipo/Introduccion
Descripción: "Las cuatro formas en que un cliente acaba asociado a tu AP, qué necesita ver para hacerlo y por qué el evil twin cambia de objetivo según el cifrado de la red"
Fecha de actualización: 2026-12-16
Nota previa: 
Nota siguiente: "[[01 - La lista de redes preferidas como superficie]]"
Area: "[[Evil Twin.base|Evil Twin]]"
---

Un *evil twin* no es "un AP con el mismo nombre". <mark style="background: #ADCCFFA6;">Es un conjunto de condiciones que, cumplidas, hacen que un cliente concreto prefiera tu radio a la legítima</mark>, y cada tipo de red cambia cuáles son esas condiciones y qué se obtiene al final. Confundir los escenarios es el motivo por el que la mayoría de los intentos fracasan sin explicación.

# Qué necesita ver el cliente

Un cliente decide asociarse comparando lo que oye con lo que tiene guardado en su **lista de redes preferidas** (PNL). Tres cosas tienen que cuadrar:

| Condición | Qué significa |
| --------- | ------------- |
| **SSID** | Idéntico al guardado, byte a byte |
| **Parámetros de seguridad compatibles** | El AKM y los cifrados anunciados deben encajar con el perfil |
| **Señal suficiente** | Y, en la práctica, **mejor** que la del AP real |

La segunda es la que más se subestima. Un perfil guardado como WPA2-PSK no se conecta a un AP abierto con el mismo SSID; un perfil WPA3-SAE con `transition_disable` no se conecta a uno que sólo ofrezca PSK; un perfil Enterprise con `domain_suffix_match` no se conecta a un RADIUS cuyo certificado no case. <mark style="background: #FFB86CA6;">El evil twin no engaña al cliente: cumple sus requisitos</mark>.

# Las cuatro vías de asociación

```mermaid
graph TD
    A["Cliente"] --> B["1· Probe dirigido<br/>El cliente pregunta por un SSID<br/>y el atacante responde"]
    A --> C["2· Beacon idéntico<br/>El atacante emite el SSID<br/>y el cliente lo reconoce"]
    A --> D["3· Karma<br/>El atacante responde a<br/>CUALQUIER probe"]
    A --> E["4· Elección manual<br/>El usuario escoge la red<br/>de la lista"]
    B --> F["Requiere que el cliente<br/>aún emita probes dirigidos"]
    C --> G["Requiere conocer el SSID<br/>y batir en señal"]
    D --> H["Casi muerto: los SO modernos<br/>ya no responden"]
    E --> I["Es ingeniería social,<br/>no un ataque de radio"]
```

Las vías 1 y 3 dependen del comportamiento del suplicante, y ese comportamiento **cambió mucho entre 2015 y 2026**: los sistemas operativos modernos escanean de forma pasiva por defecto y sólo emiten probes dirigidos para redes ocultas. Eso convirtió a Karma en residual y desplazó el peso a la vía 2. El detalle está en [[01 - La lista de redes preferidas como superficie]].

# Qué se obtiene según la red

El objetivo del evil twin **no es el mismo** en cada escenario, y plantearlo mal arruina el plan:

| Red objetivo | Qué se obtiene | Requisito |
| ------------ | -------------- | --------- |
| **Abierta** | Tráfico y MITM completo | Sólo señal |
| **OWE** | Tráfico y MITM completo | Sólo señal: el atacante es un extremo válido del DH → [[09 - Reconocimiento y suplantación de OWE]] |
| **WPA2-PSK** | **Medio handshake** (M1+M2) crackeable, o credenciales por portal | Señal, o deauth si PMF no es obligatorio |
| **WPA2/3 transición** | Handshake WPA2 crackeable | Ofrecer sólo PSK → [[05 - WPA3 en modo transición y downgrade]] |
| **WPA3-SAE puro** | **Nada**, salvo que se conozca la contraseña | → [[05 - Evil twin contra SAE y el collider]] |
| **Enterprise** | Reto MSCHAPv2, identidades, o acceso directo por relay | Que el cliente no valide el certificado → [[08 - WPA2-Enterprise, evil twin y robo de credenciales]] |

<mark style="background: #8000E1A6;">Sólo en dos de las seis filas el evil twin es un ataque criptográfico</mark>. En el resto es un ataque de red (te conviertes en el gateway) o de ingeniería social (el usuario teclea algo). Decidir cuál de los tres se está haciendo determina qué infraestructura hace falta montar.

# Los dos tipos de portal

La terminología se mezcla constantemente, y la diferencia es operativa:

| | **Portal cautivo** | **Portal hostil** |
| - | ------------------ | ----------------- |
| Hay salida a Internet | Sí, tras "autenticarse" | **No** |
| Qué pide | Credenciales, PSK, aceptación de términos | Nada: entrega una carga o fuerza una conexión |
| Para qué | Phishing de credenciales | Robo de hash NTLM, entrega de binario, redirección forzada |
| Herramienta típica | `wifiphisher`, `fluxion`, `airgeddon` | `EAPHammer --hostile-portal`, Responder |

El portal hostil es el menos conocido y el más útil en un entorno corporativo: no necesita que el usuario escriba nada. Se desarrolla en [[07 - Portales hostiles y entrega de carga]].

# Lo que cambió de 2018 a 2026

| Entonces | Ahora |
| -------- | ----- |
| Karma funcionaba contra buena parte del parque | Los SO modernos no responden a probes genéricos; `KARMAOUI` lo detecta |
| La deauth era la palanca universal | **PMF obligatorio** en WPA3 y en toda certificación desde Wi-Fi 6 |
| MAC fija: el cliente era rastreable y suplantable | **MAC aleatoria por SSID** en iOS, Android y Windows |
| El portal capturaba credenciales HTTP | HSTS y HTTPS por defecto: el portal sólo sirve si el usuario escribe |
| `wifiphisher` era la herramienta de referencia | Su última release es de **enero de 2018**; el ecosistema se movió a `hostapd` + `airgeddon` |

<mark style="background: #FF5582A6;">La consecuencia práctica de la tercera fila se olvida mucho</mark>: con MAC aleatoria por SSID, la MAC que un cliente usa contra tu AP falso **no es la misma** que usa contra el AP real. Eso rompe la correlación entre el cliente visto en el reconocimiento y el cliente que picó, y hay que planificar la evidencia en consecuencia.

# Cómo se recorre este sub-tema

1. **La superficie del cliente**: [[01 - La lista de redes preferidas como superficie]].
2. **El ataque contra PSK**, que es el caso base: [[02 - Evil twin contra WPA2-PSK]].
3. **Respuestas dirigidas**: [[03 - Karma, MANA y las respuestas dirigidas]].
4. **Montar la infraestructura** de verdad: [[05 - La infraestructura del AP hostil]].
5. **Qué se hace una vez dentro**: [[06 - Del AP hostil al MITM]], [[07 - Portales hostiles y entrega de carga]], [[08 - evilginx y el robo de sesión con MFA]].
6. **Automatizar y llevarlo al campo**: [[04 - Frameworks automatizados y cuál usar]], [[09 - Hardware de campo - Flipper, ESP32 y Pineapple]].
7. **Lo que deja y cómo se ve**: [[10 - Detección y evasión del evil twin]], [[11 - Arsenal del evil twin]].
8. **El procedimiento completo, para usarlo en campo**: [[12 - Playbook del evil twin]].

> [!info]+ Fuentes de esta nota
> Obligatoriedad de PMF desde la certificación Wi-Fi 6 y en WPA3, de la [WPA3 Specification](https://www.wi-fi.org/system/files/WPA3%20Specification%20v3.3.pdf) de la Wi-Fi Alliance. Fecha de la última *release* de `wifiphisher` (v1.4, 2018-01-12) consultada en la API de GitHub el 2026-12-16. Las alertas de WIDS citadas, del catálogo de Kismet recogido en [[02 - Alertas y uso como WIDS]].
