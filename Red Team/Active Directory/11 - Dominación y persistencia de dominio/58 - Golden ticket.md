---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Post-Explotacion
Descripción: "Forjar un TGT arbitrario con el hash de krbtgt: suplantar a cualquiera en todo el dominio y persistir hasta que se rote krbtgt dos veces"
Fecha de actualización: 2026-11-22
Nota previa: "[[57 - Primer de dominación de dominio]]"
Nota siguiente: "[[59 - Silver ticket]]"
Area: "[[AD Dominación de dominio.base|Dominación de dominio]]"
---
---

<mark style="background: #ADCCFFA6;">Un **golden ticket** es un TGT forjado desde cero con la clave de `krbtgt`</mark>. Como `krbtgt` firma todos los TGT del dominio ([[57 - Primer de dominación de dominio]]), quien tiene su clave fabrica un TGT con el PAC que quiera — cualquier usuario, cualquier grupo, con la caducidad que elija. Es suplantación total y persistencia de largo recorrido en una sola técnica.

# Qué necesitas

Tres ingredientes, todos disponibles tras un [[31 - DCSync]] del dominio:

1. La **clave de `krbtgt`**: su hash NT (RC4) o, mejor, su clave **AES-256** (menos detectable).
2. El **SID del dominio** (`whoami /user` sobre cualquier cuenta, o `Get-DomainSID`).
3. El **usuario a suplantar** (típicamente `Administrator`, o uno inventado).

# Forjar e inyectar

Desde **Windows** con mimikatz o Rubeus:

```powershell
# mimikatz — forja e inyecta en memoria (/ptt)
kerberos::golden /user:Administrator /domain:inlanefreight.local /sid:S-1-5-21-... /aes256:<clave AES de krbtgt> /ptt

# Rubeus — equivalente
.\Rubeus.exe golden /aes256:<clave> /user:Administrator /domain:inlanefreight.local /sid:S-1-5-21-... /ptt
```

Desde **Linux** con impacket (genera un `.ccache` que luego usas con `-k`):

```shell-session
$ impacket-ticketer -aesKey <clave AES de krbtgt> -domain-sid S-1-5-21-... -domain inlanefreight.local Administrator
$ export KRB5CCNAME=Administrator.ccache
$ impacket-psexec -k -no-pass inlanefreight.local/Administrator@dc01.inlanefreight.local
```

<mark style="background: #FFB86CA6;">Con el ticket en memoria, eres `Administrator` del dominio para todo</mark>: accedes a cualquier host, vuelcas cualquier credencial, te mueves sin volver a autenticarte.

# Por qué es persistencia

El golden ticket no caduca con el cambio de contraseña de los usuarios —no usa sus claves, usa la de `krbtgt`—. <mark style="background: #FF5582A6;">Solo muere cuando se rota la contraseña de `krbtgt` **dos veces**</mark> (Kerberos conserva la clave anterior para no invalidar tickets en vuelo, así que una sola rotación no basta). Como `krbtgt` casi nunca se rota, un golden ticket forjado hoy puede valer **meses o años**. Esa es su función de persistencia: te sobrevive a ti y a varias limpiezas parciales.

# Inyectar SIDs extra: del dominio al bosque

El PAC del golden ticket admite SIDs adicionales (`/sids:`), y dentro de un bosque el filtrado de SIDs no se aplica. <mark style="background: #8000E1A6;">Añadir el SID de `Enterprise Admins` (`...-519`) del dominio raíz convierte un golden ticket del dominio hijo en control del bosque</mark> — es exactamente el [[55 - Ataque a trust hijo a padre]].

> [!warning]+ OPSEC: el golden "clásico" es ruidoso — usa AES y considera un Diamond
> Dos cosas delatan a un golden ticket forjado a la antigua: si lo haces con el **hash NT** produce un TGT **RC4** anómalo en un dominio AES, y como se forja **de cero** no hay `AS-REQ` previo (la heurística "TGT en uso sin su emisión" lo caza). <mark style="background: #FFB8EBA6;">Forja siempre con la clave **AES-256** (`/aes256`)</mark>, y para sigilo real usa un **Diamond ticket** ([[60 - Diamond y Sapphire tickets]]), que parte de un TGT legítimo. El análisis completo de qué delata cada forjado está en [[69 - Forjado de tickets y su detección]].

> [!info]+ Fuentes
> [Rubeus — golden](https://github.com/GhostPack/Rubeus), [impacket ticketer](https://github.com/fortra/impacket), [ADSecurity — Golden Ticket](https://adsecurity.org/?p=1640). Base criptográfica en [[03 - Kerberos por dentro]]; detección en [[69 - Forjado de tickets y su detección]].
