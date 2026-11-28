---
tags:
  - Redes
  - Protocolos
Descripción: "SMTP de 0: la arquitectura del correo (MUA/MSA/MTA/MDA), sobre vs cabecera (la raíz del spoofing), relay, y el trío anti-suplantación SPF/DKIM/DMARC"
Fecha de actualización: 2026-11-28
Area: "[[Protocolos de red.base|Protocolos de red]]"
---
---

<mark style="background: #ADCCFFA6;">`SMTP` (*Simple Mail Transfer Protocol*, [RFC 5321](https://datatracker.ietf.org/doc/html/rfc5321)) es el protocolo para **enviar** correo</mark>. Sólo envía: la **recuperación** la hacen [[IMAP-POP3|IMAP o POP3]]. Entenderlo de 0 importa porque en SMTP viven dos de los ataques de correo más rentables —enumeración de usuarios y suplantación— y ambos nacen de cómo está diseñado el protocolo.

# La arquitectura del correo

Un correo pasa por varias piezas antes de llegar a un buzón, y cada una tiene su rol:

```text
[MUA] --submission(587)--> [MSA] --relay(25)--> [MTA] ... [MTA] --> [MDA] --> buzón
 Outlook                    servidor salida       servidores de tránsito      |
                                                                       IMAP/POP3 ↓
                                                                             [MUA]
```

- **MUA** (*Mail User Agent*) — el cliente (Outlook, Thunderbird, webmail).
- **MSA** (*Mail Submission Agent*) — recibe el correo del usuario **autenticado** en el puerto de *submission* (587).
- **MTA** (*Mail Transfer Agent*) — el servidor que **enruta** el correo entre dominios, servidor a servidor, por el puerto 25. Postfix, Exim, Sendmail, Exchange.
- **MDA** (*Mail Delivery Agent*) — deposita el correo en el buzón del destinatario.

# Puertos

| Puerto | Uso |
| - | - |
| `TCP 25` | SMTP de **relay** (servidor↔servidor). Los ISP suelen bloquearlo en salida (anti-spam). |
| `TCP 587` | **Submission**: correo de usuarios **autenticados**, con `STARTTLS`. |
| `TCP 465` | SMTPS (TLS implícito desde el inicio). |

<mark style="background: #FFB8EBA6;">`STARTTLS` convierte una conexión en claro en cifrada **tras** el saludo</mark>; sin él (o si se puede suprimir en un MITM), credenciales y correo viajan en texto.

# El protocolo, comando a comando

SMTP es texto plano, por eso se dialoga con `telnet`/`nc`. `EHLO` (ESMTP) lista las **capacidades** del servidor:

| Comando | Función |
| - | - |
| `HELO` / `EHLO` | Saludo (`EHLO` extendido, lista extensiones como `STARTTLS`, `AUTH`, `VRFY`). |
| `MAIL FROM:` | Remitente **del sobre**. |
| `RCPT TO:` | Destinatario **del sobre**. |
| `DATA` | Inicia el mensaje (cabeceras + cuerpo; termina con `.` en línea sola). |
| `VRFY` / `EXPN` | Verifica un usuario / expande una lista de distribución. |

# Sobre vs cabecera: la raíz del spoofing

Esto es lo que un junior no distingue y es **el** concepto del correo. Hay **dos** remitentes/destinatarios en un correo:

- El **sobre** (*envelope*): `MAIL FROM` y `RCPT TO`. Es lo que los MTA usan para **enrutar**. El usuario no lo ve.
- La **cabecera** (dentro de `DATA`): `From:`, `To:`, `Subject:`. Es lo que el cliente **muestra**.

<mark style="background: #FF5582A6;">Nada en el protocolo obliga a que el sobre y la cabecera coincidan</mark>. Puedes poner `MAIL FROM:<cualquiera>` y `From: CEO <ceo@empresa.com>` en el cuerpo: el destinatario ve "CEO". Esa libertad es la **suplantación de correo**, y lo único que la frena es el trío SPF/DKIM/DMARC.

# Relay y open relay

Un MTA acepta correo y lo **reenvía** hacia su destino. Uno bien configurado sólo repite correo de sus propios dominios o usuarios autenticados. <mark style="background: #FFB86CA6;">Un **open relay** repite correo de cualquiera hacia cualquiera</mark> — munición directa para spam y phishing suplantando dominios ajenos.

# SPF, DKIM y DMARC — el trío anti-suplantación

Son registros DNS (`TXT`) que deciden si un correo "de" un dominio es legítimo. De 0:

- **SPF** (*Sender Policy Framework*) — un `TXT` que lista **qué IPs pueden enviar** en nombre del dominio (`v=spf1 ip4:... include:... -all`). El receptor comprueba si la IP que envía está autorizada. <mark style="background: #FFB8EBA6;">SPF valida el dominio del **sobre** (`MAIL FROM`), no el `From:` que ve el usuario</mark> — por eso SPF solo no detiene todo el spoofing.
- **DKIM** (*DomainKeys Identified Mail*) — el servidor emisor **firma** criptográficamente el mensaje; la clave pública está en DNS (`selector._domainkey.dominio`). El receptor verifica la firma → integridad + que el dominio firmante es real.
- **DMARC** (*Domain-based Message Authentication*) — la pieza que lo une: un `TXT` (`_dmarc.dominio`) que exige **alineación** entre el `From:` visible y lo que validan SPF/DKIM, fija una **política** (`p=none` sólo monitoriza, `p=quarantine` a spam, `p=reject` rechaza) e indica a dónde enviar informes.

<mark style="background: #8000E1A6;">Un dominio **sin DMARC**, o con `p=none`, es suplantable</mark>: comprobar la *spoofability* (`dig TXT _dmarc.dominio`) es rutina en todo pentest con componente de phishing.

# Relevancia ofensiva

SMTP filtra **usuarios válidos** (`VRFY`/`EXPN`/`RCPT TO`), un open relay o un DMARC débil habilita **phishing suplantando el dominio**, y los Exchange sin parchear dan RCE. Enumeración en [[08 - SMTP|Footprinting de SMTP]]; ataque (relay, spraying, M365, Exchange) en [[09 - Ataque a servicios de correo]].

> [!info]+ Fuentes
> - [RFC 5321](https://datatracker.ietf.org/doc/html/rfc5321) (SMTP), [RFC 7208](https://datatracker.ietf.org/doc/html/rfc7208) (SPF), [RFC 6376](https://datatracker.ietf.org/doc/html/rfc6376) (DKIM), [RFC 7489](https://datatracker.ietf.org/doc/html/rfc7489) (DMARC).
