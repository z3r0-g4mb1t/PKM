---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Post-Explotacion
Descripción: "Los ESC que atacan cómo el DC mapea un certificado a una cuenta (ESC9/10/16), más issuance policy (13), mapeo explícito (14), EKUwu (15) y el ESC17 de 2026"
Fecha de actualización: 2026-12-26
Nota previa: "[[42 - Escalada por la CA y sus endpoints (ESC6, ESC7, ESC8, ESC11)]]"
Nota siguiente: "[[44 - Persistencia por ADCS y detección]]"
Area: "[[AD ADCS.base|ADCS]]"
---

Los ESC "clásicos" (1-8) atacan qué certificado se emite. Los modernos atacan **cómo el DC asocia ese certificado a una cuenta** — el *mapeo*. Son los relevantes en 2026, porque el *strong certificate mapping* ([[39 - Primer de ADCS]]) rompió a varios de los clásicos y estos son justo la forma de **saltárselo**.

# El hilo conductor: fuerte vs. débil

Desde `KB5014754`, el DC exige **mapeo fuerte**: asocia el certificado a la cuenta por la **extensión de SID** (OID `1.3.6.1.4.1.311.25.2`) incrustada en él. Si el certificado **no lleva SID**, no hay mapeo fuerte posible por esa vía — y entonces entra en juego el **mapeo débil**: asociarlo por el **UPN** o el SAN. <mark style="background: #FF5582A6;">Y el UPN es un atributo que a veces puedes **escribir**</mark>. Ese es el truco de todos los ESC de mapeo: conseguir un certificado **sin SID** y mapearlo por UPN a un admin.

```mermaid
flowchart TD
    C[Certificado emitido] --> Q{¿Lleva extensión de SID?}
    Q -->|Sí| S[Mapeo FUERTE por SID<br/>no manipulable]
    Q -->|No| W[¿Hay mapeo fuerte explícito<br/>en altSecurityIdentities?]
    W -->|Sí| S2[Mapeo FUERTE explícito]
    W -->|No| D[Full Enforcement: DENEGADO<br/>← salvo que el DC esté debilitado]
```

## Las dos fechas que definen el terreno de 2026

| Fecha | Qué cambió |
| --- | --- |
| **11 feb 2025** | Los DC pasan a **Full Enforcement** si `StrongCertificateBindingEnforcement` no está configurado |
| **9 sep 2025** | <mark style="background: #8000E1A6;">La clave `StrongCertificateBindingEnforcement` deja de estar soportada</mark> |

Esa segunda fila es la que cambia el sub-tema y la que casi ningún material refleja. Microsoft lo dice así: «the option to move back to Compatibility mode will remain until the September 9, 2025 Windows security update is installed. After this date, the `StrongCertificateBindingEnforcement` registry key will **no longer be supported**».

<mark style="background: #FFB86CA6;">Traducido al trabajo: en un dominio parcheado ya no hay "vuelta a modo compatibilidad"</mark>, así que la variante de ESC10 que dependía de poner esa clave a `0` tiene cada vez menos sitio. Lo que un certificado sin mapeo fuerte recibe hoy es un rechazo seco: «authentication will be denied if a certificate cannot be strongly mapped».

Los tres valores, para cuando sí te toque leerlos en un DC atrasado (`HKLM\SYSTEM\CurrentControlSet\Services\Kdc`):

| Valor | Comportamiento documentado |
| --- | --- |
| `2` | Exige mapeo fuerte; sin la extensión, «authentication is **denied**» |
| `1` | Sin la extensión, «authentication is allowed **if the user account predates the certificate**» |
| `0` | «Disables strong certificate mapping check» — Microsoft lo desaconseja expresamente |

El `1` es más sutil de lo que parece y merece la pena entenderlo: permite el mapeo débil **solo si la cuenta es más antigua que el certificado**. Por eso existe la clave `CertificateBackdatingCompensation`, y por eso una cuenta que tú acabas de crear no cuela por esa vía aunque el DC esté en `1`.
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

# ESC10 — el DC debilitado: dos fallos distintos bajo un número

ESC10 es ESC9 pero con el fallo en el **DC**, no en la plantilla. Y bajo el mismo número conviven dos configuraciones que no se parecen:

**Caso 1 — Kerberos.** `StrongCertificateBindingEnforcement = 0` (o `1` con una cuenta más antigua que el certificado): el KDC acepta mapeo débil, así que **cualquier** certificado con un UPN manipulado vale, sin necesitar una plantilla con la flag de ESC9. Con la clave sin soporte desde septiembre de 2025, este caso es cada vez más un hallazgo de dominios desatendidos.

**Caso 2 — Schannel.** `CertificateMappingMethods` en el proveedor Schannel. Su defecto «was `0x1F` and is now `0x18`», y <mark style="background: #FF5582A6;">Microsoft advierte que «changing the SChannel registry key value back to the previous default (`0x1F`) will revert to using **weak** certificate mapping methods»</mark>. Esto es lo relevante: el bit del UPN (`0x4`) vuelve a estar activo, y entonces el mapeo débil funciona de nuevo — contra servicios que autentican por Schannel, típicamente **LDAPS**.

> [!important]+ La asimetría que hay que mirar en 2026
> La clave del KDC tiene fecha de caducidad anunciada; la de Schannel <mark style="background: #FFB8EBA6;">**no tiene fecha de fin en el KB**</mark>. Es decir: el camino de ESC10 por Kerberos se está cerrando solo con los parches, y el de Schannel depende de que nadie haya revertido ese valor «porque una aplicación vieja dejó de funcionar» — que es exactamente la razón por la que se revierte. Cuando enumeres un DC, mira **las dos** claves, no solo la famosa.
# ESC16 — el SID deshabilitado en toda la CA

<mark style="background: #FFB86CA6;">ESC16 es "ESC9 a nivel de CA"</mark>: si el OID de la extensión de SID está en la `DisableExtensionList` de la CA, **ningún** certificado que emita lleva SID, para **todas** las plantillas. Resultado: todo el mundo cae en mapeo débil. `certipy find` (v5) lo reporta. El abuso es idéntico al de ESC9 pero sin necesitar la flag de plantilla — basta `GenericWrite` sobre una víctima y manipular su UPN.

# ESC13 — issuance policy ligada a un grupo

Una plantilla cuya **issuance policy** (OID de política de emisión) está vinculada a un grupo de AD con `OID-to-group link`. Al autenticarte con un certificado de esa plantilla, <mark style="background: #FF5582A6;">el DC te mete en ese grupo **dentro del ticket Kerberos**</mark>, sin que seas miembro real del grupo. Si el grupo es privilegiado, te inscribes y obtienes sus derechos:

```shell-session
$ certipy req -u raj@inlanefreight.local -p pass -ca 'INLANEFREIGHT-CA' -template 'ESC13Template'
$ certipy auth -pfx raj.pfx   # el TGT resultante te incluye en el grupo privilegiado
```

# ESC14 — mapeo explícito débil (altSecurityIdentities)

Si tienes escritura sobre el atributo `altSecurityIdentities` de una cuenta privilegiada (o sobre uno que lo use débilmente), puedes **mapear explícitamente** tu certificado a esa cuenta. `KB5014754` dice que «there are **six** supported values for this attribute, with three mappings considered weak (insecure) and the other three considered strong»:

| Formato | Tipo |
| --- | --- |
| `X509IssuerSerialNumber` | Fuerte — «Recommended» por Microsoft |
| `X509SKI` | Fuerte |
| `X509SHA1PublicKey` | Fuerte |
| `X509IssuerSubject` | <mark style="background: #FF5582A6;">Débil</mark> |
| `X509SubjectOnly` | <mark style="background: #FF5582A6;">Débil</mark> |
| `X509RFC822` | <mark style="background: #FF5582A6;">Débil</mark> (email) |
 Escribir un mapeo **débil** (por sujeto/email) hacia tu certificado te deja autenticarte como esa cuenta. Certipy **no** lo automatiza — es revisión y explotación manual.

# ESC15 (EKUwu, CVE-2024-49019) — inyección de application policies

En plantillas de **esquema versión 1**, el solicitante podía <mark style="background: #8000E1A6;">inyectar *application policies* (EKUs extra) en la propia solicitud</mark>, añadiendo, p. ej., `Client Authentication` o `Certificate Request Agent` a una plantilla que no los tenía. Convierte una plantilla inofensiva en ESC1/ESC3.

```shell-session
$ certipy req -u raj@inlanefreight.local -p pass -ca 'INLANEFREIGHT-CA' -template 'WebServer' \
    -application-policies 'Client Authentication' -upn administrator@inlanefreight.local
```

> [!warning]+ ESC15 está parcheado (pero verifica)
> Microsoft lo corrigió el **12 de noviembre de 2024**. Solo funciona en CAs/DCs **sin** ese parche. Como siempre con lo *bleeding-edge*: confirma el nivel de parche antes de lanzarlo — en un entorno al día es ruido inútil. Su sitio es el dominio desactualizado.

# ESC17 — plantilla de servidor con SAN libre (2026)

El ESC más nuevo, y el que peor se resume por ahí. <mark style="background: #ADCCFFA6;">ESC17 **no es** un ataque de relay ni algo propio de WSUS: es una mala configuración de plantilla</mark> — una que permite **fijar el SAN** (`CT_FLAG_ENROLLEE_SUPPLIES_SUBJECT`) y lleva EKU de **Server Authentication**, con derechos de inscripción amplios y sin aprobación de manager.

Los requisitos son «very similar to ESC1»; lo que cambia es para qué sirve el certificado resultante. Con `Client Authentication` suplantas a un **usuario**; con `Server Authentication` y SAN libre suplantas a un **servidor**, porque obtienes un certificado válido para el nombre DNS que tú elijas y firmado por una CA en la que todo el dominio confía.

```shell-session
$ certipy req -u raj@inlanefreight.local -p 'pass' -ca 'INLANEFREIGHT-CA' \
      -template 'WebServer' -dns wsus.inlanefreight.local
```

La explotación publicada hasta ahora va contra **WSUS**: pides un certificado para el nombre del servidor de actualizaciones, interceptas el tráfico de los clientes (ARP spoofing en el segmento) y sirves una actualización maliciosa, que Windows ejecuta <mark style="background: #FFB86CA6;">con privilegios de administrador local</mark>. Eso es ejecución en el cliente, no solo relay.

> [!important]+ No lo encajones en WSUS
> Los autores que lo bautizaron son explícitos: el problema «is not specific to WSUS at all, but rather rooted in ADCS». WSUS es la víctima más jugosa porque su cliente confía y ejecuta con privilegios, pero <mark style="background: #8000E1A6;">un certificado de servidor arbitrario firmado por la CA del dominio rompe la autenticación TLS de cualquier servicio interno</mark> cuyos clientes validen contra esa cadena. Si encuentras la plantilla, el inventario de qué habla TLS internamente pasa a ser parte del hallazgo.
>
> Por eso `Server Authentication` + SAN libre, que durante años se leía como «no sirve, no autentica usuarios», es hoy una fila que hay que mirar en `certipy find` ([[40 - Enumeración de ADCS]]).

> [!info]+ ESC5 y ESC12 — los que quedan a mano
> **ESC5**: ACL abusable sobre objetos de la PKI en AD (el objeto CA, el contenedor `NTAuthCertificates`, el host de la CA) → control de la PKI por la vía del objeto, no del certificado. **ESC12**: shell en la CA vía YubiHSM mal protegido. Ninguno de los dos lo marca `certipy find`: se revisan a mano. Y el catálogo sigue creciendo —ESC17 es de enero de 2026—, así que trata «ESC1-17» como la foto de hoy, no como un número cerrado.

> [!info]+ Fuentes
> [SpecterOps — ESC14](https://posts.specterops.io/adcs-esc14-abuse-technique-333a004dc2b9), [Jonas Bülow Knudsen — ESC13](https://posts.specterops.io/adcs-esc13-abuse-technique-fda4272fbd53), [CVE-2024-49019 / EKUwu — TrustedSec](https://trustedsec.com/blog/ekuwu-not-just-another-ad-cs-esc), ESC9/10/16 y el resto en la [Certipy wiki](https://github.com/ly4k/Certipy/wiki). **ESC17**: la técnica es de Austin Coontz, [«WSUS Is SUS» (TrustedSec, 12-09-2025)](https://trustedsec.com/blog/wsus-is-sus-ntlm-relay-attacks-in-plain-sight); el número se lo asignan Alexander Neff y Phil Knüfer en [DigiTrace (03-01-2026)](https://blog.digitrace.de/2026/01/using-adcs-to-attack-https-enabled-wsus-clients/), de donde salen las citas, y se integró en Certipy por el PR #344. Fechas de enforcement y valores de registro, de [KB5014754](https://support.microsoft.com/en-us/topic/kb5014754-certificate-based-authentication-changes-on-windows-domain-controllers-ad2c23b0-15d8-4340-a468-4d4f3b188f16) (consultado 2026-12-26). Strong mapping en [[39 - Primer de ADCS]] y [[17 - Pass the Certificate]].
