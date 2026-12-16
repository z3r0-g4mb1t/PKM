---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Brute-Forcing
Descripción: "Medusa es el primo de Hydra: cracker de logins paralelo, modular y rápido, fuerte en multi-host y servicios de red"
Fecha de actualización: 2026-12-10
Nota previa: "[[03 - Hydra]]"
Nota siguiente: "[[05 - ffuf y Burp Intruder para login]]"
Area: "[[Brute Forcing.base|Brute Forcing]]"
---

<mark style="background: #ADCCFFA6;">`Medusa` es el primo de [[03 - Hydra|Hydra]]: cracker de logins paralelo, modular y rápido.</mark> Hace lo mismo con flags distintos. Importa conocer los dos porque cada uno falla en cosas distintas, y porque para formularios web ambos quedan por detrás de [[05 - ffuf y Burp Intruder para login|ffuf y Burp Intruder]] en cuanto hay tokens de por medio. El fuerte de Medusa es el **multi-host** y los servicios de red.

# Sintaxis de Medusa

```shell-session
$ medusa [opciones_target] [opciones_credenciales] -M módulo [opciones_módulo]
```

| Flag | Función |
| - | - |
| `-h HOST` / `-H file` | Un objetivo / lista de objetivos |
| `-u USER` / `-U file` | Un usuario / lista |
| `-p PASS` / `-P file` | Una contraseña / wordlist |
| `-M módulo` | `ssh`, `ftp`, `http`, `web-form`, `rdp`... |
| `-m "OPCIÓN"` | Opción específica del módulo |
| `-t N` | Logins en paralelo |
| `-f` / `-F` | Parar al primer acierto (host / global) |
| `-n PORT` | Puerto no estándar |
| `-e ns` | Probar password vacía (`n`) y password = usuario (`s`) |

<mark style="background: #FF5582A6;">`-e ns` es un chequeo de 10 segundos que vale oro</mark>: detecta cuentas con contraseña vacía o igual al usuario antes de lanzar ninguna wordlist. Primer disparo en cualquier servicio.

```shell-session
$ medusa -h IP -n PORT -u sshuser -P 2023-200_most_used_passwords.txt -M ssh -t 3
ACCOUNT FOUND: [ssh] Host: IP User: sshuser Password: 1q2w3e4r5t [SUCCESS]
```

`-M ssh` adapta el ataque al handshake de [[SSH]]; `-t 3` lanza tres logins en paralelo. <mark style="background: #FFB8EBA6;">Subir `-t` acelera pero dispara la detección y el throttling del servicio</mark> — contra producción, mantenlo bajo.

Para login web, el módulo `web-form`:

```shell-session
$ medusa -h www.example.com -U users.txt -P passwords.txt \
    -M web-form -m FORM:"username=^USER^&password=^PASS^:F=Invalid"
```

# Hydra vs. Medusa

| | `Hydra` | `Medusa` |
| - | - | - |
| Multi-host | `-M targets.txt` | `-H` (más natural y rápido) |
| Login web | `http-post-form` (cómodo) | `web-form` (más verboso) |
| Estabilidad threads | A veces falsos negativos a `-t` alto | Más estable en paralelo |
| Tokens CSRF | No los gestiona | Tampoco |

<mark style="background: #FFB8EBA6;">La elección rara vez importa: ambos sirven para protocolos de red y formularios simples.</mark> El problema es que **ninguno** de los dos sabe leer un token `CSRF` rotativo ni seguir un flujo de varios pasos, que es justo lo que tiene cualquier login web moderno — de ahí el salto a ffuf/Burp de la [[05 - ffuf y Burp Intruder para login|nota siguiente]].

# Donde Medusa gana: multi-host en pivoting

El valor diferencial de Medusa aparece **después** de comprometer el primer host. Con `-H servers.txt` barre una misma credencial contra muchas máquinas a la vez, probando reutilización en la fase de [[00 - Introducción al pivoting y los túneles|pivoting]] interno:

```shell-session
$ medusa -H internal_hosts.txt -u administrator -p 'Winter2026!' -M ssh -F
```

El `-F` para al primer acierto **global** (no por host), así que en cuanto una máquina acepta la credencial reutilizada, Medusa se detiene y la reporta.

## Ejemplo multi-protocolo: FTP

Tras identificar un servidor [[📂🔄 FTP|FTP]] y deducir el usuario (p. ej. una carpeta `ftpuser` en `/home` sugiere ese nombre), el módulo `ftp` fuerza su autenticación:

```shell-session
$ medusa -h 127.0.0.1 -u ftpuser -P 2023-200_most_used_passwords.txt -M ftp -t 5

GENERAL: Parallel Hosts: 1 Parallel Logins: 5
GENERAL: Total Users: 1
GENERAL: Total Passwords: 197
...
ACCOUNT FOUND: [ftp] Host: 127.0.0.1 User: ftpuser Password: <found> [SUCCESS]
GENERAL: Medusa has finished.
```

Con la contraseña, la conexión es directa:

```shell-session
$ ftp ftp://ftpuser:<FTPUSER_PASSWORD>@127.0.0.1
```

<mark style="background: #8000E1A6;">Esta es la vocación real de Medusa</mark>: barrer servicios de red (SSH, FTP, RDP, BBDD) en una o muchas máquinas, no pelearse con formularios web modernos. Para eso, la nota siguiente.

> [!info]+ Fuentes
> - [Medusa — repositorio oficial (jmk-foofus)](https://github.com/jmk-foofus/medusa)
> - [SecLists — Passwords](https://github.com/danielmiessler/SecLists/tree/master/Passwords)
