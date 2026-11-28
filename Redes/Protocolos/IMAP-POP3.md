---
tags:
  - Redes
  - Protocolos
Descripción: "IMAP vs POP3 de 0: filosofía online/offline, puertos y TLS, el modelo de comandos, la fuga de info por NTLM y por qué siguen siendo superficie de spraying"
Fecha de actualización: 2026-11-28
Area: "[[Protocolos de red.base|Protocolos de red]]"
---
---

`IMAP` y `POP3` son los protocolos para **recuperar** correo de un buzón (frente a [[SMTP]], que lo envía). Difieren en filosofía, y la diferencia marca qué botín dan:

- <mark style="background: #ADCCFFA6;">**IMAP** (*Internet Message Access Protocol*, [RFC 9051](https://datatracker.ietf.org/doc/html/rfc9051)) gestiona el correo **online, en el servidor**</mark>: carpetas jerárquicas, estado sincronizado entre varios dispositivos, el cliente es sólo una vista. El correo **vive en el servidor** → con credenciales lees todo el histórico y todas las carpetas.
- <mark style="background: #ADCCFFA6;">**POP3** (*Post Office Protocol v3*, [RFC 1939](https://datatracker.ietf.org/doc/html/rfc1939)) sólo **lista, descarga y borra**</mark>. Clásicamente baja el correo al cliente y lo elimina del servidor; sin carpetas, sin sincronización.

# Puertos y TLS

| Protocolo | Texto plano | Sobre TLS |
| - | - | - |
| IMAP | `TCP 143` | `TCP 993` (IMAPS) |
| POP3 | `TCP 110` | `TCP 995` (POP3S) |

<mark style="background: #FF5582A6;">En los puertos en claro (143/110) credenciales y correo viajan sin cifrar</mark> → capturables pasivamente en la red local. Los servidores serios fuerzan TLS (993/995) o `STARTTLS` (que eleva la conexión 143/110 a cifrada tras el saludo). Como en SMTP, si `STARTTLS` no es obligatorio, un MITM puede suprimirlo y forzar el login en claro.

# El modelo de comandos

**POP3** es mínimo y secuencial (un estado detrás de otro):

| Comando | Función |
| - | - |
| `USER` / `PASS` | Autenticación. |
| `STAT` / `LIST` | Nº de mensajes / listado. |
| `RETR n` / `DELE n` / `QUIT` | Descarga / marca borrado / cierra. |

**IMAP** antepone una **etiqueta** a cada comando (para parear respuestas en una sesión concurrente) y mantiene estado en el servidor:

| Comando | Función |
| - | - |
| `a LOGIN user pass` | Autenticación. |
| `a LIST "" *` | Lista todas las carpetas. |
| `a SELECT INBOX` | Selecciona un buzón. |
| `a FETCH n body[]` | Recupera un mensaje completo. |

# La fuga de información por NTLM

Un detalle que da reconocimiento gratis: si el servidor IMAP/POP3 (típicamente Exchange) ofrece autenticación **NTLM** (`AUTH NTLM`/`AUTHENTICATE NTLM`), responde al primer mensaje NTLM con un *challenge* que **incluye en claro** el nombre de dominio, el hostname NetBIOS, el FQDN y la versión del SO. <mark style="background: #FFB86CA6;">Es información interna de AD servida sin autenticar</mark>, exactamente lo que extraen los scripts `imap-ntlm-info`/`pop3-ntlm-info` de Nmap.

# Por qué siguen importando: basic auth y spraying

IMAP/POP3 arrastran **autenticación básica** (usuario+contraseña directos), sin MFA ni los controles de la autenticación moderna. <mark style="background: #8000E1A6;">Por eso son una superficie de *password spraying* preferente</mark>: donde la web (OWA) exige MFA, el endpoint IMAP/POP3 legacy a veces no, y una contraseña válida entra directa. Microsoft **deshabilitó la autenticación básica en Exchange Online** (completado en 2023, empujando a OAuth 2.0), pero sigue habilitada en **Exchange on-premises**, servidores Dovecot/Courier y multitud de *appliances* — comprueba siempre si el endpoint acepta basic auth antes de descartar el vector.

# Relevancia ofensiva

El buzón es un tesoro: <mark style="background: #8000E1A6;">contraseñas, información interna y contexto para pivotar</mark>. Sin TLS, las credenciales se capturan pasivamente; con credenciales, se lee todo (IMAP da el histórico completo). La interacción (`openssl`/`curl`), la fuga NTLM y la fuerza bruta se tratan en [[09 - IMAP-POP3|Footprinting de IMAP/POP3]] y [[09 - Ataque a servicios de correo]].
