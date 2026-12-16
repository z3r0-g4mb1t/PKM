---
tags:
  - Wi-Fi/WPA3
  - Pentesting/Enumeracion
Descripción: "Qué resuelve y qué no resuelve Enhanced Open: el Diffie-Hellman que viaja en la asociación, la derivación real del PMK y por qué no autentica a nadie"
Fecha de actualización: 2026-12-16
Nota previa: "[[07 - Denegación de servicio contra SAE]]"
Nota siguiente: "[[09 - Reconocimiento y suplantación de OWE]]"
Area: "[[WPA3.base|WPA3]]"
---

<mark style="background: #ADCCFFA6;">**OWE** (*Opportunistic Wireless Encryption*, [RFC 8110](https://datatracker.ietf.org/doc/html/rfc8110)) sustituye la red abierta por un Diffie-Hellman anónimo</mark>: cada cliente obtiene un PMK distinto sin introducir nada, y el tráfico deja de ir en claro. La Wi-Fi Alliance lo certifica como **Wi-Fi CERTIFIED Enhanced Open** desde 2018, con AKM `00-0F-AC:18`.

Presentarlo como "emergente" en 2026 está desfasado: lleva ocho años certificado y es **obligatorio en 6 GHz** para redes abiertas. Lo que sí sigue sin entenderse es su límite, y el límite es grande.

# Lo que resuelve, en una frase

El problema real de una red abierta no es que no tenga contraseña: es que **cualquiera con una tarjeta en modo monitor lee el tráfico de todos los demás**. OWE elimina eso sin pedir nada al usuario.

| Amenaza | Red abierta | OWE |
| ------- | ----------- | --- |
| Escucha pasiva del tráfico ajeno | **Trivial** | Imposible: PMK por cliente |
| Inyección en la sesión de otro | Trivial | Imposible |
| Evil twin con el mismo SSID | Trivial | **Igual de trivial** |
| MITM activo desde el AP | Trivial | **Igual de trivial** |

<mark style="background: #FF5582A6;">Las dos últimas filas son el resumen de todo</mark>: OWE no autentica al AP, porque no hay nada con qué autenticarlo. Un atacante que levante un AP con el mismo SSID ejecuta un OWE perfectamente válido con la víctima, y descifra su tráfico porque **él es uno de los dos extremos**.

# Dónde viaja el intercambio

A diferencia de SAE, que usa tramas `Authentication`, OWE mete el Diffie-Hellman en el **Association Request y Response**, dentro de un elemento extendido:

```mermaid
sequenceDiagram
    participant S as STA
    participant A as AP
    S->>A: Authentication (Open System, alg=0)
    A->>S: Authentication (éxito)
    S->>A: Association Request<br/>+ Diffie-Hellman Parameter (grupo, clave pública C)
    A->>S: Association Response<br/>+ Diffie-Hellman Parameter (grupo, clave pública A)
    Note over S,A: ss = DH(C, A)<br/>prk = HKDF-extract(C ‖ A ‖ grupo, ss)<br/>PMK = HKDF-expand(prk, "OWE Key Generation", n)
    Note over S,A: 4-way handshake EAPOL normal con ese PMK
```

<mark style="background: #8000E1A6;">La autenticación 802.11 sigue siendo Open System</mark> (`wlan.fixed.auth.alg == 0`). Eso descoloca a quien busca una trama de "autenticación OWE": no existe. Todo ocurre en la asociación, y el 4-way handshake posterior es idéntico al de WPA2 salvo por el origen del PMK.

# La derivación, verificada

```text
ss   = DH(clave privada propia, clave pública del otro)
hkey = C ‖ A ‖ grupo                     (C = pública de la STA, A = pública del AP, grupo en LE16)
prk  = HMAC-SHA{256,384,512}(ss como clave, hkey como datos)
PMK  = HKDF-expand(prk, "OWE Key Generation", n)
PMKID = Truncate-128(Hash(C ‖ A))
```

El hash depende del grupo, y ésa es una fuente real de fallos de interoperabilidad:

| Grupo | Curva | Hash |
| ----- | ----- | ---- |
| **19** | NIST P-256 | SHA-256 |
| 20 | NIST P-384 | SHA-384 |
| 21 | NIST P-521 | SHA-512 |

> [!warning]+ `owe_ptk_workaround` degrada los grupos fuertes a SHA-256
> Las primeras implementaciones de OWE usaban **SHA-256 para todos los grupos**, incluidos el 20 y el 21. La corrección fue usar el hash correspondiente, pero quedaron clientes desplegados con el comportamiento antiguo. `hostapd` ofrece un parámetro de compatibilidad, y su propia documentación lo califica:
>
> *"This workaround can result in reduced security for groups 20 and 21, but is required for interoperability with older implementations."*
>
> <mark style="background: #FF5582A6;">Con `owe_ptk_workaround=1`, un AP configurado con P-384 o P-521 deriva el PTK con SHA-256 si el cliente lo exige</mark>, anulando la ventaja de haber elegido un grupo fuerte. El grupo 19 no se ve afectado. Es una comprobación de auditoría concreta: si el despliegue presume de P-384, hay que verificar que el *workaround* está apagado.

# El PMKID de OWE sí es un dato útil

`PMKID = Truncate-128(Hash(C | A))` es función de **las dos claves públicas de la sesión**, no de ningún secreto a largo plazo. No se puede crackear. Pero sirve para otra cosa:

OWE admite **PMKSA caching**: un cliente que vuelve presenta el PMKID de una sesión anterior y se salta el Diffie-Hellman. En el log de `hostapd` aparece como `OWE: Using PMKSA caching`. <mark style="background: #FFB8EBA6;">Eso significa que el PMKID de OWE funciona como identificador estable de "este cliente ya estuvo aquí"</mark>, y por tanto es un dato de rastreo: correlaciona visitas del mismo dispositivo aunque rote la MAC, si la caché sobrevive a la rotación.

# Configuración mínima de un AP OWE

```config
interface=wlan1
ssid=WiFi-Invitados
hw_mode=g
channel=6

wpa=2
wpa_key_mgmt=OWE
rsn_pairwise=CCMP
ieee80211w=2
owe_groups=19 20 21
```

| Parámetro | Nota |
| --------- | ---- |
| `wpa_key_mgmt=OWE` | Lo que define Enhanced Open |
| `ieee80211w=2` | **PMF obligatorio**, igual que en SAE |
| `owe_groups` | Si se omite, se habilitan **todos los que soporte la librería** (19, 20 y 21 con OpenSSL). Al contrario que `sae_groups`, que por defecto sólo habilita el 19 |

> [!important]+ La asimetría de los valores por defecto
> `sae_groups` sin configurar habilita **sólo el grupo 19**; `owe_groups` sin configurar habilita **todos los soportados**. Es exactamente la inversa de lo que se supondría, y está documentado así en `hostapd.conf`. Para un atacante, la consecuencia es que una negociación OWE tiene margen de elección de grupo que una SAE no tiene.

# Lo que hay que decirle al cliente

| Si el cliente dice… | La respuesta precisa |
| ------------------- | -------------------- |
| "Con OWE la red de invitados es segura" | Es **confidencial frente a terceros**, no autenticada. El evil twin sigue funcionando igual |
| "Es mejor que poner una contraseña compartida" | Para confidencialidad, sí. Para autenticación, una PSK conocida por todos tampoco autentica |
| "No hace falta portal cautivo" | OWE y el portal son ortogonales: el portal sigue haciendo falta si hay condiciones de uso |
| "Lo tenemos en modo transición por compatibilidad" | <mark style="background: #FFB86CA6;">Entonces hay un BSS abierto gemelo emitiendo</mark> → [[10 - OWE en modo transición - el BSSID oculto]] |

La única defensa real contra el evil twin en una red sin credenciales es **no tener una red sin credenciales**: SAE-PK con contraseña pública, o 802.1X con certificado. Es una recomendación incómoda y es la correcta.

> [!info]+ Fuentes de esta nota
> Derivación del PMK y del PMKID tomadas literalmente de los comentarios y el código de `owe_process_assoc_req()` en [`src/ap/ieee802_11.c`](https://github.com/sensepost/hostapd-mana/blob/2.12/src/ap/ieee802_11.c) de hostap 2.12: `/* PMKID = Truncate-128(Hash(C | A)) */`, el orden `C ‖ A ‖ group` del `hkey`, el reparto de hash por grupo y `/* PMK = HKDF-expand(prk, "OWE Key Generation", n) */`. Bloques de `owe_groups` y `owe_ptk_workaround` citados de [`hostapd/hostapd.conf`](https://github.com/sensepost/hostapd-mana/blob/2.12/hostapd/hostapd.conf), de donde sale también la diferencia de valores por defecto frente a `sae_groups`. AKM `00-0F-AC:18` de `src/common/wpa_common.h` (`RSN_AUTH_KEY_MGMT_OWE`). Definición del protocolo, [RFC 8110](https://datatracker.ietf.org/doc/html/rfc8110).
