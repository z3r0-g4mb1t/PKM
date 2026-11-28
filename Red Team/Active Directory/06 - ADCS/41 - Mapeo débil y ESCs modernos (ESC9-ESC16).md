---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Post-Explotacion
Descripción: "Los ESC modernos que atacan cómo el DC mapea un certificado a una cuenta: ESC9/10/16 (quitar el SID para forzar mapeo débil), ESC13 (issuance policy), ESC14/15"
Fecha de actualización: 2026-11-22
Nota previa: "[[40 - Escalada por la CA y sus endpoints (ESC6, ESC7, ESC8, ESC11)]]"
Nota siguiente: "[[42 - Persistencia por ADCS y detección]]"
Area: "[[AD ADCS.base|ADCS]]"
---
---

Los ESC "clásicos" (1-8) atacan qué certificado se emite. Los modernos atacan **cómo el DC asocia ese certificado a una cuenta** — el *mapeo*. Son los relevantes en 2026, porque el *strong certificate mapping* ([[37 - Primer de ADCS]]) rompió a varios de los clásicos y estos son justo la forma de **saltárselo**.

# El hilo conductor: fuerte vs. débil

Desde `KB5014754` en Full Enforcement (feb-2025), el DC prefiere el **mapeo fuerte**: asocia el certificado a la cuenta por la **extensión de SID** (`szOID_NTDS_CA_SECURITY_EXT`) incrustada en él. Si el certificado **no lleva SID**, el DC cae (o puede caer) en el **mapeo débil**: asociarlo por el **UPN** o el SAN. <mark style="background: #FF5582A6;">Y el UPN es un atributo que a veces puedes **escribir**</mark>. Ese es el truco de los ESC de mapeo: conseguir un certificado **sin SID** y mapearlo por UPN a un admin.

```mermaid
flowchart TD
    C[Certificado emitido] --> Q{¿Lleva extensión de SID?}
    Q -->|Sí| S[Mapeo FUERTE por SID<br/>no manipulable]
    Q -->|No| W[Mapeo DÉBIL por UPN/SAN<br/>← atacable si controlas el UPN]
```

# ESC9 — plantilla sin extensión de seguridad

Una plantilla con la flag `CT_FLAG_NO_SECURITY_EXTENSION` (`msPKI-Enrollment-Flag`) emite certificados **sin el SID**. Combínalo con `GenericWrite` sobre una víctima inscribible:

```shell-session
# 1. Cambia el UPN de la víctima (sobre la que tienes GenericWrite) al del admin
$ certipy account update -u raj@inlanefreight.local -p pass -user victima -upn administrator@inlanefreight.local
# 2. Pide el cert como la víctima -> saldrá con UPN=administrator y SIN SID
$ certipy req -u victima@inlanefreight.local -p victimapass -ca 'INLANEFREIGHT-CA' -template 'ESC9Template'
# 3. Restaura el UPN de la víctima
$ certipy account update -u raj@inlanefreight.local -p pass -user victima -upn victima@inlanefreight.local
# 4. Autentica: sin SID, el DC mapea por UPN -> administrator
$ certipy auth -pfx administrator.pfx -dc-ip 172.16.5.5
```

<mark style="background: #8000E1A6;">El certificado no lleva SID, así que el DC no puede hacer mapeo fuerte y cae al UPN</mark> — que tú pusiste a `administrator`.

# ESC10 — mapeo débil forzado en el DC

ESC10 es ESC9 pero el fallo está en el **registro del DC**, no en la plantilla: si `StrongCertificateBindingEnforcement = 0` (o `CertificateMappingMethods` permite UPN/Schannel débil), **cualquier** certificado se mapea por UPN. Entonces el mismo truco de cambiar el UPN de una víctima funciona sin necesitar una plantilla con la flag. Es, en esencia, un DC mal endurecido que anula el strong mapping para todo.

# ESC16 — el SID deshabilitado en toda la CA

<mark style="background: #FFB86CA6;">ESC16 es "ESC9 a nivel de CA"</mark>: si el OID de la extensión de SID está en la `DisableExtensionList` de la CA, **ningún** certificado que emita lleva SID, para **todas** las plantillas. Resultado: todo el mundo cae en mapeo débil. `certipy find` (v5) lo reporta. El abuso es idéntico al de ESC9 pero sin necesitar la flag de plantilla — basta `GenericWrite` sobre una víctima y manipular su UPN.

# ESC13 — issuance policy ligada a un grupo

Una plantilla cuya **issuance policy** (OID de política de emisión) está vinculada a un grupo de AD con `OID-to-group link`. Al autenticarte con un certificado de esa plantilla, <mark style="background: #FF5582A6;">el DC te mete en ese grupo **dentro del ticket Kerberos**</mark>, sin que seas miembro real del grupo. Si el grupo es privilegiado, te inscribes y obtienes sus derechos:

```shell-session
$ certipy req -u raj@inlanefreight.local -p pass -ca 'INLANEFREIGHT-CA' -template 'ESC13Template'
$ certipy auth -pfx raj.pfx   # el TGT resultante te incluye en el grupo privilegiado
```

# ESC14 — mapeo explícito débil (altSecurityIdentities)

Si tienes escritura sobre el atributo `altSecurityIdentities` de una cuenta privilegiada (o sobre uno que lo use débilmente), puedes **mapear explícitamente** tu certificado a esa cuenta. `KB5014754` clasifica los formatos: son **fuertes** `X509IssuerSerialNumber`, `X509SKI`, `X509SHA1PublicKey`; **débiles** `X509IssuerSubject`, `X509SubjectOnly`, `X509RFC822`. Escribir un mapeo **débil** (por sujeto/email) hacia tu certificado te deja autenticarte como esa cuenta. Certipy **no** lo automatiza — es revisión y explotación manual.

# ESC15 (EKUwu, CVE-2024-49019) — inyección de application policies

En plantillas de **esquema versión 1**, el solicitante podía <mark style="background: #8000E1A6;">inyectar *application policies* (EKUs extra) en la propia solicitud</mark>, añadiendo, p. ej., `Client Authentication` o `Certificate Request Agent` a una plantilla que no los tenía. Convierte una plantilla inofensiva en ESC1/ESC3.

```shell-session
$ certipy req -u raj@inlanefreight.local -p pass -ca 'INLANEFREIGHT-CA' -template 'WebServer' \
    -application-policies 'Client Authentication' -upn administrator@inlanefreight.local
```

> [!warning]+ ESC15 está parcheado (pero verifica)
> Microsoft lo corrigió el **12 de noviembre de 2024**. Solo funciona en CAs/DCs **sin** ese parche. Como siempre con lo *bleeding-edge*: confirma el nivel de parche antes de lanzarlo — en un entorno al día es ruido inútil. Su sitio es el dominio desactualizado.

> [!info]+ ESC5, ESC12, ESC17 — los que faltan
> **ESC5**: ACL abusable sobre objetos de la PKI en AD (el objeto CA, el contenedor `NTAuthCertificates`, el host de la CA) → control de la PKI por la vía del objeto, no del certificado. **ESC12**: shell en la CA vía YubiHSM mal protegido. **ESC17**: relay NTLM relacionado con WSUS. Ninguno lo detecta Certipy automáticamente; se revisan a mano. El catálogo crece — trata "ESC1-16" como la foto de 2026, no como un número cerrado.

> [!info]+ Fuentes
> [SpecterOps — ESC9/ESC10 (Certified Pre-Owned 2.0)](https://posts.specterops.io/adcs-esc14-abuse-technique-333a004dc2b9), [Jonas Bülow Knudsen — ESC13](https://posts.specterops.io/adcs-esc13-abuse-technique-fda4272fbd53), [CVE-2024-49019 / EKUwu — TrustedSec](https://trustedsec.com/blog/ekuwu-not-just-another-ad-cs-esc), [Certipy wiki](https://github.com/ly4k/Certipy/wiki). Strong mapping en [[37 - Primer de ADCS]] y [[15 - Pass the Certificate]].
