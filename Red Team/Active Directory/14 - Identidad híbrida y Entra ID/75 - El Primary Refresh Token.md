---
tags:
  - Active-Directory
  - Entra-ID
  - Windows
  - Pentesting/Post-Explotacion
Descripción: "El PRT como credencial de SSO de un equipo unido a Entra: robarlo de un endpoint ya comprometido (pass-the-PRT), device code phishing y lo que lo frena (token protection, TPM)"
Fecha de actualización: 2026-11-23
Nota previa: "[[74 - Del on-prem a la nube]]"
Nota siguiente: "[[76 - De la nube al on-prem]]"
Area: "[[AD Identidad híbrida.base|Identidad híbrida]]"
---
---

El <mark style="background: #ADCCFFA6;">**Primary Refresh Token (PRT)** es el "TGT de la nube": un token de larga vida que Entra emite a un dispositivo unido/registrado al iniciar sesión y que concede **SSO a todas las aplicaciones de Entra**</mark>. Vive en `CloudAP` dentro de `LSASS`, se renueva cada ~4 horas y dura hasta **90 días**. Para el atacante de AD es el puente natural: ya tomas estaciones de trabajo en el movimiento lateral ([[44 - Movimiento lateral]]); de una unida a Entra puedes llevarte su identidad cloud.

# Pass-the-PRT

El ataque roba el PRT (y su **clave de sesión**, cifrada con una clave del dispositivo) y lo reutiliza desde fuera para acuñar tokens como el usuario:

- <mark style="background: #FFB86CA6;">Con **admin local** sobre el equipo</mark>, se extrae de la memoria de CloudAP con Mimikatz (`sekurlsa::cloudap`) o derivando la clave del dispositivo. Con el PRT y la *session key* generas una *PRT cookie* (`x-ms-RefreshTokenCredential`) y la inyectas en un navegador o en `roadtx` para obtener tokens de cualquier app.
- <mark style="background: #FFB8EBA6;">Incluso **sin admin**</mark>, en el contexto del usuario, `ROADtoken` pide la cookie al proceso `BrowserCore`/CloudAP vía la API interna `RequestAADRefreshToken` — suficiente para muchos flujos.

```powershell
# En el endpoint (contexto de usuario): obtener la PRT cookie
.\ROADToken.exe <nonce>
# Desde el atacante: cambiar la cookie por tokens con roadtx (ROADtools)
roadtx prtauth --prt-cookie <cookie> -r https://graph.microsoft.com
```

<mark style="background: #FF5582A6;">El PRT lleva la reclamación de MFA</mark>: reutilizarlo **salta el MFA y buena parte del Conditional Access**, porque para Entra la sesión ya está "probada" en un dispositivo conocido. Los *access tokens* que acuñas duran ~1 h, pero el PRT te deja renovarlos durante toda su vida.

# Device code phishing → PRT

Sin tocar un endpoint, la vía 2025 es el **device code phishing** (dirkjanm; campaña **Storm-2372**): engañas a la víctima para que autorice un *device code* de la app **Microsoft Authentication Broker**, y ese *refresh token* se **eleva a un PRT completo** registrando un dispositivo tuyo. Resultado: un PRT de la víctima sin malware en su equipo.

# De aquí, a todo

Con tokens de Graph como la víctima enumeras y pivotas en el tenant (`roadrecon`, `GraphRunner`); si la víctima es Global Admin, es el tenant entero. Y si el equipo es **híbrido** (unido a AD *y* a Entra), el PRT más el contexto local encadenan en los dos sentidos.

> [!warning]+ Lo que lo frena (y hay que comprobar)
> - **Claves ligadas a hardware (TPM)**: si la clave del dispositivo está en el TPM, no puedes exfiltrar la *session key* — el PRT no se reutiliza fuera del equipo. Es la defensa de fondo.
> - **Token Protection** (*token binding* de sesión, en GA progresivo): ata el token al dispositivo, rompiendo el replay.
> - **CAE** (Continuous Access Evaluation) revoca tokens casi en tiempo real ante cambios de riesgo.
> - **Entra ID Protection** tiene la alerta *"intento de acceso al PRT"*, pero solo dispara con Defender for Endpoint desplegado.

> [!info]+ Fuentes
> [dirkjanm — Digging into PRTs](https://dirkjanm.io/digging-further-into-the-primary-refresh-token/) y [device code / broker](https://dirkjanm.io/phishing-for-primary-refresh-tokens-and-windows-hello-keys/), [ROADtools (roadrecon/roadtx)](https://github.com/dirkjanm/ROADtools), [Pulse Security — PRT exploitation](https://pulsesecurity.co.nz/articles/exploiting-entraid-prt), [Microsoft — Storm-2372 device code phishing](https://www.microsoft.com/en-us/security/blog/). OPSEC en [[77 - Detección y OPSEC en identidad híbrida]].
