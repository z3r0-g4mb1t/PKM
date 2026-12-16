---
tags:
  - Wi-Fi/Enterprise
  - Pentesting/Explotacion
Descripción: "Por qué el spraying horizontal es la única forma sensata de atacar 802.1X online, cómo hacerlo con wpa_supplicant y eapol_test, y qué cuesta en bloqueos y en registros"
Fecha de actualización: 2026-12-16
Nota previa: "[[07 - Reconocimiento de una red WPA2-Enterprise]]"
Nota siguiente: "[[09 - EAP downgrade - enumerar y forzar el método]]"
Area: "[[WPA2.base|WPA2]]"
---

Una red WPA2-PSK tiene **una** contraseña válida. Una red Enterprise tiene tantas combinaciones válidas como empleados, y muchas de ellas son `Verano2026!`. <mark style="background: #ADCCFFA6;">Ese cambio de aritmética es lo que hace del spraying un ataque razonable contra Enterprise y absurdo contra PSK</mark>. El precio es que es el ataque más ruidoso del repertorio Wi-Fi: cada intento genera un `Access-Reject` con nombre de usuario, hora y MAC en los registros del RADIUS.

# Horizontal, no vertical

| | Vertical | **Horizontal (spraying)** |
| - | - | - |
| Patrón | Muchas contraseñas contra **un** usuario | **Una** contraseña contra muchos usuarios |
| Bloqueo de cuenta | Se dispara al tercer o quinto intento | Un intento por cuenta: **no lo dispara** |
| Lo que necesita | Un usuario válido | Una **lista de usuarios** válida |
| Resultado típico | Bloqueo de la cuenta y alerta del SOC | Una o dos credenciales por cada 100-200 cuentas |

La lista de usuarios es el requisito que decide si el ataque es viable, y en Wi-Fi suele salir gratis: si el reconocimiento encontró identidades externas sin anonimizar (`CORP\jdorian`), la lista ya está hecha. Si no, se construye desde OSINT con `username-anarchy` o `linkedin2username` a partir del esquema de nombres observado.

> [!important]+ El spraying de Wi-Fi pega en el mismo sitio que el de AD
> Una red Enterprise que autentica contra Active Directory comparte la política de bloqueo con todo lo demás: Kerberos, SMB, OWA, VPN. <mark style="background: #FF5582A6;">Bloquear 400 cuentas de dominio desde el aparcamiento no es un hallazgo, es un incidente de disponibilidad</mark>. Antes de lanzar nada hay que conocer `lockoutThreshold` y `lockoutObservationWindow` —si se tiene acceso previo— o asumir el caso peor: umbral de 3 y ventana de 30 minutos, es decir, **un intento por cuenta cada 30 minutos** y nada más.

# La herramienta clásica, y su estado real

`air-hammer` (Michael "Wh1t3Rh1n0" Allen, 2016) es la herramienta que todos los temarios citan:

```shell-session
$ ./air-hammer.py -i wlan0 -e CORP-ENT -P 'Verano2026!' -u usuarios.txt -w valid.csv -t 30
```

| Opción | Función |
| ------ | ------- |
| `-P` | **Una** contraseña contra cada usuario de la lista (el modo horizontal) |
| `-p` | Lista de contraseñas por usuario — el modo vertical, el que bloquea cuentas |
| `-t` | Segundos entre intentos. El valor por defecto es **0,5**, inaceptable en un engagement |
| `-s` | Línea por la que reanudar, útil tras un corte |
| `-1` | Parar con la primera credencial válida |

> [!danger]+ `air-hammer` lleva sin un solo commit desde octubre de 2016
> Verificado contra la API de GitHub el 2026-12-16: el último commit del repositorio es del **2016-10-07**. Su shebang es `#!/usr/bin/env python` (Python 2, retirado en 2020) y depende del paquete `pip install wpa_supplicant`, igualmente abandonado. <mark style="background: #FFB8EBA6;">En una Kali de 2026 no arranca sin un entorno Python 2 montado a mano</mark>.
>
> La buena noticia es que no hace falta: lo que la herramienta aporta es un bucle alrededor de `wpa_supplicant`, y eso se escribe en quince líneas de shell sin dependencias.

# El sustituto: `wpa_supplicant` en bucle

```bash
#!/usr/bin/env bash
# Spraying horizontal contra PEAP-MSCHAPv2, una contraseña, N usuarios.
IFACE="wlan0"
SSID="CORP-ENT"
PASS='Verano2026!'
SLEEP=30                       # un intento por cuenta cada 30 s; ajustar a la ventana real

while read -r USER; do
  CONF=$(mktemp)
  cat > "$CONF" <<EOF
ctrl_interface=/run/wpa_supplicant
network={
    ssid="$SSID"
    key_mgmt=WPA-EAP
    eap=PEAP
    identity="$USER"
    password="$PASS"
    phase2="auth=MSCHAPV2"
}
EOF
  timeout 20 wpa_supplicant -i "$IFACE" -c "$CONF" -d 2>&1 \
    | grep -qE "CTRL-EVENT-CONNECTED|EAP authentication completed successfully" \
    && echo "[+] $USER:$PASS"
  rm -f "$CONF"
  sleep "$SLEEP"
done < usuarios.txt
```

Dos detalles que hacen que esto funcione y que las herramientas empaquetadas ocultan:

- **Se busca `EAP authentication completed successfully` en el log de depuración**, no la conexión IP. Un `Access-Accept` seguido de un fallo de DHCP sigue siendo una credencial válida.
- **Sin `ca_cert`**, a propósito: aquí se ataca al RADIUS legítimo, no se suplanta nada, así que validar su certificado no aporta y sólo añade un punto de fallo.

# La vía silenciosa: `eapol_test` contra el RADIUS

Cuando ya se tiene presencia en la red cableada —tras un pivote, o en un assume-breach— no hay ninguna razón para probar credenciales por radio. `eapol_test`, que viene con `wpa_supplicant`, habla **RADIUS directamente** y ejecuta un intercambio EAP completo contra el servidor de autenticación:

```shell-session
$ eapol_test -c peap.conf -a 10.10.10.5 -p 1812 -s 'secreto-radius' -t 10
```

| Opción | Función (según su propia ayuda) |
| ------ | ------------------------------- |
| `-c<conf>` | Fichero de configuración con el bloque `network={}` del suplicante |
| `-a<IP>` | IP del servidor de autenticación (por defecto `127.0.0.1`) |
| `-p<puerto>` | Puerto UDP (por defecto `1812`) |
| `-s<secreto>` | Secreto compartido RADIUS (por defecto, literalmente, `radius`) |
| `-M<MAC>` | MAC de cliente a declarar — permite imitar un dispositivo concreto |
| `-N<attr>` | Añadir atributos RADIUS arbitrarios a la petición |
| `-n` | No esperar claves MPPE (necesario con métodos que no las generan) |

<mark style="background: #8000E1A6;">Requiere el secreto compartido RADIUS, y ese requisito es a la vez la limitación y el hallazgo</mark>: si se ha obtenido de la configuración de un AP, de un backup de controlador o de un fichero de despliegue, eso ya es un hallazgo crítico por sí mismo, porque permite descifrar los atributos MPPE de cualquier sesión capturada y obtener su MSK — ver [[06 - WPA2-Enterprise - la arquitectura que hay que atacar]].

La opción `-M` merece una nota aparte: declarar la MAC de un dispositivo legítimo hace que los registros del RADIUS atribuyan los intentos a ese equipo. Es una técnica de evasión de atribución real y, por eso mismo, algo que hay que declarar explícitamente en el informe y en el *deconfliction* con el cliente.

# Qué deja en los registros

| Sistema | Evidencia que genera cada intento |
| ------- | --------------------------------- |
| **NPS (Windows)** | Evento **6273** (*Network Policy Server denied access*) con usuario, MAC de llamada, política aplicada y código de motivo. Un spraying produce cientos seguidos |
| **FreeRADIUS** | `Login incorrect` en `radius.log`, con `User-Name` y `Calling-Station-Id` |
| **Entra ID / cloud RADIUS** | Registros de inicio de sesión con el código de error del IdP, correlacionados con la identidad y, a menudo, con geolocalización |
| **Controlador WLAN** | Serie de asociaciones y desasociaciones desde la **misma MAC** contra decenas de identidades distintas — la firma más clara |
| **Active Directory** | Evento **4625** en el DC si el backend es AD, y **4740** si alguna cuenta se bloquea |

La firma que delata un spraying de Wi-Fi no es el volumen de fallos: es <mark style="background: #FFB86CA6;">una sola dirección MAC probando muchas identidades distintas</mark>. Rotar la MAC entre intentos (`macchanger -r`) rompe esa correlación a costa de alargar cada intento varios segundos, y es lo único que convierte el ataque en algo que un SOC no detecta de inmediato. Aun así, el pico de `Access-Reject` sigue ahí.

# Cuándo merece la pena, y cuándo no

| Situación | Veredicto |
| --------- | --------- |
| Lista de usuarios obtenida de identidades en claro, sin MFA en Wi-Fi | **Sí**, con una contraseña por ronda y respetando la ventana de bloqueo |
| Sin lista de usuarios fiable | **No**: adivinar usuarios multiplica los fallos sin aumentar la probabilidad de acierto |
| Se sabe que el suplicante no valida certificado | **No**: el evil twin da la credencial sin un solo `Access-Reject` → [[09 - EAP downgrade - enumerar y forzar el método]] |
| EAP-TLS | **No**: no hay contraseña. El objetivo es el certificado → [[11 - EAP-TLS - robar y abusar certificados de cliente]] |
| Engagement sigiloso / red team | **No**. Es el ataque Wi-Fi con peor relación ruido/resultado que existe |

El orden correcto casi siempre es el inverso al que se enseña: **primero se prueba si el cliente valida el certificado**, porque si no lo valida el evil twin entrega credenciales sin generar un solo registro en el RADIUS. El spraying es el recurso de cuando la flota está bien configurada, no el primer paso.

> [!info]+ Fuentes de esta nota
> Opciones y texto de ayuda de `air-hammer`: [README y `air-hammer.py`](https://github.com/Wh1t3Rh1n0/air-hammer) del repositorio original; fecha del último commit (2016-10-07) verificada contra la API de GitHub el 2026-12-16. Opciones de `eapol_test`: función `usage()` de `wpa_supplicant/eapol_test.c` de hostap. Evento 6273 de NPS: documentación de [Network Policy Server de Microsoft](https://learn.microsoft.com/windows-server/networking/technologies/nps/nps-top).
