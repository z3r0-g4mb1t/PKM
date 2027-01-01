---
tags:
  - Active-Directory
  - Entra-ID
  - Windows
  - Pentesting/Post-Explotacion
Descripción: "El PRT como credencial de SSO de un equipo unido a Entra: robarlo de un endpoint ya comprometido (pass-the-PRT), device code phishing y lo que lo frena (token protection, TPM)"
Fecha de actualización: 2026-12-26
Nota previa: "[[76 - Del on-prem a la nube]]"
Nota siguiente: "[[77b - FOCI - la familia de client IDs]]"
Area: "[[AD Identidad híbrida.base|Identidad híbrida]]"
---

El <mark style="background: #ADCCFFA6;">**Primary Refresh Token (PRT)** es el "TGT de la nube": un token de larga vida que Entra emite a un dispositivo unido/registrado al iniciar sesión y que concede **SSO a todas las aplicaciones de Entra**</mark>. Vive en `CloudAP` dentro de `LSASS`, se renueva cada ~4 horas y dura hasta **90 días**. Para el atacante de AD es el puente natural: ya tomas estaciones de trabajo en el movimiento lateral ([[46 - Movimiento lateral]]); de una unida a Entra puedes llevarte su identidad cloud.

# Cómo está protegido: las tres claves

Para saber qué hace falta robar hay que saber qué protege qué. El registro del dispositivo genera dos pares de claves, y Entra emite una tercera pieza:

| Pieza | Para qué |
| --- | --- |
| **Device key** (`dkpub`/`dkpriv`) | Identifica al dispositivo. «On a device with a valid and functioning TPM, the device key is secured by the TPM preventing any malicious access» |
| **Transport key** (`tkpub`/`tkpriv`) | Recibe la clave de sesión. También protegida por el TPM |
| **Session key** | Cifrada con `tkpub`, «can only be decrypted by the private transport key (tkpriv) secured by the TPM» |

<mark style="background: #FF5582A6;">La clave de sesión es la pieza que de verdad importa</mark>, porque es «the Proof-of-Possession (POP) key for any requests sent to Microsoft Entra ID». Y la frase que explica por qué un PRT suelto no basta: «Microsoft Entra **invalidates any requests from the device that aren't signed by the corresponding session key**».

<mark style="background: #8000E1A6;">De ahí la forma del ataque</mark>: no se roba «el PRT», se roba el PRT **y la capacidad de firmar con su clave de sesión**. Con TPM funcionando, lo segundo no sale del equipo — por eso pass-the-PRT se ejecuta *desde* la máquina (pidiendo la cookie ya firmada) en vez de exfiltrar material y usarlo fuera.

> [!important]+ El PRT es opaco, y eso cambia qué puedes inspeccionar
> «A PRT is an opaque blob sent from Microsoft Entra whose contents aren't known to any client components». No es un JWT que puedas abrir y leer como un TGT: no vas a inspeccionar sus claims ni a modificarlo. Lo que llevas es una caja negra más una firma. Por eso el flujo práctico es siempre *pedirle al sistema que la use*, nunca *entenderla*.

# Pass-the-PRT

El ataque roba el PRT (y su **clave de sesión**, cifrada con una clave del dispositivo) y lo reutiliza desde fuera para acuñar tokens como el usuario:

- <mark style="background: #FFB86CA6;">Con **admin local** sobre el equipo</mark>, se extrae de la memoria de CloudAP con Mimikatz (`sekurlsa::cloudap` — ojo: **no figura en el wiki de mimikatz**, es conocimiento de comunidad, ver [[01 - Módulos clave de Mimikatz]]) o derivando la clave del dispositivo. Con el PRT y la *session key* generas una *PRT cookie* (`x-ms-RefreshTokenCredential`) y la inyectas en un navegador o en `roadtx` para obtener tokens de cualquier app.
- <mark style="background: #FFB8EBA6;">Incluso **sin admin**</mark>, en el contexto del usuario, `ROADtoken` pide la cookie al proceso `BrowserCore`/CloudAP vía la API interna `RequestAADRefreshToken` — suficiente para muchos flujos.

```powershell
# En el endpoint (contexto de usuario): obtener la PRT cookie
.\ROADToken.exe <nonce>
# Desde el atacante: cambiar la cookie por tokens con roadtx (ROADtools)
roadtx prtauth --prt-cookie <cookie> -r https://graph.microsoft.com
```

<mark style="background: #FF5582A6;">El PRT lleva la reclamación de MFA</mark>, y eso está confirmado por Microsoft: «when an MFA-based PRT is used to request tokens for applications, the MFA claim is **transferred to those app tokens**». Reutilizarlo salta, por tanto, el segundo factor.

> [!warning]+ Pero "salta el Conditional Access" está mal dicho
> Es el matiz que corrige la mayoría del material. Microsoft dice que «Microsoft Entra Conditional Access policies **aren't evaluated when PRTs are issued**» — ni al emitirlo ni al renovarlo. <mark style="background: #FFB8EBA6;">El Conditional Access no se evalúa en el PRT: se evalúa al **pedir tokens**</mark>, y lo hace sobre los claims de dispositivo y usuario que el PRT transporta («it carries device and user claims, which are evaluated by Microsoft Entra ID to enforce Conditional Access policies»).
>
> La diferencia importa para el informe y para predecir qué funcionará: no estás esquivando el CA, estás **heredando el claim de dispositivo conforme** de una máquina que sí lo cumple. Una política que exija dispositivo conforme te deja pasar porque el equipo de la víctima lo es; una que exija una ubicación de red concreta, o una sesión reautenticada por frecuencia de inicio de sesión, puede seguir frenándote. Los *access tokens* que acuñas duran ~1 h, pero el PRT te deja renovarlos durante toda su vida.

# Device code phishing → PRT

Sin tocar un endpoint, la vía 2025 es el **device code phishing** (dirkjanm; campaña **Storm-2372**): engañas a la víctima para que autorice un *device code* de la app **Microsoft Authentication Broker**, y ese *refresh token* se **eleva a un PRT completo** registrando un dispositivo tuyo. Resultado: un PRT de la víctima sin malware en su equipo.

# De aquí, a todo

Y antes de pivotar, un paso que multiplica lo que acabas de robar: si el refresh token que obtienes pertenece a una app de la familia FOCI, se canjea por tokens de **cualquier otra app first-party de Microsoft**, con los permisos de esa otra app. De un token de Teams a Azure Resource Manager en una orden — ver [[77b - FOCI - la familia de client IDs]].

Con tokens de Graph como la víctima enumeras y pivotas en el tenant (`roadrecon`, `GraphRunner`); si la víctima es Global Admin, es el tenant entero. Y si el equipo es **híbrido** (unido a AD *y* a Entra), el PRT más el contexto local encadenan en los dos sentidos.

> [!warning]+ Lo que lo frena (y hay que comprobar)
> - **Claves ligadas a hardware (TPM)**: es la defensa de fondo. Sin poder firmar con la clave de sesión, el PRT no se reutiliza fuera del equipo.
> - <mark style="background: #FF5582A6;">**Pero solo en Windows**</mark>: Microsoft dice explícitamente que «Android, iOS, and Linux **do not support hardware binding** for PRTs». En esas plataformas la premisa de la defensa no existe. Y sobre Linux añade algo más llamativo: «theoretically, apps other than Microsoft Edge can also request this cookie from Broker since there's no app identity on the Linux platform». Si el objetivo tiene estaciones Linux unidas a Entra, ahí es donde hay que mirar.
> - **Token Protection** (*token binding* de sesión): ata el token al dispositivo y rompe el replay. No aparece en la página del PRT, así que confirma su estado en el tenant antes de contar con ello o descartarlo.
> - **CAE** (Continuous Access Evaluation) revoca tokens casi en tiempo real ante cambios de riesgo.
> - **Frecuencia de inicio de sesión**: «organizations can require users re-authenticate» — es el control que acorta de verdad la ventana de 90 días.
> - **Entra ID Protection** tiene la alerta *"intento de acceso al PRT"*, pero solo dispara con Defender for Endpoint desplegado.
>
> Un último dato útil para entender los límites: «a PRT isn't issued if the corresponding device key signature can't be validated», y los refresh tokens de usuarios no-SSO «not bound to the device» — es decir, <mark style="background: #FFB8EBA6;">no todo token de Entra está ligado al dispositivo</mark>, solo el PRT y lo que cuelga de él.
> [!info]+ Fuentes
> [dirkjanm — Digging into PRTs](https://dirkjanm.io/digging-further-into-the-primary-refresh-token/) y [device code / broker](https://dirkjanm.io/phishing-for-primary-refresh-tokens-and-windows-hello-keys/), [ROADtools (roadrecon/roadtx)](https://github.com/dirkjanm/ROADtools), [Pulse Security — PRT exploitation](https://pulsesecurity.co.nz/articles/exploiting-entraid-prt), [Microsoft — Storm-2372 device code phishing](https://www.microsoft.com/en-us/security/blog/). Mecánica de claves, vida útil, claims de MFA y la salvedad de plataforma, citadas de [Microsoft — What is a Primary Refresh Token?](https://learn.microsoft.com/en-us/entra/identity/devices/concept-primary-refresh-token) (consultado 2026-12-26). OPSEC en [[79 - Detección y OPSEC en identidad híbrida]].
