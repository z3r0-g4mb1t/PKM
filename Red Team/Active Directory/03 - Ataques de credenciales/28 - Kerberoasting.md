---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Explotacion
Descripción: "El ataque de mejor relación esfuerzo/impacto en AD: cualquier usuario autenticado pide un ticket de servicio y lo crackea offline para sacar la clave del SPN"
Fecha de actualización: 2026-12-26
Nota previa: "[[27 - Password Spraying interno]]"
Nota siguiente: "[[29 - AS-REP Roasting]]"
Area: "[[AD Ataques de credenciales.base|Ataques de credenciales]]"
---

<mark style="background: #ADCCFFA6;">El Kerberoasting es, probablemente, el ataque AD con mejor relación esfuerzo/impacto</mark>: cualquier usuario de dominio autenticado —sin privilegios— pide un ticket de servicio (`TGS`) para una cuenta con `SPN`, y ese ticket va cifrado con la clave de larga duración de esa cuenta. <mark style="background: #FFB86CA6;">Lo pides, te lo llevas offline y lo crackeas</mark>. Sin bloqueo de cuenta, sin límite de intentos, sin tocar el servicio real.

> [!tip]+ El lienzo de Kerberos
> Dónde encaja el kerberoasting en el flujo completo, y qué cambia con el fin del RC4 implícito: [[Kerberos - dónde pincha cada ataque.excalidraw|ver el árbol completo]].

# El mecanismo, y por qué el KDC colabora

El usuario pide al KDC un `TGS` para un SPN. El KDC lo devuelve <mark style="background: #FFB8EBA6;">cifrado con la clave derivada de la contraseña de la cuenta que posee ese SPN</mark>, confiando en que solo el servicio podrá descifrarlo. El diseño asume que si descifras el ticket, es porque eres el servicio.

Tres consecuencias que explican todo lo demás:

1. **El KDC no autoriza, solo autentica.** No comprueba si tienes derecho a hablar con ese servicio: eso lo decide el servicio al recibir el ticket. Por eso te lo da a ti.
2. **El servicio nunca se entera.** No hay conexión al host del servicio, no hay log en la aplicación. El único rastro está en el DC.
3. **El cifrado es el único obstáculo**, y es offline. El resto del modelo de seguridad de AD queda fuera de juego.

```mermaid
flowchart LR
    U[Usuario de dominio] -->|TGS-REQ para el SPN| KDC
    KDC -->|TGS cifrado con la clave del servicio| U
    U -->|hashcat offline| P[Contraseña del servicio]
```

El porqué del flujo (TGT, TGS, SPN, claves de larga duración) está construido desde cero en [[04 - Kerberos por dentro]].

# Qué cuentas son **realmente** roasteables

Aquí es donde el material clásico engaña. "Cualquier cuenta con SPN" es cierto y es inútil, porque la mayoría de cuentas con SPN tienen contraseñas que no se crackean jamás:

| Tipo de cuenta | Contraseña | ¿Roasteable en la práctica? |
| --- | --- | --- |
| **Usuario con SPN manual** | La que puso un admin en 2017 | ✅ **El objetivo real** |
| Cuenta de máquina (`HOST/...`) | Aleatoria de 120 caracteres, rotada cada 30 días | ❌ Inútil |
| **gMSA / dMSA** | Aleatoria, gestionada por el DC | ❌ Inútil ([[02 - Dónde viven las credenciales en Windows]]) |
| `krbtgt` | Aleatoria | ❌ Inútil |

<mark style="background: #FF5582A6;">Por eso el filtro lleva `objectCategory=person`</mark>: no es cosmética, es la diferencia entre 400 hashes imposibles y 12 hashes que valen algo. El filtro completo, con la exclusión de cuentas deshabilitadas, está en [[15 - Filtros de alto valor para el atacante]].

Y el criterio de selección dentro de los candidatos: **la fecha del último cambio de contraseña**. Una cuenta de servicio cuya contraseña no se toca desde hace seis años casi siempre precede a la política de complejidad actual.

# Por qué RC4 cae y AES no

No es "AES es más fuerte". Es que la derivación de clave es completamente distinta, y está en los RFC:

- **RC4-HMAC (etype 23)**: la clave *es* el hash NT. RFC 4757 lo dice sin rodeos — `K = MD4(UNICODE(password))`, y «the key used for RC4-HMAC is the same as the existing Windows NT key (NT Password Hash)». <mark style="background: #8000E1A6;">Sin sal y sin iteraciones: cada intento cuesta **un MD4**</mark>.
- **AES (etypes 17/18)**: RFC 3962 deriva la clave con PBKDF2-HMAC-**SHA1** sobre la contraseña y una sal, y «if the string-to-key parameters are not supplied, the value used is 00 00 10 00 (decimal 4,096, indicating 4,096 iterations)». Cada intento cuesta **4096 iteraciones de HMAC-SHA1**, y la sal (dominio + usuario) impide reutilizar tablas.

El propio RFC 3962 explica para qué sirve eso: «the iteration count in PBKDF2 appears to be useful primarily as a constant multiplier for the amount of work required for an attacker using brute-force methods». <mark style="background: #FFB86CA6;">Ese multiplicador es la diferencia entre crackear un diccionario en minutos y en semanas</mark>.

Modos de Hashcat, verificados contra el fichero de ejemplos del repositorio:

| Modo | Nombre | Qué es |
| --- | --- | --- |
| `13100` | *Kerberos 5, etype 23, TGS-REP* | Kerberoasting con RC4 |
| `19600` | *Kerberos 5, etype 17, TGS-REP* | Kerberoasting con AES-128 |
| `19700` | *Kerberos 5, etype 18, TGS-REP* | Kerberoasting con AES-256 |
| `18200` | *Kerberos 5, etype 23, AS-REP* | [[29 - AS-REP Roasting|AS-REP Roasting]] |

Comprueba el etype **antes** de reservar GPU: un `$krb5tgs$23$` es RC4; un `$krb5tgs$18$`, AES-256.

# El etype ya no lo eliges tú (y eso es nuevo de 2026)

> [!danger]+ CVE-2026-20833: el downgrade a RC4 se está acabando
> El truco de toda la vida —pedir el ticket en RC4 aunque el dominio use AES, para crackearlo 4096 veces más rápido— depende de que el KDC acepte emitir RC4 para esa cuenta. **Las actualizaciones de abril de 2026 cambian el valor por defecto**: para una cuenta que no tenga `msds-SupportedEncryptionTypes` definido explícitamente, el KDC pasa a asumir `DefaultDomainSupportedEncTypes` = **AES-SHA1 solo (`0x18`)**, donde antes asumía DES, RC4 y AES. Y desde Windows Server 2025, los DC directamente no emiten TGT en RC4.
> 
> <mark style="background: #FF5582A6;">Consecuencia operativa: contra una cuenta sin `msds-SupportedEncryptionTypes` explícito, pedir RC4 ya no devuelve un ticket — devuelve `KDC_ERR_ETYPE_NOTSUPP` (`0xE`)</mark>, visible como fallo en el `4769`. El downgrade sigue funcionando solo contra cuentas cuyo `msds-SupportedEncryptionTypes` **incluye RC4 de forma explícita** (p. ej. `0x1C` o `0x24`), porque Microsoft «will honor any configuration explicitly set by an administrator» — y esas cuentas abundan, precisamente en el software viejo que es el objetivo típico.
> 
> Es decir: el etype deja de ser una decisión del atacante y pasa a ser **un atributo del objetivo que hay que enumerar antes**. Léelo con `msds-SupportedEncryptionTypes` o, directamente, con el `/stats` de Rubeus. La propia KB de Microsoft es internamente contradictoria sobre si son las actualizaciones de abril o las de julio de 2026 las que activan *Enforcement* de forma programática; el cambio de defecto, en cambio, está claro.

# Ejecución

**Linux, Impacket:**

```shell-session
$ impacket-GetUserSPNs -dc-ip 172.16.5.5 inlanefreight.local/forend            # solo listar
$ impacket-GetUserSPNs -dc-ip 172.16.5.5 inlanefreight.local/forend -request   # pedir todos
$ impacket-GetUserSPNs -dc-ip 172.16.5.5 inlanefreight.local/forend \
      -request-user sqldev -outputfile sqldev.hash                             # uno concreto
```

Sin `-request` solo enumera: nombre, SPN, `pwdLastSet` y `lastLogon`. <mark style="background: #FFB8EBA6;">Esa primera pasada no pide un solo ticket</mark> y ya te dice qué merece la pena — hazla siempre antes de `-request`.

**Windows, Rubeus.** Sus flags no hacen lo que sus nombres sugieren, y confundirlos es la causa habitual de un roast ruidoso e inútil:

```powershell
.\Rubeus.exe kerberoast /stats
.\Rubeus.exe kerberoast /user:sqldev /nowrap /outfile:tgs.hash
.\Rubeus.exe kerberoast /rc4opsec /nowrap
.\Rubeus.exe kerberoast /pwdsetbefore:01-01-2020 /resultlimit:10 /delay:5000 /jitter:30
```

| Flag | Lo que **realmente** hace |
| --- | --- |
| `/stats` | Desglose de cuentas roasteables por etype soportado y por año del último cambio de contraseña — **sin enviar ni una petición de ticket** |
| `/rc4opsec` | **Filtra** a las cuentas *sin* AES habilitado y las roastea con RC4. No fuerza RC4 sobre todas |
| `/aes` | **Filtra** a las cuentas *con* AES en `msDS-SupportedEncryptionTypes` y pide tickets AES |
| `/tgtdeleg` | Obtiene un TGT usable sin elevación — y hace que las cuentas con AES devuelvan **tickets RC4**. Este es el downgrade real |
| `/pwdsetbefore:MM-dd-yyyy` | Solo cuentas cuya contraseña se cambió antes de esa fecha |
| `/delay:` + `/jitter:` | Pausa y aleatoriedad entre peticiones |

<mark style="background: #8000E1A6;">`/stats` es la jugada de apertura correcta</mark>: te da el mapa completo (cuántas cuentas, con qué etype, de qué año) a coste cero de tickets, y con eso decides a cuáles pedir. Desde un Beacon se lanza en memoria con `execute-assembly` ([[07 - Operar AD desde un C2]]).

# Targeted Kerberoasting

Si tienes `GenericWrite`, `GenericAll` o `WriteProperty` sobre `servicePrincipalName` de una cuenta de usuario ([[32 - Tácticas de abuso de ACLs]]), le escribes un SPN cualquiera, la roasteas y lo borras:

```shell-session
$ bloodyAD -d inlanefreight.local -u forend -p Klmcargo2 --host dc01 \
      set object victim servicePrincipalName -v "fake/attacker"
$ impacket-GetUserSPNs -dc-ip 172.16.5.5 inlanefreight.local/forend -request-user victim
$ bloodyAD -d inlanefreight.local -u forend -p Klmcargo2 --host dc01 \
      remove object victim servicePrincipalName
```

<mark style="background: #FF5582A6;">Convierte un permiso de escritura en la contraseña de esa cuenta</mark>, y es de las conversiones más limpias que existen. Pero no es gratis: escribir el SPN genera un **`5136`** (modificación de objeto de directorio) sobre un atributo que casi nunca cambia, y dejarlo puesto es dejar una firma permanente. Bórralo siempre, aunque falle el crackeo.

> [!warning]+ Detección: el volumen y el etype, no la petición
> El `4769` se genera en **cada** emisión de ticket de servicio, también las legítimas — miles al día en un dominio normal. Por eso la detección no es "hay un 4769", sino el patrón:
> - **Muchos SPN distintos desde un mismo usuario** en poco tiempo, sobre todo si ese usuario nunca ha usado esos servicios.
> - **`Ticket Encryption Type 0x17`** en un dominio que emite AES, o un `0xE` (`KDC_ERR_ETYPE_NOTSUPP`) que delata un intento de downgrade rechazado.
> - `Ticket Options 0x40810000`, típico de las peticiones de las herramientas.
> 
> Y la detección de verdad alta en fidelidad no es un evento: es una **cuenta señuelo** con SPN, contraseña fuerte y sin uso real. Nadie pide nunca su ticket; si alguien lo pide, es un roast, sin falsos positivos. <mark style="background: #FFB86CA6;">Asume que un dominio maduro tiene una</mark> — otra razón para usar `/stats` y pedir solo SPN que tengan sentido, en vez de barrer. `Microsoft Defender for Identity` lo detecta de serie. Más en [[66 - Detección y evasión en AD]].

> [!info]+ Fuentes
> Derivación de clave RC4: [RFC 4757 §2](https://www.rfc-editor.org/rfc/rfc4757) (marcado *Historic*, actualizado por RFC 6649). Derivación AES e iteraciones: [RFC 3962 §4 y §8](https://www.rfc-editor.org/rfc/rfc3962). Modos de Hashcat verificados en [hashcat-example-hashes.md](https://github.com/hashcat/hashcat/blob/master/docs/hashcat-example-hashes.md) (rama master). Flags de Rubeus citados del [README de GhostPack/Rubeus](https://github.com/GhostPack/Rubeus). Cambio de etype por defecto: [KB5073381 / CVE-2026-20833](https://support.microsoft.com/help/5073381). Todo consultado el 2026-12-26. La implicación de que el downgrade de `/tgtdeleg` solo sobrevive en cuentas con RC4 explícito es deducción de cruzar la KB con el comportamiento documentado de Rubeus, no una afirmación de ninguna de las dos fuentes.
