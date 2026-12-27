---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Modern-Exploitation
Descripción: "Antes del DNS rebinding, estos son los bypasses básicos de filtros SSRF — la primera línea de ataque, y el contexto que hace necesario el rebinding cuando fallan"
Fecha de actualización: 2026-07-15
Nota previa: "[[00 - Introducción a DNS Rebinding]]"
Nota siguiente: "[[02 - DNS Rebinding para bypass de filtros SSRF]]"
Area: "[[DNS Rebinding.base|DNS Rebinding]]"
---

Antes del [[02 - DNS Rebinding para bypass de filtros SSRF|DNS rebinding]], estos son los bypasses **básicos** de filtros [[00 - Introducción a los ataques server-side|SSRF]] — la primera línea de ataque, y el contexto que hace necesario el rebinding cuando fallan. El ejemplo: una app *Webshot* que hace capturas de URLs que le damos, con un endpoint `/debug` accesible **solo** desde `127.0.0.1`.

# El SSRF base

*Webshot* abre la URL en un Chrome headless y devuelve la captura. El endpoint `/debug` comprueba `request.remote_addr != '127.0.0.1'`. No podemos falsear nuestra IP de origen, pero <mark style="background: #FFB86CA6;">sí podemos pedirle a Webshot que se visite a **sí mismo**</mark>: si le damos `http://<webshot>/debug`, la petición sale de la propia máquina (`127.0.0.1`) → acceso concedido, y la captura nos muestra la página de debug. Ese es el SSRF: coaccionar al servidor a pedir un recurso interno.

El filtro inicial solo restringe el **esquema** (`http`/`https`, para que no usemos `file://`), pero no el dominio/IP. A partir de aquí, los desarrolladores "mejoran" el filtro y nosotros lo saltamos.

# Filtro 1: bloquear `localhost` / `127.0.0.1` por string

```python
def check_domain(domain):
    if 'localhost' in domain: return False
    if domain == '127.0.0.1': return False
    return True
```

Bloquea las dos cadenas literales. Pero <mark style="background: #FF5582A6;">hay muchísimas formas de representar la IP de loopback</mark>:

| Representación | Ejemplo |
| - | - |
| Bloque loopback | `127.0.0.0` – `127.255.255.255` |
| IP abreviada | `127.1` |
| IP alargada | `127.000000000000000.1` |
| Todo ceros | `0.0.0.0`, o simplemente `0` |
| Decimal | `2130706433` |
| Octal | `0177.0000.0000.0001` |
| Hexadecimal | `0x7f000001` |
| IPv6 loopback | `::1` (o `0:0:0:0:0:0:0:1`) |
| IPv4 mapeada a IPv6 | `::ffff:127.0.0.1` |

Cualquiera pasa el filtro y apunta a la máquina local. Estas representaciones son <mark style="background: #FFB8EBA6;">el primer intento contra cualquier blacklist de IP</mark>, aquí y en cualquier SSRF.

# Filtro 2: parsear la IP y bloquear rangos privados

```python
ip = ipaddress.ip_address(domain)
if ip in ipaddress.ip_network('127.0.0.0/8'): return False
if ip in ipaddress.ip_network('10.0.0.0/8'): return False
# ... 172.16/12, 192.168/16, 0.0.0.0/8
```

Ahora parsea la IP y bloquea los rangos internos. Pero solo actúa si le pasamos una **IP**; un **dominio** que resuelva a una IP interna pasa el filtro. Podemos registrar un dominio propio apuntando a `127.0.0.1`, o abusar de uno existente como <mark style="background: #FFB86CA6;">`localtest.me`, que ya resuelve a `127.0.0.1`</mark>:

```shell-session
$ nslookup localtest.me
Name:   localtest.me
Address: 127.0.0.1
```

(Otros clásicos: `*.nip.io`, `*.sslip.io`, que resuelven a la IP embebida en el propio nombre.)

# Filtro 3: resolver el dominio y comprobar la IP

```python
ip = socket.gethostbyname(domain)   # resuelve el dominio
ip = ipaddress.ip_address(ip)
# ... comprueba rangos internos, devuelve False por defecto
```

Ahora resuelve el dominio **antes** de decidir, y falla por defecto. Pero <mark style="background: #FF5582A6;">no contempla los redirects HTTP</mark>, que el Chrome headless **sigue**. Alojamos en nuestro servidor un redirect al endpoint interno:

```php
<?php header('Location: http://127.0.0.1/debug'); ?>
```

```shell-session
$ php -S 0.0.0.0:80
```

Le damos a Webshot la URL de nuestro servidor: el filtro resuelve **nuestro** dominio (IP pública, pasa), pero Chrome sigue el `302` hacia `127.0.0.1/debug`. Bypass conseguido.

> [!warning]+ Por qué prevenir SSRF es difícil
> Bloquear redirects rompe apps legítimas, y aunque bloquees los HTTP `3xx`, quedan **otras** vías de redirect (JavaScript, `<meta http-equiv="refresh">`). Habría que deshabilitar JS en el Chrome headless y limpiar los meta-refresh del HTML antes de renderizar. <mark style="background: #8000E1A6;">La lección: no implementes tus propios controles SSRF</mark>. La defensa robusta es de **red**: reglas de firewall que impidan que el sistema Webshot conecte con la app interna. Y aun así, si el filtro sobrevive, cae con [[02 - DNS Rebinding para bypass de filtros SSRF|DNS rebinding]].

Estas técnicas y su arsenal completo están en el módulo de [[05 - Evasión de defensas SSRF|Evasión de defensas SSRF]]. La siguiente sección monta el rebinding para cuando todo lo anterior falla.

## Referencias

- HackTricks — [SSRF URL bypass](https://book.hacktricks.xyz/pentesting-web/ssrf-server-side-request-forgery/url-format-bypass)
- PayloadsAllTheThings — [SSRF](https://github.com/swisskyrepo/PayloadsAllTheThings/tree/master/Server%20Side%20Request%20Forgery)
- [nip.io](https://nip.io/) · [localtest.me](https://readme.localtest.me/)
- HTB Academy — *Modern Web Exploitation Techniques* (base, 2023)
