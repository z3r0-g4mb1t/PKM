---
tags:
  - Active-Directory
  - Entra-ID
  - Pentesting/Post-Explotacion
Descripción: "Tienes un rol privilegiado en el tenant y quieres el AD: empujar scripts por Intune como SYSTEM, el servidor de Connect, password writeback y el abuso del Cloud Kerberos Trust"
Fecha de actualización: 2026-11-23
Nota previa: "[[77b - FOCI - la familia de client IDs]]"
Nota siguiente: "[[79 - Detección y OPSEC en identidad híbrida]]"
Area: "[[AD Identidad híbrida.base|Identidad híbrida]]"
---

El sentido inverso: tienes un rol alto en el tenant —típicamente **Global Admin** conseguido por *phishing*, robo de token o la vía de [[77 - El Primary Refresh Token]]— y quieres bajar al Active Directory on-prem. La nube no habla Kerberos, pero controla las **tuberías de gestión** que llegan a los equipos del dominio.

# Intune: empujar código como SYSTEM

<mark style="background: #FF5582A6;">La vía más fiable es la gestión de dispositivos</mark>. Un Global Admin (o un *Intune Administrator*) puede desplegar a los equipos inscritos un **script de PowerShell** o una **app Win32**, que Intune ejecuta como `NT AUTHORITY\SYSTEM`:

```text
Intune → Devices → Scripts and remediations → añadir script → asignar al grupo "All devices"
```

Muchos de esos equipos son **híbridos** (unidos a AD y a Entra), así que un script ejecutado ahí te da SYSTEM **dentro del dominio** — un *foothold* on-prem desde la consola cloud, sin exploits. De ahí arranca el movimiento lateral y la escalada habituales ([[46 - Movimiento lateral]], [[45 - Acceso privilegiado]]). <mark style="background: #FFB86CA6;">Es el pivote cloud→on-prem por defecto en 2026</mark> porque no depende de ninguna vulnerabilidad, solo del privilegio.

# El servidor de Entra Connect y el password writeback

- El servidor de **Connect** es un equipo on-prem unido al dominio: si puedes alcanzarlo (p. ej. empujándole un script por Intune, o porque es gestionado desde la nube), tomarlo te da la cuenta de sync y, con ella, **DCSync** ([[75 - Entra Connect y la sincronización de identidades]]).
- Con **password writeback** activo (parte de SSPR), un cambio de contraseña en la nube se propaga al on-prem. Si el *scope* de writeback incluye cuentas privilegiadas (misconfig frecuente), un GA puede **resetear la contraseña de una cuenta on-prem** y usarla.

# Cloud Kerberos Trust

Si la organización usa **Windows Hello for Business con Cloud Kerberos Trust**, Entra puede emitir un TGT parcial que el DC on-prem acepta. dirkjanm demostró que, con control del tenant, <mark style="background: #8000E1A6;">se puede pedir a Entra un TGT parcial a nombre de **cualquier** usuario on-prem —incluido un Domain Admin— y canjearlo en el DC por un TGT completo</mark>, convirtiéndose en esa cuenta sin conocer su contraseña. El fallo nace del objeto tipo `krbtgt` (`AzureADKerberos`) que el *trust* crea en el AD y de la confianza que el DC deposita en lo que firma Entra. Es la vía más directa de "Global Admin → Domain Admin" donde está configurado.

# Y de ahí, dominación clásica

Cualquiera de estas te deja con ejecución o una credencial on-prem; a partir de ahí es el AD de siempre: enumeras, escalas y, si procede, dominas el dominio ([[59 - Primer de dominación de dominio]]). La diferencia es el **punto de entrada**: vino de la nube, no de un phishing de correo on-prem.

> [!warning]+ Detección y OPSEC
> El despliegue de scripts por Intune queda registrado en el tenant (y un script que ejecuta `cmd`/`powershell` sospechoso lo ve el EDR del endpoint); el abuso del writeback deja eventos de cambio de contraseña con origen cloud; el Cloud Kerberos Trust genera tickets anómalos. En Red Team se elige el equipo objetivo, no se empuja a "All devices". Telemetría en [[79 - Detección y OPSEC en identidad híbrida]].
>
> Fuentes: [dirkjanm — Obtaining DA from Azure AD via Cloud Kerberos Trust](https://dirkjanm.io/obtaining-domain-admin-from-azure-ad-by-abusing-cloud-kerberos-trust/), [SpecterOps — Intune attack paths](https://posts.specterops.io/), [Microsoft — Intune PowerShell scripts](https://learn.microsoft.com/en-us/mem/intune/apps/intune-management-extension).
