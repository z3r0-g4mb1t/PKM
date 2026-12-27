---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Modern-Exploitation
Descripción: "Cuando los bypasses básicos fallan porque el filtro resuelve el dominio y comprueba la IP, el DNS rebinding lo derrota explotando que el servidor resuelve el DNS dos veces"
Fecha de actualización: 2026-07-15
Nota previa: "[[01 - Bypasses básicos de filtros SSRF]]"
Nota siguiente: "[[03 - DNS Rebinding para bypass de Same-Origin Policy]]"
Area: "[[DNS Rebinding.base|DNS Rebinding]]"
---

Cuando los [[01 - Bypasses básicos de filtros SSRF|bypasses básicos]] fallan porque el filtro **resuelve** el dominio y comprueba la IP, el DNS rebinding lo derrota explotando que el servidor resuelve el DNS **dos veces**.

# La vulnerabilidad (code review)

*D-Proxy* es un proxy de URLs. Su código:

```python
@app.route('/', methods=['POST'])
def index():
    url = request.form['text']
    parser = urlparse(url).hostname
    info = socket.gethostbyname(parser)               # 1ª resolución (filtro)
    global_check = ipaddress.ip_address(info).is_global
    if info not in BLACKLIST and global_check == True:
        return render_template('index.html', mah_id=requests.get(url).text)  # 2ª resolución (uso)
```

El endpoint `/flag` solo responde a `127.0.0.1`. El fallo: <mark style="background: #FF5582A6;">`socket.gethostbyname` resuelve el dominio para validarlo, y luego `requests.get(url)` lo resuelve **otra vez** para la petición real</mark>. Dos resoluciones = ventana para el rebinding.

# Metodología

1. Usamos un dominio bajo nuestro control (`attacker.htb`) con **TTL muy bajo**.
2. Lo configuramos para resolver a una IP pública inocua (`1.1.1.1`). Damos a D-Proxy `http://attacker.htb/flag`: la 1ª resolución da `1.1.1.1` → `is_global == True` → pasa el filtro.
3. **Rebind**: reconfiguramos `attacker.htb` para que resuelva a `127.0.0.1`.
4. `requests.get` re-resuelve (por el TTL bajo) → ahora `attacker.htb` = `127.0.0.1` → la petición va a `http://127.0.0.1/flag` → obtenemos la flag.

<mark style="background: #FFB86CA6;">El timing debe ser preciso</mark>: el rebind tiene que ocurrir **entre** las dos resoluciones. Para depurarlo en local se simula con `/etc/hosts` (poner `1.1.1.1 ourdomain.htb`, breakpoint antes de `requests.get`, cambiar a `127.0.0.1 ourdomain.htb`, continuar).

# Explotación en la práctica

## Servicio público: rbndr.us

`rbndr.us` genera un dominio que resuelve **aleatoriamente** a una de dos IPs que especificas (en hex). Para `127.0.0.1` (`7f000001`) y `1.1.1.1` (`01010101`):

```text
http://7f000001.01010101.rbndr.us/flag
```

Como alterna al azar, <mark style="background: #FFB8EBA6;">quizá necesites varios intentos</mark> hasta que la 1ª resolución caiga en `1.1.1.1` y la 2ª en `127.0.0.1`. Cómodo pero probabilístico.

## Servidor DNS propio: DNSrebinder

Más fiable: tu propio DNS rogue. Compras un dominio, configuras un registro `NS` apuntando a tu máquina, y lanzas `DNSrebinder`, que devuelve la **1ª** query a una IP y **todas las siguientes** a otra (determinista):

```shell-session
$ sudo python3 dnsrebinder.py --domain attacker.com --rebind 127.0.0.1 --ip 1.1.1.1 --counter 1 --tcp --udp
```

Con `--counter 1`, la 1ª petición a `attacker.com` resuelve a `1.1.1.1` (pasa el filtro) y las posteriores a `127.0.0.1`. Damos `http://attacker.com/flag` y en el log del DNS vemos las dos resoluciones (`1.1.1.1` luego `127.0.0.1`): bypass conseguido.

# Atacar apps internas sin salida a internet

`rbndr.us` requiere que la víctima tenga internet. Si la app interna **no** tiene salida, necesitas un DNS rogue (`DNSrebinder`, `FakeDns`) **y** redirigir el DNS de la víctima hacia él. <mark style="background: #8000E1A6;">Vía típica: comprometer una utilidad de administración que gestione el DNS</mark> (Webmin, PiHole, PRTG, ManageEngine) y cambiar el servidor DNS.

Ejemplo del lab: un **Webmin** en el puerto 10000 con credenciales por defecto (`admin` / en blanco). En *Networking → Network Configuration → Hostname and DNS Client → DNS Servers* ponemos la IP de nuestra máquina (con el DNS rogue). Luego lanzamos `DNSrebinder` y damos `http://attacker.com/flag` a la app: la 1ª resolución pasa el filtro, la 2ª apunta al recurso interno.

> [!warning]+ Requisitos y límites
> El rebinding SSRF exige **dos resoluciones separadas** en el flujo del servidor. Si la app resuelve una sola vez y **reutiliza** (pin) esa IP, no hay ventana. Esa es justamente la mitigación (ver [[04 - Herramientas, detección y prevención de DNS Rebinding|prevención]]). Además, el `Host` header que llega a la app interna es el del dominio atacante, no el esperado — validarlo es otra defensa ([[10 - Bypass de validación del Host Header|Host header attacks]]).

La siguiente sección lleva el rebinding al **navegador**, para saltar la [[03 - DNS Rebinding para bypass de Same-Origin Policy|Same-Origin Policy]] y exfiltrar de redes internas.

## Referencias

- [rbndr.us / rebinder](https://lock.cmpxchg8b.com/rebinder.html) · [DNSrebinder](https://github.com/mogwailabs/DNSrebinder) · [FakeDns](https://github.com/Crypt0s/FakeDns)
- [Singularity of Origin](https://github.com/nccgroup/singularity)
- PortSwigger — [SSRF](https://portswigger.net/web-security/ssrf)
- HTB Academy — *Modern Web Exploitation Techniques* (base, 2023)
