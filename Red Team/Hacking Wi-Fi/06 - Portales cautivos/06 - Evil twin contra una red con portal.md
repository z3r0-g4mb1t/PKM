---
tags:
  - Wi-Fi/Portales-Cautivos
  - Wi-Fi/Evil-Twin
  - Pentesting/Explotacion
Descripción: "Clonar una red con portal es el ataque más fácil del repertorio y el que cambia el objetivo: ya no se busca acceso, se busca a los usuarios"
Fecha de actualización: 2026-12-16
Nota previa: "[[05 - Ataques directos a la aplicación del portal]]"
Nota siguiente: "[[07 - Detección y evasión en redes con portal]]"
Area: "[[Portales cautivos.base|Portales cautivos]]"
---

Una red con portal cautivo es **abierta**. No hay PSK que adivinar, no hay 802.1X, no hay certificado que validar. <mark style="background: #ADCCFFA6;">Clonarla requiere exactamente un `hostapd` y más señal que el AP real</mark>, y el cliente se asocia sin preguntar nada porque su perfil guardado dice "red abierta llamada así".

Es, con diferencia, el evil twin más fácil que existe. Y por eso conviene tener claro qué se consigue, porque no es acceso a la red.

# El cambio de objetivo

| Lo que se busca con un bypass | Lo que se busca con un evil twin |
| ----------------------------- | -------------------------------- |
| Salir a Internet sin pagar o sin registrarse | **Las credenciales de los usuarios** |
| Acceso a la red de invitados | El tráfico de los usuarios |
| Pivotar hacia la red interna | Entregar carga a sus dispositivos |

<mark style="background: #FFB86CA6;">Son ataques distintos con alcances distintos</mark>. El bypass es un problema del cliente contra su propia red; el evil twin es un ataque contra las personas que la usan, y casi siempre cae en el apartado de ingeniería social del contrato.

# Por qué el portal es el señuelo perfecto

El usuario de una red con portal **espera** que le pidan credenciales. Ésa es la anomalía: en cualquier otro contexto, una pantalla de login inesperada es sospechosa; en un hotel o un aeropuerto es lo normal.

| Lo que el portal legítimo pide | Lo que el falso puede pedir |
| ------------------------------ | --------------------------- |
| Número de habitación y apellido | Lo mismo: datos de identidad |
| Email y aceptación de términos | Email corporativo |
| "Inicia sesión con tu cuenta de la empresa" | **Credenciales de dominio** |
| Tarjeta de crédito, en hoteles | Datos de pago |

La tercera fila es la que convierte esto en un ataque de red team serio: <mark style="background: #FF5582A6;">muchos portales corporativos de invitados ofrecen "iniciar sesión con la cuenta de la organización", y el usuario está entrenado para hacerlo</mark>. Un portal clonado con ese flujo recoge credenciales de dominio sin que nada parezca raro. Con `evilginx` detrás, también la sesión con MFA → [[08 - evilginx y el robo de sesión con MFA]].

# El montaje

```shell-session
$ sudo ./eaphammer --create-template --url http://portal.hotel.com --name hotel
$ sudo ./eaphammer -i wlan1 --channel 6 --auth open \
      --essid "Hotel-Guest" --captive-portal --portal-template hotel
```

O con la pila a mano, que da más control → [[05 - La infraestructura del AP hostil]]:

```config
interface=wlan1
ssid=Hotel-Guest
hw_mode=g
channel=6
ieee80211n=1
wmm_enabled=1
```

```config
dhcp-range=10.0.0.50,10.0.0.150,12h
dhcp-option=3,10.0.0.1
dhcp-option=6,10.0.0.1
address=/#/10.0.0.1
```

<mark style="background: #8000E1A6;">Aquí el `address=/#/` sí se quiere</mark>: a diferencia de un MITM silencioso, el objetivo es precisamente que la comprobación de portal cautivo falle y el navegador cautivo se abra solo. El razonamiento sobre cuándo redirigir todo y cuándo no está en [[05 - La infraestructura del AP hostil]].

# El detalle que delata el clon

El portal falso se copia byte a byte, pero hay dos cosas que no se copian:

| Diferencia | Qué la produce |
| ---------- | -------------- |
| **El certificado** | Si el portal legítimo va por HTTPS y el clon no, el navegador avisa |
| **El dominio en la barra** | El clon sirve desde una IP o un nombre distinto |

Un portal legítimo con HTTPS es, en la práctica, la única defensa de usuario contra el clon. <mark style="background: #FFB8EBA6;">Y es la razón por la que muchos portales siguen en HTTP: el fabricante no quiere lidiar con certificados para un nombre que cambia por despliegue</mark>. Un portal en HTTP plano es un hallazgo reportable precisamente por esto, no por el cifrado en sí.

La contramedida completa de la Wi-Fi Alliance para este escenario es **OWE** más **DPP**: la red abierta deja de ser abierta en el aire, y el aprovisionamiento por código QR vincula al cliente con un AP concreto → [[08 - OWE - la arquitectura de Enhanced Open]].

# Lo que no funciona contra OWE

Si la red de invitados ya usa OWE, el evil twin **sigue funcionando** pero cambia de naturaleza: hay que levantar un AP OWE propio, y el cliente se asociará igual porque OWE no autentica al AP.

| Red de invitados | ¿Evil twin viable? |
| ---------------- | ------------------ |
| Abierta | **Trivial** |
| OWE | Sí: el atacante es un extremo válido del DH → [[09 - Reconocimiento y suplantación de OWE]] |
| OWE en modo transición | **Más fácil aún**: basta el BSS abierto → [[10 - OWE en modo transición - el BSSID oculto]] |
| OWE + DPP | No sin el código QR del AP legítimo |

<mark style="background: #FF5582A6;">OWE protege el tráfico frente a terceros pasivos, no frente a un AP falso</mark>. Es un matiz que se explica mal constantemente y que hay que dejar claro en un informe: recomendar OWE cierra la escucha pasiva de [[03 - Secuestro de la sesión de un cliente]], no el evil twin.

# Alcance y evidencia

> [!danger]+ Esto es ingeniería social contra terceros
> En una red de invitados, los usuarios **no son empleados del cliente**: son huéspedes, visitantes o clientes finales. Recoger sus credenciales excede casi siempre lo que un contrato de pentest cubre, y en la UE entra de lleno en el terreno del tratamiento de datos personales.
>
> Lo razonable es acordar un **objetivo controlado**: cuentas de prueba, un grupo de empleados avisado, o la demostración de que el portal se puede clonar **sin** recoger nada real.

| Evidencia que basta sin recoger credenciales | Cómo |
| -------------------------------------------- | ---- |
| El clon se levanta y los clientes se asocian | Log de `hostapd` con MAC y hora |
| El navegador cautivo se abre solo | Captura de pantalla de un dispositivo propio |
| El portal legítimo va por HTTP | Captura del tráfico |
| El portal se puede clonar íntegro | El propio `--create-template` |

<mark style="background: #8000E1A6;">Demostrar que el ataque es posible no requiere ejecutarlo contra personas reales</mark>, y un informe que lo plantea así es más sólido, no menos: la recomendación —HTTPS en el portal, OWE, DPP, y no ofrecer login corporativo en una red de invitados— no depende de haber recogido ni una contraseña.

> [!info]+ Fuentes de esta nota
> Opciones `--create-template`, `--url`, `--captive-portal`, `--portal-template` y los valores de `--auth`, de `core/cli.py` de [`s0lst1c3/eaphammer`](https://github.com/s0lst1c3/eaphammer). Directivas de `hostapd` y de `dnsmasq`, del `hostapd.conf` de hostap 2.12 y de la [página de manual de `dnsmasq`](https://thekelleys.org.uk/dnsmasq/docs/dnsmasq-man.html). OWE: [RFC 8110](https://www.rfc-editor.org/rfc/rfc8110.html). DPP (*Device Provisioning Protocol*, Wi-Fi Easy Connect): especificación de la Wi-Fi Alliance.
