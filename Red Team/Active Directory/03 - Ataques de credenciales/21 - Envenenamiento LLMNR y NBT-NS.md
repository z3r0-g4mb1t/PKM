---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Explotacion
Descripción: "El envenenamiento de LLMNR/NBT-NS suele ser el primer ataque que da credenciales sin tener ninguna"
Fecha de actualización: 2026-12-29
Nota previa: "[[20 - Arsenal de enumeración LDAP]]"
Nota siguiente: "[[22 - Coerción de autenticación]]"
Area: "[[AD Ataques de credenciales.base|Ataques de credenciales]]"
---

<mark style="background: #ADCCFFA6;">El envenenamiento de LLMNR/NBT-NS suele ser el primer ataque que da credenciales sin tener ninguna</mark>. Cuando un host Windows no resuelve un nombre por DNS, cae en protocolos de *broadcast* heredados preguntando a toda la red "¿quién es `FILESRV01`?". Un atacante en el mismo segmento responde <mark style="background: #FFB86CA6;">"yo soy", y la víctima se autentica contra él</mark>, entregando su respuesta `NetNTLM`.

# Los tres protocolos, que no son intercambiables

| Protocolo | Puerto | Estado en 2026 |
| --- | --- | --- |
| **LLMNR** | UDP 5355 | Activo por defecto; **el primero que desactivan** por GPO |
| **NBT-NS** | UDP 137 | Activo por defecto; se desactiva por adaptador, así que sobrevive en equipos mal provisionados |
| **mDNS** | UDP 5353 | Activo por defecto y <mark style="background: #FF5582A6;">el que casi nadie desactiva</mark>, porque lo necesitan impresoras, Chromecast y descubrimiento de dispositivos |

Esa última fila es la que importa operativamente. Un dominio con higiene desactiva LLMNR y NBT-NS por GPO y da el problema por cerrado; **mDNS sigue ahí**, y en builds recientes de Windows 11 se consulta incluso antes que LLMNR en el orden de resolución. Si Responder no captura nada, mira qué protocolo está respondiendo antes de concluir que el vector está muerto.

```mermaid
sequenceDiagram
    participant V as Víctima
    participant N as Red (broadcast)
    participant A as Atacante
    V->>N: DNS ¿FILESRV01? (falla)
    V->>N: LLMNR / NBT-NS / mDNS ¿quién es FILESRV01?
    A->>V: ¡Soy yo! (envenenamiento)
    V->>A: Autenticación NetNTLMv2
    A->>A: Capturar → crackear o relay
```

Ocurre constantemente sin que nadie haga nada raro: erratas al teclear una ruta UNC, unidades mapeadas a servidores retirados, y sobre todo **WPAD** — cada navegador que arranca busca `wpad` y, si no hay registro DNS, lo pregunta a gritos.

# Responder, bien configurado

```shell-session
$ sudo responder -I ens224 -A        # solo escuchar, no envenenar
$ sudo responder -I ens224           # envenenar y capturar
```

Los hashes quedan en `/usr/share/responder/logs/` y se crackean con Hashcat en modo `5600`. Pero lo que separa una sesión productiva de una que quema la posición está en `Responder.conf`, no en la línea de comandos:

> [!danger]+ Si vas a relayear, **apaga** los servidores de Responder
> Es el error que se repite en todos los laboratorios y rompe el ataque en silencio. `ntlmrelayx` necesita escuchar en **445** y **80**; Responder, por defecto, ya los tiene ocupados con sus propios servidores falsos. <mark style="background: #FF5582A6;">Si los dejas activos, Responder captura el hash (que quizá no puedas crackear) en lugar de dejar que `ntlmrelayx` lo retransmita</mark> (que no necesitas crackear). En `Responder.conf`:
> 
> ```text
> SMB = Off
> HTTP = Off
> ```
> 
> Así Responder solo hace de envenenador —que es lo único que `ntlmrelayx` no sabe hacer— y le pasa las víctimas.

> [!warning]+ `-A` no es paranoia: es cómo no delatarte el primer minuto
> Responder responde a **todo** nombre que se pregunte, incluidos los que no existen. Esa es exactamente la *honeypot query* con la que se detecta: un host que pregunta por `asdkjhasd123` y recibe respuesta ha encontrado un envenenador, sin falsos positivos. <mark style="background: #FFB8EBA6;">Arranca siempre en `-A` para ver qué se pregunta en la red</mark>, y solo entonces decide si envenenar — y, en un engagement sigiloso, acota a qué responde con las claves `RespondTo`, `RespondToName`, `DontRespondTo` y `DontRespondToName` de `Responder.conf` en vez de responder a todo ([[01 - Responder.conf - servidores, targeting y modo Kerberos|configuración de Responder]]).

Desde Windows el equivalente es **`Inveigh`**; la versión viva es `InveighZero` (C#), la original en PowerShell está obsoleta.

# Lo que capturas vale aunque no lo craquees

Una respuesta `NetNTLMv2` trae, en claro, el **nombre de usuario, el dominio y el nombre del host** de la víctima. <mark style="background: #8000E1A6;">Aunque la contraseña sea infranqueable, acabas de obtener usuarios válidos, la convención de nombres y el mapa de quién trabaja desde dónde</mark> — insumo directo para [[26 - Construir la lista de usuarios objetivo]]. Nunca es una sesión perdida.

# Crackear… o mejor, retransmitir

1. **Crackear** el `NetNTLMv2` offline (`-m 5600`). Depende de que la contraseña sea débil, y contra una cuenta de servicio o un admin con gestor de contraseñas no va a pasar.
2. **Retransmitir (`relay`)**: si el destino <mark style="background: #FF5582A6;">no exige *SMB signing*</mark>, `ntlmrelayx.py` reenvía la autenticación a otro host y ejecuta código o vuelca la SAM **sin crackear nada**.

```shell-session
$ impacket-ntlmrelayx -tf targets.txt -smb2support
```

El `targets.txt` sale de la columna `signing:False` del barrido de [[09 - Enumeración inicial del dominio]]. Combinado con `mitm6` (secuestro de DNS vía IPv6, casi siempre desatendido) forma el combo de *credential access* más potente contra un AD por defecto. El relay como técnica —la matriz de firma SMB/LDAP, los bypass de 2026, ESC8— tiene nota propia en [[23 - NTLM Relay]]; y cuando no cae nada solo, se **fuerza** la autenticación con [[22 - Coerción de autenticación]].

> [!info]+ NetNTLMv2 no es un hash NTLM
> Lo capturado es una respuesta *challenge/response*, **no** el hash NT. No sirve para [[15 - Pass the Hash (PtH)|Pass-the-Hash]]: o lo crackeas o lo relayeas. El porqué criptográfico —por qué no es invertible ni reenviable a voluntad— está en [[03 - NTLM por dentro]], que además explica el caso especial de **NetNTLMv1**: ahí sí se recupera el hash NT completo, y por eso `--disable-ess`, cuyo propio texto de ayuda reza «Disable Extended Session Security. (NTLMv1 downgrade)», sigue mereciendo la pena cuando el cliente lo acepta. Ojo con confundirlo: `--lm` es otra cosa —«Force LM hashing downgrade. (for Windows XP/2003)»— y hoy casi nunca aplica ([[02 - Downgrades, WPAD y DHCP con Responder|downgrades de Responder]]).

> [!warning]+ Qué ve el defensor
> Tres detecciones, de menos a más fiable: el **volumen** de autenticaciones hacia un host que no es un servidor; las **honeypot queries** descritas arriba, que son determinantes y triviales de desplegar; y `Microsoft Defender for Identity`, que marca el envenenamiento de resolución de nombres de serie. Añade que tu host empieza a recibir conexiones SMB entrantes, algo que una estación de trabajo normal no hace jamás. <mark style="background: #FFB86CA6;">Asume que si la red tiene NDR o MDI, envenenar te pone en el radar en minutos</mark>: úsalo pronto, con objetivo, y ten lista la siguiente fase antes de encenderlo. Opsec y telemetría en [[66 - Detección y evasión en AD]].

> [!info]+ El procedimiento completo
> Dónde encaja este ataque en la secuencia del sub-tema, y qué va antes y después, está en [[29b - Playbook de ataques de credenciales]].
