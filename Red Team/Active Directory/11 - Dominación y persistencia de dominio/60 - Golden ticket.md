---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Post-Explotacion
Descripción: "Forjar un TGT arbitrario con el hash de krbtgt: suplantar a cualquiera en todo el dominio y persistir hasta que se rote krbtgt dos veces"
Fecha de actualización: 2026-12-26
Nota previa: "[[59 - Primer de dominación de dominio]]"
Nota siguiente: "[[61 - Silver ticket]]"
Area: "[[AD Dominación de dominio.base|Dominación de dominio]]"
---

<mark style="background: #ADCCFFA6;">Un **golden ticket** es un TGT forjado desde cero con la clave de `krbtgt`</mark>. Como `krbtgt` firma todos los TGT del dominio ([[59 - Primer de dominación de dominio]]), quien tiene su clave fabrica un TGT con el [[05 - El PAC por dentro|PAC]] que quiera — cualquier usuario, cualquier grupo, con la caducidad que elija. Es suplantación total y persistencia de largo recorrido en una sola técnica.

> [!tip]+ El lienzo de Kerberos
> Los cuatro tickets falsos comparados por la clave que necesitan y el rastro que dejan: [[Kerberos - dónde pincha cada ataque.excalidraw|ver el árbol completo]].

# Qué necesitas

Tres ingredientes, todos disponibles tras un [[33 - DCSync]] del dominio:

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

El golden ticket no caduca con el cambio de contraseña de los usuarios —no usa sus claves, usa la de `krbtgt`—. <mark style="background: #FF5582A6;">Solo muere cuando se rota la contraseña de `krbtgt` **dos veces**</mark> — Kerberos conserva la clave anterior para no invalidar tickets en vuelo, y Microsoft lo confirma con un dato concreto: «the password history value for the krbtgt account is **2**». Una sola rotación no basta.

> [!important]+ La ventana de 10 horas: medio día de vida después de que te descubran
> El dato que convierte esto en algo accionable. Microsoft exige esperar entre las dos rotaciones: <mark style="background: #FFB86CA6;">«you must wait **10 hours** between password resets»</mark>, porque son la vida máxima por defecto de los tickets de usuario y de servicio.
>
> Para el defensor es una restricción incómoda; <mark style="background: #8000E1A6;">para ti es una ventana garantizada</mark>: desde que el equipo de respuesta ejecuta la primera rotación hasta que puede ejecutar la segunda pasan como mínimo diez horas, y tu ticket sigue siendo válido todo ese tiempo. Si la organización ha subido la vida máxima de ticket por encima del valor por defecto, la espera obligatoria crece con ella.
>
> Procedencia de las citas y el matiz de que Microsoft lo documenta por motivos de **replicación**, no de tickets forjados: [[59 - Primer de dominación de dominio]]. Como `krbtgt` casi nunca se rota, un golden ticket forjado hoy puede valer **meses o años**. Esa es su función de persistencia: te sobrevive a ti y a varias limpiezas parciales.

> [!important]+ `/oldpac`: el flag que delata contra qué DC estás jugando
> El PAC moderno lleva dos buffers que el de 2021 no tenía. Rubeus los controla con `/oldpac`, que «can be used to **exclude** the new *Requestor* and *Attributes* PAC_INFO_BUFFERs» (el README lo liga a `CVE-2021-42287`).
>
> <mark style="background: #FFB86CA6;">Es un interruptor de compatibilidad hacia atrás, y por eso es un buen diagnóstico</mark>: si tu golden funciona **solo** con `/oldpac`, el DC es anterior al enforcement de octubre de 2022; si funciona sin él, está al día. Forjar con los buffers equivocados es la causa más común de «el golden no me funciona» cuando la clave de krbtgt es correcta.
>
> Un apunte de precisión: el README de Rubeus **no** documenta ningún flag de golden para el *FullPacChecksum*, y dice que esa firma «is included by default in any tickets not secured with the krbtgt key». <mark style="background: #8000E1A6;">Un golden **sí** va firmado con esa clave</mark>, así que la lectura coherente es que no la necesita — pero el README no lo afirma de forma explícita para golden, así que trátalo como inferencia razonable y no como dato citado.

# Inyectar SIDs extra: del dominio al bosque

El PAC del golden ticket admite SIDs adicionales (`/sids:`), y dentro de un bosque el filtrado de SIDs no se aplica. <mark style="background: #8000E1A6;">Añadir el SID de `Enterprise Admins` (`...-519`) del dominio raíz convierte un golden ticket del dominio hijo en control del bosque</mark> — es exactamente el [[57 - Ataque a trust hijo a padre]].

> [!warning]+ OPSEC: el golden "clásico" es ruidoso — usa AES y considera un Diamond
> Dos cosas delatan a un golden ticket forjado a la antigua: si lo haces con el **hash NT** produce un TGT **RC4** anómalo en un dominio AES, y como se forja **de cero** no hay `AS-REQ` previo (la heurística "TGT en uso sin su emisión" lo caza). <mark style="background: #FFB8EBA6;">Forja siempre con la clave **AES-256** (`/aes256`)</mark>, y para sigilo real usa un **Diamond ticket** ([[62 - Diamond y Sapphire tickets]]), que parte de un TGT legítimo. El análisis completo de qué delata cada forjado está en [[71 - Forjado de tickets y su detección]].

> [!info]+ Fuentes
> [Rubeus — golden](https://github.com/GhostPack/Rubeus), [impacket ticketer](https://github.com/fortra/impacket), [ADSecurity — Golden Ticket](https://adsecurity.org/?p=1640). Flags de `golden`, `/oldpac` y la frase sobre el *FullPacChecksum*, citados del [README de Rubeus](https://github.com/GhostPack/Rubeus) v2.3.3 (consultado 2026-12-26). Base criptográfica en [[04 - Kerberos por dentro]]; detección en [[71 - Forjado de tickets y su detección]].
