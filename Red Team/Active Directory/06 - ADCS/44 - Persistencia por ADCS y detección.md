---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Post-Explotacion
  - Tipo/Deteccion
Descripción: "Persistencia por certificados: robo de certs (THEFT), golden certificate con la clave de la CA (DPERSIST), y qué telemetría deja todo el abuso de AD CS"
Fecha de actualización: 2026-12-26
Nota previa: "[[43 - Mapeo débil y ESCs modernos (ESC9-ESC17)]]"
Nota siguiente: "[[45 - Acceso privilegiado]]"
Area: "[[AD ADCS.base|ADCS]]"
---

AD CS no es solo escalada: es **persistencia de primera**. Un certificado sobrevive al cambio de contraseña, y la clave privada de la CA permite forjar certificados de cualquiera indefinidamente. Esta nota cierra el sub-tema con las técnicas de persistencia (*THEFT* y *DPERSIST* en la nomenclatura de SpecterOps) y la telemetría de todo el tema.

# THEFT — robar certificados existentes

Antes de forjar, muchas veces basta **robar** un certificado ya emitido:

- **Exportar del almacén**: con acceso a un host, exporta los `.pfx` con su clave privada del almacén de usuario/máquina. `certipy find -u ... -stdout` ayuda a localizarlos; en Windows, `mimikatz crypto::certificates /export` o `Certify request`. <mark style="background: #FFB86CA6;">Un certificado robado = la cuenta, hasta que caduque</mark>.
- **UnPAC-the-hash**: al autenticar por certificado (PKINIT), el TGT trae el NT hash de la cuenta en el PAC — `certipy auth` lo extrae. Un certificado se convierte así en hash NT y habilita [[15 - Pass the Hash (PtH)]].
- **DPAPI**: las claves privadas de certificados de usuario están protegidas por DPAPI; con la masterkey del usuario (ver [[10 - Ataque a Credential Manager y DPAPI]]) se descifran.

# DPERSIST1 — Golden Certificate (forjar con la clave de la CA)

<mark style="background: #FF5582A6;">Si consigues la clave privada de la CA (su `.pfx`), puedes **forjar certificados de autenticación de cualquier usuario**</mark> — el equivalente ADCS del Golden Ticket. No dependes de ninguna plantilla ni de que la CA esté en línea: firmas tú.

El porqué funciona está documentado en la wiki de Certipy, y es más interesante que el "firmas tú": al validar un certificado el KDC «only verifies the signature, validity period, revocation status (if checked), and critical extensions», y <mark style="background: #8000E1A6;">«does not check if that specific certificate was actually recorded in the CA's issuance database»</mark>. Esa es la clave: un certificado forjado **nunca pasó por la CA**, así que no existe en su base de datos de emisión — y al KDC le da igual. Consecuencia operativa directa: no genera `4886`/`4887`, los eventos con los que se caza todo lo demás de este sub-tema.

```shell-session
# 1. Robar la clave de la CA (requiere ManageCA + ManageCertificates sobre ella)
$ certipy ca -u 'administrator@inlanefreight.local' -p 'pass' -target 'CA.INLANEFREIGHT.LOCAL' \
      -config 'CA.INLANEFREIGHT.LOCAL\INLANEFREIGHT-CA' -backup
# 2. Forjar un certificado de administrator firmado por la CA
$ certipy forge -ca-pfx INLANEFREIGHT-CA.pfx -upn administrator@inlanefreight.local \
      -sid 'S-1-5-21-...-500' -subject 'CN=Administrator' -crl 'ldap:///'
# 3. Autenticar
$ certipy auth -pfx administrator_forged.pfx -dc-ip 172.16.5.5
```

> [!danger]+ Dos flags sin los que la forja falla
> Son los dos errores que más hacen abandonar este ataque creyendo que "no funciona":
>
> **`-crl`** — la wiki avisa: «if the `-crl` option is omitted when forging, authentication **might fail**», con el error `KDC_ERROR_CLIENT_NOT_TRUSTED(Reserved for PKINIT)`. El certificado forjado necesita apuntar a un punto de distribución de CRL; `ldap:///` sirve de marcador.
>
> **`-sid`** — <mark style="background: #FFB86CA6;">desde Full Enforcement (feb-2025) un certificado sin la extensión de SID no mapea a nadie</mark>, y uno forjado tampoco escapa a esa regla ([[43 - Mapeo débil y ESCs modernos (ESC9-ESC17)]]). Forjar sin `-sid` produce un certificado perfectamente firmado y perfectamente inútil. Es la diferencia entre un golden certificate de 2021 y uno de 2026.
>
> Otros flags útiles de `forge`: `-validity-period` (cuánto dura tu persistencia), `-serial`, `-issuer`, `-template` y `-application-policies`.

<mark style="background: #ADCCFFA6;">La diferencia con el Golden Ticket</mark>: el golden ticket se invalida rotando `krbtgt` (dos veces); el golden certificate **solo** se invalida revocando el certificado de la CA y reconstruyendo la PKI — mucho más doloroso. Por eso es una de las persistencias más temidas, y por eso proteger la clave de la CA en un HSM es la recomendación que de verdad importa en el informe.

> [!warning]+ Lo que no he podido verificar sobre la revocación
> Circula mucho que «el KDC no comprueba la revocación en PKINIT, así que revocar el certificado robado no sirve de nada». <mark style="background: #FFB8EBA6;">No he encontrado fuente primaria que lo afirme</mark>: `KB5014754` no menciona revocación en absoluto, y la wiki de Certipy solo dice «revocation status (**if checked**)», es decir, deja el defecto sin especificar. Un comentario de la misma wiki apunta en esa dirección —«the KDC doesn't typically perform an active CRL lookup during initial TGT issuance for performance reasons»— pero es una afirmación de la herramienta, no de Microsoft.
>
> Lo que **sí** está documentado y basta para el informe: SpecterOps verifica que «these certificates will still be usable even if the user (or computer) **resets their password**», y que sirven «for as long as the certificate is valid». <mark style="background: #FF5582A6;">Ese es el dato que hay que trasladar al cliente</mark>: resetear la contraseña del usuario comprometido **no** cierra la puerta, y la ventana real de persistencia es la vigencia del certificado. En el caso forjado, además, no hay nada que revocar: nunca lo emitió la CA.
# DPERSIST2/3 — CA ilegítima y misconfig

- **DPERSIST2**: añadir un certificado de CA **controlado por ti** al contenedor `NTAuthCertificates` → cualquier certificado que firmes con tu CA es aceptado para autenticación en el dominio. Requiere control del objeto (normalmente ya eres DA), pero es persistencia que sobrevive a limpiezas parciales.
- **DPERSIST3**: dejar una **misconfiguración** (una plantilla ESC1, un derecho de inscripción) como puerta trasera para re-escalar más tarde.

# La telemetría de todo el sub-tema

| Acción | Evento | Fidelidad |
| --- | --- | --- |
| Emisión de certificado | `4886` (solicitud recibida) / `4887` (emitido) en la CA | Alta — con SAN anómalo, muy alta |
| Logon por certificado | `4768` (TGT) con información de certificado, origen inusual | Media-alta |
| Cambio de plantilla (ESC4) | `4899`/`4900` (plantilla modificada) | Muy alta |
| Cambio de config de CA (ESC6/7) | eventos de la CA / `4890` | Alta |
| Cambio de UPN (ESC9/10/16) | `4738` (cuenta modificada) sobre `userPrincipalName` | Alta |

<mark style="background: #FF5582A6;">El indicador más potente del lado defensor es correlar la **emisión** (`4887`) con un SAN/UPN que no corresponde al solicitante</mark>, y un logon PKINIT posterior. `Microsoft Defender for Identity` incorporó detecciones específicas de abuso de AD CS (ESC1, ESC8, golden certificate) desde 2023.


> [!danger]+ Octubre de 2025: todo certificado debe venir del NTAuth store
> El endurecimiento que cierra una de las vías de persistencia de esta nota, y que falta en casi todo el material. `CVE-2025-26647` (`KB5057784`) despliega por fases una comprobación nueva: <mark style="background: #FF5582A6;">«all certificates must be issued by authorities that are a part of **NTAuth store**»</mark>.
>
> | Fase | Fecha | Qué pasa |
> | --- | --- | --- |
> | Audit | abril de 2025 | Requiere `AllowNtAuthPolicyBypass` a `2` |
> | Enforced by default | julio de 2025 | |
> | Enforcement | octubre de 2025 | Se retira el soporte de `AllowNtAuthPolicyBypass` |
>
> <mark style="background: #8000E1A6;">Esto va directo contra DPERSIST2</mark>: la gracia de meter tu propia CA en `NTAuthCertificates` era que el dominio aceptase lo que tú firmaras — y lo que hace este cambio es exigir, sin excepción posible, que la cadena pase por ese almacén. No lo mata (si consigues escribir en `NTAuthCertificates` sigues dentro), pero **elimina los atajos** que dependían de que el DC aceptase cadenas de fuera de él. Donde antes bastaba una CA tuya confiada por otra vía, ahora hace falta el objeto del directorio.
>
> Y un matiz de método, igual que con las otras oleadas: estas fechas son el **calendario publicado** por Microsoft. La página está redactada en futuro, así que compruébalas contra el nivel de parche del DC antes de dar por cerrada o abierta una vía.

> [!important]+ Material de informe
> Para el pentest, los hallazgos de ADCS son de severidad **crítica** aunque no los explotes: una plantilla ESC1, un ESC8 sin EPA o una CA con SAN arbitrario son rutas directas a DA. Recomienda: strong mapping en Full Enforcement (ya por defecto), quitar `EDITF_ATTRIBUTESUBJECTALTNAME2`, EPA+HTTPS en la web de la CA, revisar `Enrollee Supplies Subject` y las ACL de plantillas/CA, y proteger la clave de la CA (HSM). Herramientas defensivas: `Certipy find` en modo auditoría, `PSPKIAudit`, `Locksmith`.

> [!info]+ Fuentes
> [SpecterOps — Certified Pre-Owned (THEFT/DPERSIST)](https://specterops.io/blog/2021/06/17/certified-pre-owned/), [Certipy wiki — Post-Exploitation](https://github.com/ly4k/Certipy/wiki/07-%E2%80%90-Post%E2%80%90Exploitation) (citas sobre la validación del KDC y los flags de `forge`, v5.0.0, consultada 2026-12-26), [Locksmith](https://github.com/jakehildreth/Locksmith), [MDI — AD CS alerts](https://learn.microsoft.com/en-us/defender-for-identity/alerts-overview). Fases de `CVE-2025-26647` / NTAuth store: [Latest Windows hardening guidance and key dates](https://support.microsoft.com/en-gb/topic/latest-windows-hardening-guidance-and-key-dates-eb1bd411-f68c-4d74-a4e1-456721a6551b) (consultado 2026-12-26). OPSEC general en [[68 - OPSEC en AD - el modelo de detección y el mindset]]; uso del certificado en [[17 - Pass the Certificate]].
