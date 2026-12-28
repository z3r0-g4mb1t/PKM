---
tags:
  - Active-Directory
  - Entra-ID
  - Pentesting/Post-Explotacion
Descripción: "Ya eres DA y quieres el tenant: silver ticket de Seamless SSO con AZUREADSSOACC$, abuso de la cuenta de sync y el salto a un usuario Global Admin sincronizado"
Fecha de actualización: 2026-12-28
Nota previa: "[[75 - Entra Connect y la sincronización de identidades]]"
Nota siguiente: "[[77 - El Primary Refresh Token]]"
Area: "[[AD Identidad híbrida.base|Identidad híbrida]]"
---

Eres Domain Admin y el objetivo es el tenant de Entra ID. El dominio ya te da, sin tocar la nube, varias llaves de la nube — porque la autenticación híbrida ancla parte de su confianza en objetos del AD que ahora controlas.

# El silver ticket de Seamless SSO (`AZUREADSSOACC$`)

Seamless SSO hace el *sign-in* silencioso emitiendo un ticket Kerberos para un SPN de Azure, cifrado con la clave de una cuenta de equipo del dominio: <mark style="background: #ADCCFFA6;">`AZUREADSSOACC$`</mark>. Entra confía en ese ticket. La consecuencia es demoledora:

1. Haces **DCSync** del hash NT de `AZUREADSSOACC$` ([[33 - DCSync]]).
2. Con ese hash **forjas un *silver ticket*** para el SPN de Azure (`https://autologon.microsoftazuread-sso.com`) a nombre del usuario que quieras — igual que cualquier silver ticket ([[61 - Silver ticket]]), pero el servicio es la nube.
3. Presentas el ticket y <mark style="background: #FFB86CA6;">entras en Entra ID como ese usuario, sin su contraseña y **saltando el MFA**</mark> (el ticket Kerberos *es* la prueba de identidad; Seamless SSO está pensado para ser transparente).

```powershell
# AADInternals forja el ticket de acceso a la nube con el hash de AZUREADSSOACC$
Import-Module AADInternals
$at = New-AADIntKerberosTicket -Hash <NT de AZUREADSSOACC$> -UserPrincipalName victima@corp.com
```

<mark style="background: #FF5582A6;">Y es persistencia de primera</mark>: la contraseña de `AZUREADSSOACC$` **no rota por defecto nunca** (al contrario que las cuentas de equipo normales). Un hash robado hoy vale durante años, salvo que un admin la rote a mano — es el "krbtgt de la nube".

# Abusar de la cuenta de sincronización

La otra vía directa es la cuenta de sync que robaste en [[75 - Entra Connect y la sincronización de identidades]]:

- La cuenta **cloud** (`Sync_…`) se autentica al tenant con el rol *Directory Synchronization Accounts*, que suele **saltar el Conditional Access** y permite escribir objetos sincronizados (y, con *password writeback*, resetear contraseñas on-prem desde la nube).
- Si el tenant usa **PHS**, con la cuenta de sync puedes **inyectar/forzar** el material de autenticación de usuarios sincronizados, o simplemente usar los hashes que ya controlas tras el DCSync.

# El salto más fácil: un admin sincronizado

Antes de forjar nada, mira lo barato: <mark style="background: #8000E1A6;">es habitual que una cuenta on-prem privilegiada sea **también** Global Admin del tenant</mark> (o que un GA tenga su cuenta sincronizada desde el AD). Si ya tienes su hash del NTDS y el tenant usa PHS, te autenticas como ella en la nube con un pass-the-hash a Office 365 — sin silver ticket. Enumera qué usuarios sincronizados tienen roles de directorio altos (con la propia cuenta de sync o `roadrecon`) y apunta a esos.

# Golden SAML (federado)

Si hay AD FS, el **Golden SAML** de [[75 - Entra Connect y la sincronización de identidades]] es la vía equivalente: el certificado de firma de tokens te deja emitir aserciones SAML de cualquier usuario, con MFA ya "satisfecho", y sobrevive a cambios de contraseña.

> [!warning]+ Detección y OPSEC
> El *sign-in* resultante aparece en los logs de Entra, pero con señales sutiles que lo delatan: un inicio de sesión desde una IP/dispositivo que no cuadra, o un token de Seamless SSO para un usuario que no debería. La rotación de `AZUREADSSOACC$` (equiparable a rotar krbtgt) y tratar la cuenta de sync como privilegiada son las defensas. La telemetría híbrida está en [[79 - Detección y OPSEC en identidad híbrida]].
>
> Fuentes: [AADInternals — Kerberos/Seamless SSO](https://aadinternals.com/post/on-prem_admin/), [Horizon3 — On-prem misconfig to Entra tenant compromise](https://horizon3.ai/attack-research/n0-attack-paths/on-prem-misconfigurations-lead-to-entra-tenant-compromise/), [dirkjanm — Azure AD connect for red teamers](https://dirkjanm.io/).

> [!example]+ Proyecto del catálogo
> El [[31 - Inferencia de Conditional Access en Entra ID]] reconstruye desde fuera qué políticas protegen el tenant, usando los códigos AADSTS como oráculo y sin credenciales de administrador.
