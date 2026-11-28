---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Post-Explotacion
  - Tipo/Deteccion
Descripción: "Persistencia por certificados: robo de certs (THEFT), golden certificate con la clave de la CA (DPERSIST), y qué telemetría deja todo el abuso de AD CS"
Fecha de actualización: 2026-11-22
Nota previa: "[[41 - Mapeo débil y ESCs modernos (ESC9-ESC16)]]"
Nota siguiente: "[[43 - Acceso privilegiado]]"
Area: "[[AD ADCS.base|ADCS]]"
---
---

AD CS no es solo escalada: es **persistencia de primera**. Un certificado sobrevive al cambio de contraseña, y la clave privada de la CA permite forjar certificados de cualquiera indefinidamente. Esta nota cierra el sub-tema con las técnicas de persistencia (*THEFT* y *DPERSIST* en la nomenclatura de SpecterOps) y la telemetría de todo el tema.

# THEFT — robar certificados existentes

Antes de forjar, muchas veces basta **robar** un certificado ya emitido:

- **Exportar del almacén**: con acceso a un host, exporta los `.pfx` con su clave privada del almacén de usuario/máquina. `certipy find -u ... -stdout` ayuda a localizarlos; en Windows, `mimikatz crypto::certificates /export` o `Certify request`. <mark style="background: #FFB86CA6;">Un certificado robado = la cuenta, hasta que caduque</mark>.
- **UnPAC-the-hash**: al autenticar por certificado (PKINIT), el TGT trae el NT hash de la cuenta en el PAC — `certipy auth` lo extrae. Un certificado se convierte así en hash NT y habilita [[13 - Pass the Hash (PtH)]].
- **DPAPI**: las claves privadas de certificados de usuario están protegidas por DPAPI; con la masterkey del usuario (ver [[08 - Ataque a Credential Manager y DPAPI]]) se descifran.

# DPERSIST1 — Golden Certificate (forjar con la clave de la CA)

<mark style="background: #FF5582A6;">Si consigues la clave privada de la CA (su `.pfx`), puedes **forjar certificados de autenticación de cualquier usuario**, para siempre</mark> — el equivalente ADCS del Golden Ticket. No dependes de ninguna plantilla ni de la CA en línea: firmas tú.

```shell-session
# 1. Robar la clave de la CA (con admin en el host de la CA)
$ certipy ca -backup -ca 'INLANEFREIGHT-CA' -u admin@inlanefreight.local -p pass
# ...o en Windows: certsrv / mimikatz crypto::cng + export del almacén de la CA
# 2. Forjar un certificado de administrator firmado por la CA
$ certipy forge -ca-pfx INLANEFREIGHT-CA.pfx -upn administrator@inlanefreight.local -subject 'CN=Administrator'
# 3. Autenticar
$ certipy auth -pfx administrator_forged.pfx -dc-ip 172.16.5.5
```

<mark style="background: #8000E1A6;">La diferencia con el Golden Ticket</mark>: el golden ticket se invalida rotando `krbtgt` (dos veces); el golden certificate **solo** se invalida revocando el certificado de la CA y reconstruyendo la PKI — mucho más doloroso. Por eso es una persistencia tan temida.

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

> [!important]+ Material de informe
> Para el pentest, los hallazgos de ADCS son de severidad **crítica** aunque no los explotes: una plantilla ESC1, un ESC8 sin EPA o una CA con SAN arbitrario son rutas directas a DA. Recomienda: strong mapping en Full Enforcement (ya por defecto), quitar `EDITF_ATTRIBUTESUBJECTALTNAME2`, EPA+HTTPS en la web de la CA, revisar `Enrollee Supplies Subject` y las ACL de plantillas/CA, y proteger la clave de la CA (HSM). Herramientas defensivas: `Certipy find` en modo auditoría, `PSPKIAudit`, `Locksmith`.

> [!info]+ Fuentes
> [SpecterOps — Certified Pre-Owned (THEFT/DPERSIST)](https://posts.specterops.io/certified-pre-owned-d95910965cd2), [Certipy wiki — golden certificate](https://github.com/ly4k/Certipy/wiki), [Locksmith](https://github.com/jakehildreth/Locksmith), [MDI — AD CS alerts](https://learn.microsoft.com/en-us/defender-for-identity/alerts-overview). OPSEC general en [[66 - OPSEC en AD - el modelo de detección y el mindset]]; uso del certificado en [[15 - Pass the Certificate]].
