---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Explotacion
Descripción: "Retransmitir una autenticación NTLM a otro servicio para actuar como la víctima sin crackear nada: targets SMB/LDAP/ADCS, la matriz de firma y mitm6"
Fecha de actualización: 2026-11-23
Nota previa: "[[22 - Coerción de autenticación]]"
Nota siguiente: "[[24 - Password Spraying - visión general]]"
Area: "[[AD Ataques de credenciales.base|Ataques de credenciales]]"
---

<mark style="background: #ADCCFFA6;">El *NTLM relay* retransmite la autenticación de una víctima a un tercer servicio, autenticándote **como ella** sin llegar a conocer ni crackear su contraseña</mark>. Te colocas en medio del *challenge/response* `NTLM`: la víctima cree que se autentica contra ti, y tú reenvías cada mensaje a un objetivo real, que te deja entrar con los privilegios de la víctima. El porqué criptográfico (por qué el `NetNTLM` no es invertible pero **sí** reenviable mientras no se firme el canal) está en [[03 - NTLM por dentro]].

<mark style="background: #8000E1A6;">Es la vía preferida frente a crackear</mark>: no depende de que la contraseña sea débil ni gasta tiempo de GPU, y si relayas una **cuenta de máquina** (vía [[22 - Coerción de autenticación|coerción]]) obtienes privilegios que ninguna contraseña humana te daría.

# De dónde sale la autenticación

El relay necesita que **alguien** se autentique contra ti. Las tres fuentes:

1. **Envenenamiento** LLMNR/NBT-NS/mDNS → [[21 - Envenenamiento LLMNR y NBT-NS]] (oportunista, lo que caiga).
2. **Coerción** → [[22 - Coerción de autenticación]] (dirigido: fuerzas al DC o a un servidor concreto).
3. **`mitm6`**: DHCPv6 fraudulento → te conviertes en el DNS IPv6 de la víctima → `WPAD` → su sistema hace una **auth HTTP** que relayas a LDAPS. El vector más rentable contra un AD por defecto, porque IPv6 está activo y desatendido.

El patrón es siempre el mismo: la víctima cree autenticarse contra ti, y tú reenvías cada mensaje del *challenge/response* a un objetivo real.

> [!tip]+ El árbol de decisión completo, en lienzo
> Coerción y relay forman **un solo espacio de decisión**, y es el que más ha cambiado con las defensas de 2026. El lienzo [[Coerción y NTLM Relay - árbol de decisión.excalidraw|Coerción y NTLM Relay — árbol de decisión]] lo recorre entero: el objetivo elige el destino, el destino decide si necesitas SMB o HTTP, y eso decide el gatillo. Con los seis controles que lo bloquean y la telemetría que enciende cada paso en columnas transversales.

```mermaid
sequenceDiagram
    participant V as Víctima (DC$, usuario…)
    participant A as Atacante (ntlmrelayx)
    participant T as Objetivo (LDAP/ADCS/SMB)
    Note over V,A: coerción / LLMNR / mitm6 la fuerza a autenticarse contra ti
    V->>A: NEGOTIATE
    A->>T: NEGOTIATE (reenviado)
    T->>A: CHALLENGE
    A->>V: CHALLENGE (reenviado)
    V->>A: AUTHENTICATE (respuesta válida de la víctima)
    A->>T: AUTHENTICATE (reenviado) ⇒ sesión como la víctima
    Note over A,T: RBCD · shadow cred · ESC8 · volcado del dominio
```

# La matriz que decide si funciona

Todo el ataque se reduce a dos preguntas: **¿el objetivo exige firma?** y **¿el protocolo de origen arrastra un `MIC`?** <mark style="background: #FFB8EBA6;">Una auth de origen **SMB** lleva un `MIC` que impide relayarla a LDAP; una de origen **HTTP** no, y por eso HTTP→LDAP es la ruta viva</mark>.

| Objetivo | Lo protege | Estado en 2026 |
| --- | --- | --- |
| **SMB** | SMB signing | Casi muerto: requerido por defecto en DCs y, desde **Win11 24H2 / Server 2025**, en todas las conexiones |
| **LDAP** | LDAP signing | Vivo si no se exige firma; **SMB→LDAP bloqueado** por el MIC (salvo *drop-the-mic*, ya parcheado) |
| **LDAPS** | Channel binding (`CBT`) | Vivo si CBT no se exige (default "when supported" en Server 2025) |
| **HTTP (ADCS)** | EPA | Vivo si EPA no está activo en la inscripción web → ESC8 |

> [!warning]+ El MIC y por qué todo pasa por HTTP
> `CVE-2019-1040` ("drop the MIC") permitía arrancar el `MIC` y relayar SMB→LDAP; está parcheado. En un dominio al día <mark style="background: #FF5582A6;">SMB-origen ya **no** llega a LDAP</mark>, así que la vía a LDAP es conseguir auth de **origen HTTP**: con `mitm6`/`WPAD`, o forzando `WebClient`/WebDAV en la coerción (ver [[22 - Coerción de autenticación]]). Esto esquiva incluso el SMB signing, porque la firma de SMB no aplica a una auth que viaja por HTTP.

# Los objetivos del relay

El relay se hace con `ntlmrelayx.py` (impacket). Según el `-t`:

**A SMB — ejecución o volcado** (si el objetivo no firma; `-socks` abre un proxy para pivotar):
```shell-session
$ impacket-ntlmrelayx -tf targets.txt -smb2support -socks
$ impacket-ntlmrelayx -t smb://172.16.5.25 -smb2support -c 'whoami'
```

**A LDAP/LDAPS — RBCD, shadow credentials o volcado del dominio** (la joya; pide auth HTTP de origen):
```shell-session
$ impacket-ntlmrelayx -t ldaps://172.16.5.5 --delegate-access --no-dump    # escribe RBCD → [[37 - Delegación basada en recursos (RBCD)]]
$ impacket-ntlmrelayx -t ldaps://172.16.5.5 --shadow-credentials --no-dump # msDS-KeyCredentialLink → [[32 - Tácticas de abuso de ACLs]]
```

**A HTTP de ADCS — ESC8 / ESC11** (certificado de la víctima → TGT → DCSync):
```shell-session
$ impacket-ntlmrelayx -t http://ca01/certsrv/certfnsh.asp -smb2support --adcs --template Machine
```
El detalle del canje del certificado y las contramedidas (EPA) están en [[42 - Escalada por la CA y sus endpoints (ESC6, ESC7, ESC8, ESC11)|ESC8]] y el uso del cert en [[17 - Pass the Certificate]].

**A MSSQL** — ejecución como el *login* relayado (`-t mssql://host -q 'exec xp_cmdshell ...'`); ver [[53 - MSSQL en Active Directory]].

## El combo estrella: mitm6 + relay a LDAPS

```shell-session
$ mitm6 -d inlanefreight.local
$ impacket-ntlmrelayx -6 -t ldaps://172.16.5.5 -wh fakewpad.inlanefreight.local --delegate-access
```
`mitm6` envenena IPv6/WPAD y canaliza las auth HTTP de los hosts a `ntlmrelayx`, que crea una cuenta de máquina y escribe RBCD sobre un objetivo → suplantas a un admin. Es el *worst of both worlds* de dirkjanm: relay + delegación Kerberos.

# Lo que lo está matando (y el giro de 2026)

<mark style="background: #FFB86CA6;">SMB signing universal (24H2/Server 2025), LDAP signing + channel binding, EPA en ADCS y la desactivación de NTLM</mark> cierran la mayoría de rutas en un entorno moderno. El bloqueo de NTLM en sí (políticas `Restrict NTLM`, telemetría y qué ataques sobreviven) tiene nota propia: [[64b - El bloqueo de NTLM y su retirada]]. Pero el relay no está muerto:

- La ruta **HTTP→LDAP** (WebClient / mitm6) sortea el SMB signing.
- `CVE-2026-70229` (13-oct-2026; afecta a Server 2012 a 2025 — comprueba el **build**, no la versión) reabrió el **relay directo a LDAP sobre 389/TCP con el signing exigido** — el fallo es de autorización: el atacante abre la sesión LDAP firmada con **su** identidad y mete, en un único registro SASL firmado con su clave, el bind de la víctima seguido del `ModifyRequest`. El DC verifica la firma una vez bajo la identidad del atacante y luego ejecuta el `ModifyRequest` ya como la víctima → RBCD. En 389 en claro el *channel binding* ni siquiera entra en juego, porque solo aplica a sesiones TLS con SASL. Reabre LDAP como alternativa a ADCS donde falte ese parche. Detalle en [[49 - Vulnerabilidades bleeding-edge]].

Más allá de NTLM, existe el **Kerberos relay** (`krbrelayx` de dirkjanm, `KrbRelayUp` para *self*-RBCD local): relaya tickets Kerberos vía DNS/AuthIP cuando NTLM está deshabilitado — frontera actual del tema.

# Detección y OPSEC

> [!warning]+ La firma del relay
> El relay se ve como una **sesión de red** (`4624`/`4648`) donde el origen y el host no cuadran, y los envenenadores/coerción que lo alimentan dejan su propio rastro ([[21 - Envenenamiento LLMNR y NBT-NS]], [[22 - Coerción de autenticación]]). `ntlmrelayx` creando una cuenta de máquina (`4741`) o escribiendo `msDS-AllowedToActOnBehalfOfOtherIdentity`/`msDS-KeyCredentialLink` (`5136`) es de alta fidelidad y MDI lo marca. Relaya a un único objetivo elegido, no en modo *multirelay* a ciegas. Telemetría y ritmo en [[66 - Detección y evasión en AD]].

> [!info]+ Fuentes
> [Impacket — ntlmrelayx](https://github.com/fortra/impacket/blob/master/examples/ntlmrelayx.py), [dirkjanm — mitm6 / worst of both worlds](https://dirkjanm.io/worst-of-both-worlds-ntlm-relaying-and-kerberos-delegation/), [SpecterOps — Relaying low-priv HTTP auth to LDAP (2025)](https://specterops.io/blog/2025/08/22/operating-outside-the-box-ntlm-relaying-low-privilege-http-auth-to-ldap/), [Microsoft — SMB signing hardening](https://learn.microsoft.com/en-us/windows-server/storage/file-server/smb-signing), [Microsoft — LDAP signing](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/ldap-signing). Ejecutarlo desde un C2 (SOCKS + proxychains), en [[07 - Operar AD desde un C2]].
