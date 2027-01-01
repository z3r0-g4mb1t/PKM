---
tags:
  - Active-Directory
  - Windows
  - Tipo/Introduccion
Descripción: "Kerberos de punta a punta: AS-REQ/TGT, TGS/SPN, claves de sesión, tiempos de vida, tipos de cifrado y los dos requisitos que lo rompen en la práctica"
Fecha de actualización: 2026-12-26
Nota previa: "[[03 - NTLM por dentro]]"
Nota siguiente: "[[05 - El PAC por dentro]]"
Area: "[[Fundamentos AD.base|Fundamentos AD]]"
---

Kerberos es el protocolo por defecto en un dominio y la base de casi todos los ataques de AD de alto impacto: kerberoasting, AS-REP roasting, golden/silver/diamond, delegación, Pass-the-Ticket. Casi nadie lo explica con calma, y por eso esos ataques se memorizan como recetas. Esta nota construye el protocolo; la pieza que de verdad lo explica todo —el **PAC**— tiene nota propia: [[05 - El PAC por dentro]].

> [!tip]+ El lienzo de Kerberos
> El protocolo entero con cada ataque colgando del mensaje exacto que perfora: [[Kerberos - dónde pincha cada ataque.excalidraw|ver el árbol completo]].

# La idea central: tickets, no contraseñas

NTLM demuestra posesión del hash en **cada** autenticación ([[03 - NTLM por dentro]]). Kerberos cambia el modelo: te autenticas una vez ante el `KDC` (que corre en el DC) y recibes un **ticket** que presentas a los servicios. <mark style="background: #ADCCFFA6;">El servicio **no habla con el DC** para validarte: confía en el ticket porque está cifrado con una clave que solo el DC y él conocen</mark>. Esa confianza descentralizada es lo potente y, a la vez, todo lo explotable.

Regla de oro que hay que fijar antes de nada: en Kerberos, la "clave" de un principal **es su hash** — el NT hash (para RC4) o la clave AES derivada de su contraseña. Cuando una nota dice "cifrado con la clave de la cuenta de servicio", quiere decir "con su hash". Ahí está la raíz del kerberoasting.

# El baile completo: AS y TGS

```mermaid
sequenceDiagram
    participant C as Cliente
    participant KDC as KDC (en el DC)
    participant S as Servicio (SPN)
    Note over C,KDC: Intercambio AS (al iniciar sesion)
    C->>KDC: AS-REQ — timestamp cifrado con MI clave (pre-auth)
    KDC->>C: AS-REP — TGT (cifrado con la clave de krbtgt) + clave de sesion
    Note over C,KDC: Intercambio TGS (una vez por servicio)
    C->>KDC: TGS-REQ — presento el TGT + pido un SPN
    KDC->>C: TGS-REP — TGS (cifrado con la clave del SERVICIO) + clave de sesion
    Note over C,S: Uso del servicio
    C->>S: AP-REQ — presento el TGS
    S-->>C: acceso concedido
```

1. **AS-REQ (pre-autenticación).** El cliente manda un `timestamp` cifrado con **su propia clave**. El KDC lo descifra con la que él guarda: si el timestamp es coherente, el cliente probó conocerla. <mark style="background: #FFB8EBA6;">Si una cuenta tiene la pre-autenticación desactivada (`DONT_REQ_PREAUTH`), el KDC responde sin exigir nada</mark> — y ahí nace el **AS-REP roasting** ([[29 - AS-REP Roasting]]).

2. **AS-REP → TGT.** El KDC devuelve el **TGT** cifrado con la clave de **`krbtgt`** (RID 502). El cliente **no puede leerlo**: solo lo guarda y lo reutiliza. <mark style="background: #8000E1A6;">Que el TGT lo cifre krbtgt es toda la razón del Golden Ticket</mark> ([[60 - Golden ticket]]).

3. **TGS-REQ.** Para usar un servicio, el cliente presenta el TGT y pide su **SPN** (`MSSQLSvc/sql01.dominio.local:1433`). El SPN identifica al servicio y está asociado a la cuenta que lo ejecuta.

4. **TGS-REP → TGS.** El KDC devuelve el TGS cifrado con la clave de **la cuenta dueña del SPN**. Aquí está el kerberoasting: <mark style="background: #FF5582A6;">cualquier usuario autenticado puede pedir el TGS de cualquier SPN, y el KDC no comprueba si tiene permiso de *usar* ese servicio</mark> ([[28 - Kerberoasting]]) — eso lo decide el servicio después.

5. **AP-REQ.** El cliente presenta el TGS; el servicio lo descifra con su propia clave y confía en su contenido. Si un atacante conoce la clave del servicio, puede fabricar un TGS falso sin pasar por el KDC: el **Silver Ticket** ([[61 - Silver ticket]]).

> [!info]+ Modernización: FAST / Kerberos armoring (RFC 6113)
> El endurecimiento moderno de la pre-autenticación es **FAST**: el AS-REQ/AS-REP viaja dentro de un túnel cifrado con la clave de la **cuenta de máquina** del cliente, lo que impide esnifar o manipular el intercambio. Matiz que casi todas las fuentes se saltan: <mark style="background: #FFB8EBA6;">FAST protege el *intercambio*, no el ticket emitido</mark> — **no** para el kerberoasting (el TGS sigue cifrado con la clave del servicio) ni el AS-REP roasting (esas cuentas no hacen pre-auth, así que no hay túnel; la cura sigue siendo quitarles `DONT_REQ_PREAUTH`). Está desactivado por defecto y solo el nivel más alto lo *exige*. Despliegue, abuso y detección en [[70 - OPSEC de Kerberos]].

# Tiempos de vida: por qué un ticket robado caduca (o no)

Los valores por defecto de la Default Domain Policy, que conviene saber de memoria porque deciden tu ventana de operación:

| Política | Defecto | Qué implica |
| --- | --- | --- |
| Vida máxima del TGT | **10 horas** | Un TGT robado sirve lo que quede de esas 10 h |
| Renovación máxima del TGT | **7 días** | Un TGT *renovable* se puede estirar hasta 7 días sin reautenticar |
| Vida máxima del TGS | **600 minutos** | 10 h también para el ticket de servicio |

<mark style="background: #FFB86CA6;">La renovación es lo que convierte un TGT robado de hoy en acceso de una semana</mark> sin volver a tocar la credencial: `Rubeus renew /ticket:` lo estira solo. Y es el contraste que explica la persistencia del golden ticket: un TGT **forjado** no obedece esta política, porque el que fija la caducidad es quien lo forja — se puede poner diez años. Un TGT con vida absurda es, de hecho, uno de los indicadores de forjado ([[71 - Forjado de tickets y su detección]]).

# Los dos requisitos que rompen Kerberos en la práctica

La mitad de los "no me funciona" en un engagement son estos dos, y casi ningún material los menciona:

- **Reloj.** La tolerancia por defecto entre cliente y DC es de **5 minutos** (`Maximum tolerance for computer clock synchronization`). Fuera de ese margen, el KDC rechaza el timestamp de pre-auth y Kerberos falla entero, con el error `KRB_AP_ERR_SKEW` del RFC. <mark style="background: #FF5582A6;">Si atacas desde una VM cuyo reloj se ha desviado, nada de Kerberos funciona y el fallo no se parece a un problema de reloj</mark>. `ntpdate`/`sudo ntpdate <IP del DC>` antes de empezar.
- **Nombres.** Kerberos autentica contra **SPN**, no contra IP. Conectar a `\\172.16.5.5` no usa Kerberos: cae a NTLM. Por eso buena parte del tooling exige `-k` con el FQDN y falla con la IP, y por eso hay que resolver nombres contra el DNS del dominio (`-dc-ip` + `/etc/hosts` o `--dns-tcp`).

# Tipos de cifrado: RC4 frente a AES, y el cambio de 2026

La clave del principal puede ser su NT hash (cifrado **RC4**, tipo `0x17`) o una clave **AES** (`0x12` para AES-256). Importa por velocidad de crackeo (Hashcat `13100` frente a `19700`) y por sigilo: pedir tickets RC4 en un dominio AES es una anomalía detectable (`4769` con `Ticket Encryption Type 0x17`).

Lo que ha cambiado, y que todavía no está en casi ningún material de estudio:

> [!danger]+ CVE-2026-20833: el RC4 implícito ha muerto
> Microsoft cambió el **tipo de cifrado que el KDC asume** cuando una cuenta **no** tiene `msDS-SupportedEncryptionTypes` configurado. Antes asumía DES, RC4 **y** AES; con las actualizaciones del **14 de abril de 2026** el defecto pasa a **AES-SHA1 solo (`0x18`)**. <mark style="background: #8000E1A6;">Consecuencia directa: el *downgrade* a RC4 contra cuentas sin configurar —la jugada clásica del kerberoasting— deja de funcionar sola</mark>.
> 
> Matices que hay que tener claros antes de escribirlo en un informe: **RC4 no se ha eliminado**; si un administrador pone RC4 explícitamente en `msDS-SupportedEncryptionTypes` (p. ej. `0x24`), el KDC lo sigue honrando — así que sigue habiendo cuentas roasteables en RC4, solo que ahora son las **explícitamente** mal configuradas. Y desde **Windows Server 2025 los DC no emiten TGT en RC4** en absoluto.
> 
> Telemetría para el defensor: eventos **201-209** de `Kdcsvc` en el log de Sistema (201-204 solo si `DefaultDomainSupportedEncTypes` no está definido a mano; en enforcement los *warning* pasan a *error*), más `4768`/`4769` en el log de seguridad, con el código de fallo **`0xE` (`KDC_ERR_ETYPE_NOTSUPP`)** cuando un servicio solo tiene RC4.
> 
> ⚠️ La propia KB de Microsoft **se contradice**: una sección dice que las actualizaciones de abril de 2026 activan enforcement automáticamente, y otra que lo hacen las de julio de 2026 (que además retiran la clave de rollback `RC4DefaultDisablementPhase`). Al auditar, comprobar el estado real del DC en vez de fiarse de la fecha.

# Delegación, en una frase cada una

- **No restringida (unconstrained)**: el servicio recibe una copia de **tu TGT** → comprometer ese servicio es robar los TGT de todo el que pase por él.
- **Restringida (constrained, KCD)**: el servicio puede actuar en tu nombre solo contra los SPN de `msDS-AllowedToDelegateTo`.
- **Basada en recursos (RBCD)**: el **objetivo** decide quién delega hacia él (`msDS-AllowedToActOnBehalfOfOtherIdentity`) → si puedes escribir ese atributo, te concedes delegación tú mismo.

Las tres manipulan el flujo de tickets que acabas de ver; el mecanismo fino (S4U2Self/S4U2Proxy) está en [[34 - Primer de delegación de Kerberos]] y sus atributos se cazan por LDAP ([[15 - Filtros de alto valor para el atacante]]).

> [!info]+ Fuentes
> Protocolo: [RFC 4120](https://www.rfc-editor.org/info/rfc4120) (incluido `KRB_AP_ERR_SKEW`), [MS-KILE](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-kile/2a32282e-dd48-4ad9-a542-609804b02cc9) y [RFC 6113](https://www.rfc-editor.org/info/rfc6113) para FAST. Tiempos de vida y tolerancia de reloj verificados en las políticas de Microsoft: [Maximum lifetime for user ticket](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/security-policy-settings/maximum-lifetime-for-user-ticket) (10 h), [renewal](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/security-policy-settings/maximum-lifetime-for-user-ticket-renewal) (7 días), [service ticket](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/security-policy-settings/maximum-lifetime-for-service-ticket) (600 min) y [clock synchronization](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/security-policy-settings/maximum-tolerance-for-computer-clock-synchronization) (5 min). Cambio de RC4: [KB5073381](https://support.microsoft.com/help/5073381) y [Detect and Remediate RC4 Usage in Kerberos](https://learn.microsoft.com/windows-server/security/kerberos/detect-remediate-rc4-kerberos) (consultado 2026-12-26).
