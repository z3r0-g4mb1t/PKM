---
tags:
  - Active-Directory
  - Windows
  - Tipo/Introduccion
Descripción: "NTLM paso a paso: challenge-response, por qué el NT hash no viaja, por qué el NetNTLMv2 capturado no es PtH-able, y qué para el relay de verdad en 2026"
Fecha de actualización: 2026-12-26
Nota previa: "[[02 - Dónde viven las credenciales en Windows]]"
Nota siguiente: "[[04 - Kerberos por dentro]]"
Area: "[[Fundamentos AD.base|Fundamentos AD]]"
---

NTLM es el protocolo de autenticación **heredado** de Windows: anterior a Kerberos, deprecado desde 2024, y todavía imprescindible cuando Kerberos no puede (autenticación por IP en vez de por nombre, host fuera del dominio, protocolos antiguos). Entenderlo byte a byte aclara de golpe tres cosas que confunden a todo el mundo: por qué Pass-the-Hash funciona, por qué lo que captura `Responder` **no** es Pass-the-Hash, y por qué el *relay* sigue siendo el acceso inicial más rentable en 2026.

# Challenge-response: el baile de tres mensajes

NTLM nunca manda la contraseña ni el hash por la red:

```mermaid
sequenceDiagram
    participant C as Cliente
    participant S as Servidor
    C->>S: 1. NEGOTIATE (capacidades)
    S->>C: 2. CHALLENGE (nonce de 8 bytes)
    C->>S: 3. AUTHENTICATE (respuesta = f(NT hash, nonce))
    Note over S: El servidor reenvia la respuesta al DC,<br/>que la recalcula con el NT hash que guarda<br/>y compara. Coinciden -> autenticado.
```

La clave está en el paso 3: el cliente combina el `nonce` del servidor con su **NT hash** y devuelve el resultado. <mark style="background: #ADCCFFA6;">Esa respuesta es el `NetNTLM`</mark>. El servidor hace el mismo cálculo y compara: el cliente demostró **poseer el NT hash** sin enviarlo.

<mark style="background: #8000E1A6;">De ahí sale, inevitablemente, Pass-the-Hash</mark>: el protocolo nunca pide la contraseña, solo prueba posesión del hash. Si robas el NT hash ([[02 - Dónde viven las credenciales en Windows]]) completas el paso 3 sin conocer la contraseña. PtH no explota un bug — es NTLM funcionando como se diseñó, con un hash que no deberías tener.

# v1 vs v2, y por qué v1 se rompe en segundos

La diferencia es puramente criptográfica, y en v1 es catastrófica. La respuesta v1 se calcula con `DESL`, que toma el NT hash de 16 bytes y lo parte en **tres claves DES de 7 bytes**, rellenando con ceros lo que falta:

```python
# impacket/ntlm.py — ntlmssp_DES_encrypt(), la implementacion de referencia
answer  = __DES_block(key[:7],   challenge)   # K1 = 7 bytes del hash
answer += __DES_block(key[7:14], challenge)   # K2 = 7 bytes del hash
answer += __DES_block(key[14:],  challenge)   # K3 = solo 2 bytes + 5 ceros
```

> [!important]+ Por qué crack.sh devuelve un NT hash en segundos
> Mira `K3`: del hash solo quedan **2 bytes reales** (`hash[14:16]`), los otros cinco son ceros. Eso son `2^16` = 65.536 candidatos, trivial. Y las otras dos claves no se fuerzan: <mark style="background: #FF5582A6;">si el atacante **fija** el challenge del servidor a un valor conocido —`1122334455667788`, lo que hace `responder --lm`— el DES pasa a tener texto claro conocido</mark>, así que una tabla arcoíris precalculada sobre el espacio DES completo convierte el crackeo en una **búsqueda**. crack.sh declara ~25 segundos de media y 99,5% de éxito. Resultado: de una respuesta v1 capturada sales con el **NT hash**, que sí es PtH-able.

La defensa dentro del propio v1 es **ESS** (*Extended Session Security*, flag `NTLMSSP_NEGOTIATE_EXTENDED_SESSIONSECURITY`, `0x00080000`). Con ESS activo el DES ya no come el challenge del servidor, sino `MD5(serverChallenge + clientChallenge)[:8]`:

```python
ntResponse = ntlmssp_DES_encrypt(nthash, md5(serverChallenge + clientChallenge)[:8])
```

<mark style="background: #FFB8EBA6;">Como el cliente aporta la mitad del material, el atacante ya no puede fijar el texto claro y la tabla arcoíris deja de servir</mark>. Por eso el *downgrade* que busca un atacante no es "a v1" a secas, sino **a v1 sin ESS**, y depende de que la víctima tenga `LmCompatibilityLevel` en 2 o menos.

**NetNTLMv2** usa HMAC-MD5 con nonce de cliente y marca de tiempo. No hay tablas útiles: solo diccionario offline (Hashcat `-m 5600`), que funciona únicamente si la contraseña es débil.

> [!warning]+ Estado real de v1 en 2026
> Microsoft **retiró NetNTLMv1** a partir de Windows 11 24H2 y Windows Server 2025 (está en la página de *removed features*, columna "Support removed: 24H2"). Sigue vivo solo en hosts legacy — donde vale oro. Y ojo con una confusión frecuente: <mark style="background: #FFB86CA6;">Credential Guard **no** relaja los controles anti-NTLMv1, los endurece</mark>: bloquea el **SSO** con NTLMv1 (evento `4013`, `NTLMv1BlockedByCredGuard`, "This device doesn't support NTLMv1"), igual que bloquea la delegación no restringida y DES. Lo que no impide es que el usuario teclee la credencial a mano.

# Por qué el NetNTLMv2 capturado NO es Pass-the-Hash

Cuando `Responder` envenena LLMNR ([[21 - Envenenamiento LLMNR y NBT-NS]]) y "captura un hash", captura el **mensaje 3**: la respuesta `NetNTLMv2`. Y esa respuesta:

1. Es `HMAC-MD5` del NT hash sobre nonces **irrepetibles** — función de un solo sentido.
2. <mark style="background: #FFB86CA6;">No contiene el NT hash y no se puede invertir</mark> salvo adivinando la contraseña.
3. Está atada a **ese** challenge; otro servidor mandará otro nonce.

Luego solo tienes dos caminos, y ninguno es PtH: **crackearlo** (depende de contraseña débil) o **relayarlo** (no depende de nada).

# El relay y lo único que lo para

No hace falta romper la respuesta: basta reenviarla en vivo antes de que caduque.

```mermaid
sequenceDiagram
    participant V as Victima
    participant A as Atacante (ntlmrelayx)
    participant T as Objetivo (SMB/LDAP/ADCS)
    V->>A: NEGOTIATE (la victima cree hablar con A)
    A->>T: NEGOTIATE (A abre sesion contra T)
    T->>A: CHALLENGE (nonce de T)
    A->>V: CHALLENGE (A reenvia el nonce de T)
    V->>A: AUTHENTICATE (respuesta valida para el nonce de T)
    A->>T: AUTHENTICATE (autenticado como la victima en T)
```

<mark style="background: #FF5582A6;">El truco es que el atacante no genera el challenge: lo **reenvía** desde el objetivo real</mark>, así que la respuesta de la víctima es válida allí.

Lo que lo para es la **firma**, y aquí hay tres controles distintos que se confunden constantemente:

| Control | Qué protege | Qué relay mata |
| --- | --- | --- |
| **Firma SMB** | Integridad de la sesión SMB con clave derivada de la credencial real | Relay **hacia** SMB. Obligatoria en Windows 11 24H2 y Server 2025 |
| **Firma LDAP** | Lo mismo para LDAP en claro (389) | Relay hacia LDAP/389 |
| **Channel binding (EPA)** | Ata la autenticación al canal **TLS** | Relay hacia **LDAPS** (636) y HTTPS |

El matiz que decide muchas operaciones: <mark style="background: #8000E1A6;">channel binding solo existe si hay TLS</mark>. En 389 en claro no hay canal al que atarse, así que ahí la única barrera es la firma LDAP. Esa asimetría es exactamente lo que se explotó en 2026.

## Los bypass de firma de 2026

**CVE-2026-70229** (SpecterOps, octubre de 2026) rompe la firma LDAP en 389 desincronizando **la identidad que firma de la que autoriza**. El atacante abre primero su propia sesión LDAP firmada con credenciales de bajo privilegio —así controla la clave de sesión— y mete en **un solo registro SASL** el `BindRequest` relayado de la víctima **y** un `ModifyRequest` propio. El DC verifica la firma una única vez con la clave del atacante, completa el *bind* (que conmuta la autorización a la víctima) y ejecuta el `Modify` **como la víctima**.

<mark style="background: #FFB86CA6;">Funcionó contra DC con firma LDAP exigida **y** channel binding exigido, porque el ataque va por 389, donde el channel binding no aplica</mark>. La cadena demostrada: coerción SMB → relay a 389 → escribir `msDS-AllowedToActOnBehalfOfOtherIdentity` → RBCD ([[37 - Delegación basada en recursos (RBCD)]]) → DCSync. Afectaba a <mark style="background: #FF5582A6;">**todo Windows Server de 2012 a 2025**</mark> — el registro de NVD lista 2012, 2012 R2, 2016, 2019, 2022 y 2025, así que el rango «2016-2025» que circula se queda corto por dos versiones. Corregido el 13 de octubre de 2026 con un contador de identidad por conexión; el **número de KB no se pudo confirmar** (`KB5126646` aparece en fuentes secundarias, pero MSRC no renderiza y NVD no incluye referencias a KB), así que para decidir si un DC está cubierto usa los **builds corregidos** que lista [[49 - Vulnerabilidades bleeding-edge]], no el número del paquete. Herramienta: *LDAP Switcheroo*, ya integrada en `ntlmrelayx.py`.

Y no viene solo: los mismos investigadores encontraron **un bypass equivalente en SMB**, que Microsoft parcheó en silencio en **septiembre de 2026** (se cita `KB5122882`, **igualmente sin verificar** contra MSRC). Consecuencia operativa inmediata: <mark style="background: #FF5582A6;">"tenemos la firma activada" dejó de ser una respuesta suficiente en un informe</mark> — hay que comprobar nivel de parche, y recomendar además bloquear 389/TCP, que es lo que de verdad mata la variante LDAP.

# Dónde encaja NTLM hoy

Microsoft **deprecó NTLM entero en junio de 2024** —"todas las versiones, incluidas LANMAN, NTLMv1 y NTLMv2, ya no están en desarrollo activo y están deprecadas"— y señala `Negotiate` como sustituto, que intenta Kerberos y solo cae a NTLM cuando hace falta. Pero deprecado no es retirado: solo **NTLMv1** tiene fecha de retirada (24H2 / Server 2025); **NTLMv2 no tiene ninguna**, y Microsoft dice expresamente que seguirá funcionando en la próxima versión de Windows Server. En 2026 NTLM sigue presente en prácticamente todos los dominios reales, y por eso coerción + relay sigue siendo el combo de acceso inicial más fiable ([[22 - Coerción de autenticación]], [[23 - NTLM Relay]]).

Y el matiz de NTLMv1 es más fino de lo que suele contarse: un Server 2025 ya no **pide** NTLMv1, pero <mark style="background: #FFB8EBA6;">sus DC lo siguen **aceptando** al validar credenciales</mark>, equivalente a `LmCompatibilityLevel = 4`. El plan de apagado completo (las tres fases de Microsoft, las políticas `Restrict NTLM` que te vas a encontrar a medio poner, y qué ataques sobreviven cuando NTLM cae) está en [[64b - El bloqueo de NTLM y su retirada]].

> [!info]+ Fuentes
> Protocolo: [MS-NLMP](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-nlmp/b38c36ed-2804-4868-a9ff-8dd3182128e4) (definición de la respuesta v1 y del flag ESS). La partición en tres claves DES y el cálculo con ESS están verificados contra la implementación de referencia [`impacket/ntlm.py`](https://github.com/fortra/impacket/blob/master/impacket/ntlm.py); cifras de crackeo, de [crack.sh](https://crack.sh/) (ojo: su web no se actualiza desde ~2016). Deprecación y retirada verificadas en [Deprecated features](https://learn.microsoft.com/en-us/windows/whats-new/deprecated-features) y [Removed features](https://learn.microsoft.com/en-us/windows/whats-new/removed-features) (consultado 2026-12-26). Credential Guard y NTLMv1 SSO: [Credential Guard considerations and known issues](https://learn.microsoft.com/en-us/windows/security/identity-protection/credential-guard/considerations-known-issues). CVE-2026-70229: [Signed, Sealed, and Relayed, NTLM-style (Raj Patel, SpecterOps, 23-10-2026)](https://specterops.io/blog/2026/10/23/ldap-signing-bypass-ntlm-relay/).
