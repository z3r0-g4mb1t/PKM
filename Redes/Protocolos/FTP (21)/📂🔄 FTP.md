---
tags:
  - Redes
  - Protocolos
Descripción: "FTP (TCP/21 control + canal de datos aparte) es un protocolo de texto de dos canales; entender activo/pasivo y FTPS vs SFTP es lo que separa enumerar de perder el tiempo"
Fecha de actualización: 2026-11-28
Area: "[[Protocolos de red.base|Protocolos de red]]"
---
El **File Transfer Protocol** (`FTP`) es uno de los protocolos de aplicación más antiguos de Internet ([RFC 959](https://datatracker.ietf.org/doc/html/rfc959), 1985) y sigue vivo donde a nadie le ha dado por retirarlo: NAS domésticos, equipamiento industrial, routers, y como canal de *deploy* entre un servidor web y sus desarrolladores. Lo que hay que entender de él no son los comandos —se buscan— sino su **arquitectura de dos canales** y por qué esa arquitectura lo pone en guerra permanente con los firewalls y el NAT.

# Dos canales: control y datos

<mark style="background: #ADCCFFA6;">FTP separa la señalización de la transferencia en dos conexiones TCP distintas</mark>, y esa es su peculiaridad definitoria:

- **Canal de control** (`TCP/21`): el cliente manda comandos de texto (`USER`, `PASS`, `LIST`, `RETR`, `STOR`…) y el servidor responde con **códigos de estado de tres dígitos** (`220` banner, `230` login OK, `331` falta password, `530` login incorrecto, `226` transferencia completa). Esta conexión permanece abierta toda la sesión.
- **Canal de datos**: una conexión *TCP* **nueva por cada transferencia o listado**. No transporta comandos, sólo bytes de fichero o de directorio. Se abre, transfiere y se cierra.

<mark style="background: #FFB86CA6;">Que el listado de un directorio sea una conexión TCP aparte es la raíz de casi todos los dolores de FTP</mark>: hay que negociar *dónde* se abre ese segundo canal, y ahí entra la distinción activo/pasivo.

## Activo vs pasivo — quién llama a quién

| **Modo**                 | **Quién abre el canal de datos**             | **Puerto del servidor**                    | **Rompe con…**                                |
| ------------------------ | -------------------------------------------- | ------------------------------------------ | --------------------------------------------- |
| *Activo*                 | el **servidor** conecta de vuelta al cliente | origen `TCP/20`                            | firewall/NAT **del cliente**                  |
| *Pasivo* (`PASV`/`EPSV`) | el **cliente** conecta al servidor           | puerto **efímero** que anuncia el servidor | firewall **del servidor** si no abre el rango |

- En **modo activo**, el cliente envía `PORT h1,h2,h3,h4,p1,p2` (su IP y puerto codificados en decimal) y el servidor abre la conexión de datos **desde su puerto 20 hacia el cliente**. Como es el servidor quien inicia una conexión entrante hacia el cliente, <mark style="background: #FF5582A6;">cualquier firewall o NAT delante del cliente la bloquea</mark>. El clásico "FTP usa 20 y 21" sólo describe el modo activo.
- En **modo pasivo**, el cliente manda `PASV` (o `EPSV` para *IPv6*) y el servidor responde con un puerto **efímero** a la escucha; el cliente conecta hacia allí. Como todas las conexiones salen del cliente, <mark style="background: #FFB8EBA6;">el pasivo atraviesa el NAT del cliente y es el modo por defecto de cualquier cliente moderno</mark>. <mark style="background: #FF5582A6;">El coste lo paga el servidor</mark>: debe exponer un rango de puertos efímeros.

> [!info]+ El FTP-ALG: por qué tu router "entiende" FTP
> Como el puerto de datos se negocia **en texto dentro del canal de control**, los *NAT* llevan un *Application-Layer Gateway* (`nf_conntrack_ftp` en Linux, "*FTP ALG*" en el router) que **espía los comandos `PORT`/`PASV` y reescribe la IP/puerto** al vuelo para que el pinhole se abra solo. <mark style="background: #8000E1A6;">Esto tiene dos consecuencias ofensivas</mark>: (1) el ALG ha sido históricamente fuente de bugs (abrir pinholes arbitrarios inyectando `PASV` falsos); (2) en cuanto cifras el control con **FTPS**, el ALG deja de ver los comandos y la transferencia se cuelga — por eso FTPS da tanta guerra operativa y mucha gente "lo arregla" desactivando el cifrado.

# FTP ≠ FTPS ≠ SFTP ≠ TFTP

El error de vocabulario más común del principiante. Son cuatro cosas distintas y conviene tenerlas clavadas:

- **FTP** — el de esta nota. Texto plano, dos canales, `TCP/21`. Credenciales y datos **en claro**.
- **FTPS** (FTP over TLS) — <mark style="background: #ADCCFFA6;">el mismo FTP envuelto en TLS</mark>. Dos sabores: *explícito* (`AUTH TLS` sobre el 21, estándar, [RFC 4217](https://datatracker.ietf.org/doc/html/rfc4217)) e *implícito* (TLS directo en `TCP/990`, legado). Sigue siendo FTP con sus dos canales, sólo que cifrados.
- **SFTP** (SSH File Transfer Protocol) — <mark style="background: #FF5582A6;">no tiene nada que ver con FTP</mark>. Es un **subsistema de SSH**, un único canal sobre `TCP/22`, con la autenticación y el cifrado de SSH. Si ves el 22 abierto, el "SFTP" se ataca como [[SSH]], no como FTP.
- **TFTP** — Trivial FTP, `UDP/69`, sin autenticación ni listado. Un protocolo aparte para un nicho (PXE, backups de config de red). Detalle en [[📂🚀 TFTP]].

> [!warning]+ Un "FTP" puede ser FTPS sin avisar
> Muchos servidores anuncian `AUTH TLS`/`AUTH SSL` en la respuesta al comando `FEAT`. Si no negocias TLS cuando el servidor lo ofrece, algunos rechazan el login en claro (`530 Non-anonymous sessions must use encryption`). Enumerar el `FEAT` **antes** de pelearte con el login ahorra tiempo — ver el lado ofensivo en [[04 - FTP|Footprinting de FTP]].

# Autenticación y FTP anónimo

Lo normal es que FTP pida credenciales (`USER`/`PASS`), que viajan en claro. Pero el protocolo contempla el **FTP anónimo**: usuario `anonymous` (o `ftp`) y, por convención, el correo como contraseña —aunque hoy sirve cualquier cosa o nada—. <mark style="background: #FFB86CA6;">El servidor suele enjaular al anónimo en un `chroot` con permisos recortados</mark>, pero una mala config (subida habilitada, raíz compartida con el *webroot*) lo convierte en punto de entrada. El inventario de directivas peligrosas está en [[⚠️⚙️ Ajustes peligrosos]].

# Por qué FTP es una responsabilidad en 2026

<mark style="background: #FFB86CA6;">Todo el tráfico FTP —usuario, contraseña y ficheros— va en claro</mark>: quien tenga posición en la red (ver [[01 - ARP poisoning]] y [[01 - Captura pasiva y sus límites]]) captura credenciales sin tocar el servidor. Sumado a su hostilidad con el NAT, el protocolo está en retirada: lo sustituyen **SFTP**, **HTTPS** y, en empresa, las plataformas de **Managed File Transfer** (MFT) — que son hoy el objetivo *jugoso* de verdad, con fallos preauth explotados en masa (ver [[03 - Ataque a FTP]]). Donde todavía aparece FTP clásico, suele ser por abandono: y el abandono es justo lo que un atacante busca.

> [!info]+ Fuentes
> - [RFC 959](https://datatracker.ietf.org/doc/html/rfc959) (FTP), [RFC 2428](https://datatracker.ietf.org/doc/html/rfc2428) (`EPSV`/`EPRT`, IPv6) y [RFC 4217](https://datatracker.ietf.org/doc/html/rfc4217) (FTP over TLS).
> - Lista de [códigos de retorno FTP](https://en.wikipedia.org/wiki/List_of_FTP_server_return_codes) y de [comandos](https://www.smartfile.com/blog/the-ultimate-ftp-commands-list/).

# Índice
- [[📂🔄 FTP]]
- [[📂🚀 TFTP]]
- 🗃️ **Servidores FTP**:
	- [[📂🖥️🌐 vsFTPd]]
	- [[⚠️⚙️ Ajustes peligrosos]]
- [[04 - FTP|Footprinting de FTP (ofensivo)]]
- [[03 - Ataque a FTP|Ataque a FTP (explotación)]]
