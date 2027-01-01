---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - HTTP/Host-Header
  - Tipo/Deteccion
Descripción: "Cierre operativo del bloque de Host Header: cómo detectarlos con método, con qué herramientas, y cómo prevenirlos a nivel de código"
Fecha de actualización: 2026-12-18
Nota previa: "[[10 - Bypass de validación del Host Header]]"
Nota siguiente: "[[12 - Introducción a Session Puzzling]]"
Area: "[[HTTP Misconfigurations.base|HTTP Misconfigurations]]"
---

Cierre operativo del bloque de Host Header: cómo **detectarlos con método**, con qué **herramientas**, y cómo **prevenirlos** a nivel de código.

# Metodología de detección

1. **¿La app usa el `Host`?** Manda una petición con `Host` (y override headers) modificado a un valor de control y busca dónde aparece: cuerpo, enlaces absolutos (`<script src>`, `<link>`, `action`), cabecera `Location` de un redirect, o —el más valioso— un **email** (reset de contraseña).
2. **Prueba TODAS las override headers**: `X-Forwarded-Host`, `X-Host`, `X-Forwarded-Server`, `Forwarded`, `X-HTTP-Host-Override`, `X-Original-Host`. Y las dos de la misma familia que no tocan el host: `X-Forwarded-For` (IP de origen) y `X-Forwarded-Proto` (esquema). En HTTP/2 y HTTP/3, además, el pseudo-header `:authority` ([[06 - Introducción a los Host Header Attacks|ver la introducción]]).
3. **Si hay validación, atácala** con los [[10 - Bypass de validación del Host Header|bypasses]] (puerto, sufijo/prefijo, representaciones de localhost).
4. **Clasifica el impacto**: reflejo en enlace → [[08 - Password Reset Poisoning|reset poisoning]] o [[09 - Web Cache Poisoning por Host Header|cache poisoning]]; decisión de acceso → [[07 - Bypass de autenticación por Host Header|auth bypass]].

# Arsenal

| Herramienta | Uso |
| - | - |
| **Burp Repeater** | Manipular `Host`/override headers y observar el reflejo. El flujo base |
| **Param Miner** | *Guess headers* prueba automáticamente la lista de override headers y detecta cuáles se reflejan / son unkeyed |
| **ffuf** | Fuzzing del `Host` para [[07 - Bypass de autenticación por Host Header\|auth bypass por IP]] y descubrimiento de vhosts |
| **Interactsh / Burp Collaborator** | Capturar el callback OOB del token de reset o de credenciales |
| **nuclei** | Templates `host-header-injection`, `web cache poisoning` para triage |
| **SecLists** | Wordlists de override headers y de valores localhost/internos |

## `ffuf` sobre el `Host`, bien hecho

El fuzzing del `Host` falla casi siempre por el mismo motivo: <mark style="background: #FF5582A6;">no filtrar bien la respuesta base</mark>. Todos los vhosts inexistentes devuelven lo mismo (el vhost por defecto), así que sin filtro recibes miles de falsos positivos. El procedimiento correcto:

```shell-session
# 1) Línea base: qué devuelve un Host que seguro no existe
$ curl -sS -o /dev/null -w 'status=%{http_code} size=%{size_download}\n' \
      -H 'Host: definitivamente-no-existe-9f3a.htb' http://target.htb/
status=200 size=752

# 2) Filtrar POR TAMAÑO (-fs), no por código: el vhost por defecto suele dar 200
$ ffuf -u http://target.htb/ -w /opt/SecLists/Discovery/DNS/subdomains-top1million-5000.txt \
       -H 'Host: FUZZ.target.htb' -fs 752

# 3) Si el tamaño varía un poco entre respuestas, filtra por nº de palabras o líneas
$ ffuf -u http://target.htb/ -w subdominios.txt -H 'Host: FUZZ.target.htb' -fw 184

# 4) Para el auth bypass por IP interna: generar el rango y fuzzear el Host entero
$ for a in $(seq 0 255); do for b in $(seq 0 255); do echo "192.168.$a.$b"; done; done > ips.txt
$ ffuf -u http://target.htb/admin.php -w ips.txt -H 'Host: FUZZ' -fs 752 -rate 50

# 5) Fuzzear las propias override headers (el vector que más se olvida)
$ ffuf -u http://target.htb/admin.php -w /opt/SecLists/Miscellaneous/web/http-request-headers/http-request-headers-common.txt \
       -H 'FUZZ: 127.0.0.1' -fs 752
```

| Flag | Por qué importa aquí |
| - | - |
| `-fs <n>` | **Filter size**: descarta respuestas de ese tamaño. El filtro que de verdad funciona para vhosts |
| `-fw` / `-fl` | Filtrar por palabras o líneas, cuando el tamaño oscila (timestamps, CSRF tokens) |
| `-mc all` | Mostrar **todos** los códigos; útil en una primera pasada para ver qué devuelve el servidor antes de filtrar |
| `-rate` | <mark style="background: #FFB8EBA6;">Límite de peticiones por segundo. Obligatorio en producción</mark>: una wordlist de 65.536 IPs a toda velocidad es un DoS |
| `-ac` | *Auto-calibration*: ffuf deduce el filtro solo. Cómodo, pero verifica lo que ha decidido |

```shell-session
# Triage automatizado
$ nuclei -tags host-header,cache -u https://target.htb
```

> [!example]+ Del `Host` al SSRF: el salto que multiplica el valor
> Si el `Host` llega a un componente que **hace una petición** con él (un servicio de capturas, un generador de PDF, un webhook, un health check), ya no estás ante un host header attack sino ante un [[01 - Introducción a SSRF|SSRF]]. Señales: una respuesta que tarda cuando pones un host que no resuelve, o un `502` que varía según el valor.
>
> La comprobación es barata: pon tu **Collaborator** o `interactsh` como `Host` / `X-Forwarded-Host` y espera una interacción DNS o HTTP. <mark style="background: #FF5582A6;">Una resolución DNS desde la infraestructura del objetivo ya es un hallazgo</mark>, aunque no consigas leer la respuesta. Los bypasses de validación de [[10 - Bypass de validación del Host Header|la nota anterior]] son literalmente los mismos.

# Prevención (a nivel de código)

**No confíes ciegamente en el `Host`.** Este patrón es vulnerable — <mark style="background: #FF5582A6;">la autorización jamás debe depender del `Host`</mark>:

```php
if (is_local_request($_SERVER['HTTP_HOST'])) {   // ← controlable por el cliente
    echo "Welcome Admin!";
}
```

La fuente de una petición se decide con `$_SERVER['REMOTE_ADDR']` (y reglas de firewall para lo interno), nunca con el `Host`. Y las apps internas **no** deben correr en el mismo servidor que las externas (se alcanzan por vhost brute-forcing).

**Validación por sufijo = vulnerable.** El clásico `str_ends_with` permite el bypass por postfix:

```php
// VULNERABLE: acepta evilvulndomain.htb
function check_host($h) { return str_ends_with($h, get_config_value('domain')); }
```

La corrección: <mark style="background: #FF5582A6;">construir las URLs absolutas **siempre** desde el dominio de **configuración**</mark>, sin tocar el `Host`:

```php
// SEGURO
function create_reset_link($user) {
    $token = generate_reset_token($user);
    return "http://" . get_config_value('domain') . "/pw_reset.php?token=" . $token;
}
```

> [!important] Cuatro reglas que cierran el vector
> - <mark style="background: #ADCCFFA6;">**URLs relativas** siempre que se pueda (inmunes a todo esto)</mark>; absolutas solo cuando es obligatorio (emails), y desde config.
> - **Desactivar override headers** en el servidor/borde.
> - <mark style="background: #FF5582A6;">**Parchear** los bugs de `Host` aunque parezcan inexplotables</mark>: un XSS reflejado vía `Host` "no explotable" se weaponiza con [[09 - Web Cache Poisoning por Host Header|cache poisoning]].
> - **Nunca** confiar en que otro sistema (CDN, proxy) te proteja: la app debe defenderse sola.

```php
// Ejemplo del XSS-por-Host "inexplotable"… hasta que hay caché de por medio
<script src="http://<?php echo $_SERVER['HTTP_HOST'] ?>/test.js"></script>
// Host: 127.0.0.1"></script><script>alert(1)</script><script src="
```

Con esto cierra el bloque de Host Header. El último bloque del módulo, [[12 - Introducción a Session Puzzling|Session Puzzling]], cambia de terreno: de las cabeceras al **estado de sesión** del servidor.

## Referencias

- [PortSwigger — How to prevent Host header attacks](https://portswigger.net/web-security/host-header#how-to-prevent-http-host-header-attacks)
- [SecLists — HTTP header wordlists](https://github.com/danielmiessler/SecLists)
