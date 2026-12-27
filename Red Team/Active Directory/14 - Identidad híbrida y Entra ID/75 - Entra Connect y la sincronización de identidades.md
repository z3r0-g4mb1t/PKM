---
tags:
  - Active-Directory
  - Entra-ID
  - Windows
  - Pentesting/Post-Explotacion
Descripción: "Los métodos de sincronización (PHS, PTA, AD FS, Seamless SSO), la cuenta de sync con derechos DCSync, y cómo robarla o parasitar el agente PTA desde el servidor de Connect"
Fecha de actualización: 2026-11-23
Nota previa: "[[74 - Identidad híbrida - el puente on-prem y la nube]]"
Nota siguiente: "[[76 - Del on-prem a la nube]]"
Area: "[[AD Identidad híbrida.base|Identidad híbrida]]"
---

El servidor de **Entra Connect** es el corazón del puente híbrido, y entender *cómo* sincroniza la autenticación decide qué ataque usar. Son cuatro modelos, no excluyentes.

# Los cuatro métodos de autenticación

| Método | Qué hace | Dónde se valida la contraseña |
| --- | --- | --- |
| **PHS** (Password Hash Sync) | sincroniza un hash **del** hash NT al tenant | en la **nube** |
| **PTA** (Pass-Through Auth) | un **agente** on-prem valida contra el AD a demanda | en el **on-prem** |
| **Federación (AD FS)** | AD FS on-prem emite tokens SAML | en el **on-prem** (AD FS) |
| **Seamless SSO** | *add-on* de PHS/PTA: *sign-in* silencioso por Kerberos vía `AZUREADSSOACC$` | — |

<mark style="background: #ADCCFFA6;">PHS es el más común y resiliente</mark>; cada modelo abre una puerta distinta, que vemos en [[76 - Del on-prem a la nube]]. Lo transversal a todos es la **cuenta de sincronización**.

# La cuenta de sincronización: privilegio a los dos lados

Entra Connect opera con dos identidades, y ambas son peligrosas:

- <mark style="background: #FFB86CA6;">La cuenta **on-prem** (`MSOL_…` o la gMSA que la sustituye) recibe por defecto los permisos **Replicate Directory Changes** y **Replicate Directory Changes All**</mark> — la pareja exacta que habilita **DCSync**. Robarla equivale a volcar el NTDS del dominio.

> [!important]+ Dos precisiones sobre esta cuenta que casi nadie escribe bien
> **El nombre de los permisos.** Microsoft los llama «Replicate Directory Changes» y «Replicate Directory Changes All», en infinitivo. Casi todo el material escribe «Replicat**ing**», y no es pedantería: si buscas el gerundio en la documentación oficial no encuentras nada, y si lo pones en un informe, el administrador que lo lea tampoco lo localizará en su consola.
>
> **La cuenta.** Las *Express settings* crean la cuenta en el contenedor `Users` del **dominio raíz del bosque**, con prefijo `MSOL_`, y Microsoft describe su contraseña como «a long, complex password that doesn't expire». <mark style="background: #FF5582A6;">Esos tres datos la hacen trivial de cazar</mark>: filtra por el prefijo en la raíz del bosque y comprueba quién más tiene esa pareja de permisos sobre el objeto de dominio ([[33 - DCSync]]).
>
> Y una salvedad de método: <mark style="background: #FFB8EBA6;">la página de Microsoft que documenta estos permisos **no usa la palabra DCSync** en ningún momento</mark>. Que esos dos permisos equivalgan a DCSync es una inferencia —correcta y universalmente aceptada, pero inferencia— que se apoya en qué derechos exige `IDL_DRSGetNCChanges`, no en una afirmación del fabricante.
- La cuenta **cloud** (`Sync_<servidor>…`, en el rol *Directory Synchronization Accounts*) puede escribir objetos sincronizados en el tenant y, con *password writeback* activo, cambiar contraseñas. En muchos tenants **salta el Conditional Access**.

# Robar la cuenta de sync

Con ejecución en el servidor de Connect (o admin local sobre él), <mark style="background: #FF5582A6;">`AADInternals` extrae ambas credenciales de la configuración local</mark> (las guarda cifradas con DPAPI en su base de datos):

```powershell
Import-Module AADInternals
Get-AADIntSyncCredentials      # devuelve el usuario/clave de la cuenta on-prem y de la cloud (Sync_)
```

Con la cuenta on-prem haces DCSync desde ahí mismo ([[33 - DCSync]]); con la cloud, te autenticas al tenant con permisos de sincronización. Es el motivo por el que el servidor de Connect es **Tier 0**: un admin local sobre él te da el dominio y el tenant de una sentada.

# Parasitar el agente PTA

Si el tenant usa **PTA**, el agente que valida las contraseñas vive on-prem — y recibe **cada contraseña en claro** que llega. Con control del servidor del agente:

```powershell
Install-AADIntPTASpy        # AADInternals: engancha el proceso del agente PTA
```

<mark style="background: #8000E1A6;">`PTASpy` convierte el agente en dos armas</mark>: registra en claro las contraseñas de todo el que se autentica (cosecha pasiva), y actúa de **backdoor** — hace que el agente acepte **cualquier** contraseña para cualquier usuario sincronizado, un acceso persistente que no toca ninguna credencial real. En PHS, el equivalente es extraer del proceso de sincronización los hashes NT que se están replicando.

# Golden SAML (si hay AD FS)

Con federación AD FS, el servidor AD FS firma los tokens SAML con su **certificado de firma de tokens**. Robarlo (es exportable con la clave DKM del AD, accesible por los admins de AD FS) permite forjar tokens SAML de **cualquier usuario con cualquier reclamación de MFA** — el **Golden SAML**, persistencia de tenant que sobrevive a cambios de contraseña e incluso a algunos *resets*. Fue la técnica del compromiso de SolarWinds.

> [!warning]+ Mitigaciones que cambian el juego
> Ejecutar la sincronización bajo una **gMSA** (default en instalaciones nuevas) limita el robo de la cuenta on-prem; tratar el servidor de Connect como **Tier 0** (sin admins de estación, sin navegación) corta el acceso inicial; y mover la validación a PHS reduce la superficie on-prem de PTA/AD FS. Nada de esto es habitual en entornos con años — por eso el ataque sigue siendo rentable.
>
> Fuentes: [AADInternals — Entra Connect](https://aadinternals.com/aadinternals/#entra-id-connect-functions), [Microsoft — opciones de autenticación híbrida](https://learn.microsoft.com/en-us/entra/identity/hybrid/connect/choose-ad-authn), [CISA — Golden SAML / SolarWinds](https://www.cisa.gov/news-events/alerts). Uso de lo robado en [[76 - Del on-prem a la nube]].
