---
tags:
  - Active-Directory
  - Entra-ID
  - Windows
  - Pentesting/Post-Explotacion
Descripción: "Un refresh token de una app first-party de Microsoft vale para las otras 36 de su familia, y los scopes los pone el cliente nuevo: de un token de Teams a Azure Resource Manager"
Fecha de actualización: 2026-12-31
Nota previa: "[[77 - El Primary Refresh Token]]"
Nota siguiente: "[[78 - De la nube al on-prem]]"
Area: "[[AD Identidad híbrida.base|Identidad híbrida]]"
---

Tienes un `refresh token` de la víctima —del [[77 - El Primary Refresh Token|PRT]], de *device code phishing* o de un volcado de credenciales— y es de Teams. Tu objetivo está en Azure Resource Manager. <mark style="background: #ADCCFFA6;">En OAuth 2.0 estándar ese token no te sirve: un refresh token se canjea con **el mismo `client_id`** al que se emitió</mark>. En Entra ID, para un grupo concreto de aplicaciones de Microsoft, sí sirve. Eso es **FOCI**.

La investigación original lo define sin rodeos: «Undocumented functionality in Azure Active Directory allows a group of Microsoft OAuth client applications to obtain special *family refresh tokens*, which can be redeemed for bearer tokens as **any other client in the family**» ([Secureworks — Abusing Family Refresh Tokens](https://github.com/secureworks/family-of-client-ids-research)).

# Por qué es escalada y no solo movimiento

El detalle que convierte una curiosidad en una técnica está en una frase del paper: <mark style="background: #FF5582A6;">«The scopes authorized to the newly issued access tokens were based on the **new** client. In other words, the client application and scopes from the original authorization did not matter»</mark>.

<mark style="background: #8000E1A6;">Léelo despacio: los permisos del token nuevo no los hereda del token viejo, los toma de la app nueva</mark>. No estás reutilizando un acceso, estás **adquiriendo el de otra aplicación**. Un token nacido en Teams con permisos de Teams se canjea por uno de Azure CLI con los permisos *pre-consentidos* de Azure CLI, que incluyen `management.azure.com`: la suscripción entera.

Esto funciona porque las apps *first-party* de Microsoft llevan **consentimiento implícito** (*pre-consent*): Microsoft las pre-autoriza sobre scopes sensibles «on behalf of all users», y esos permisos son invisibles para el usuario y para el administrador del tenant. La familia convierte ese catálogo de pre-consentimientos en un menú del que puedes elegir.

> [!important]+ Cómo sabes que tienes un *family token*
> No se adivina: Entra lo dice. <mark style="background: #ADCCFFA6;">La respuesta JSON del *grant flow* trae un campo extra llamado `foci`</mark> cuando el cliente pertenece a la familia. Secureworks lo señala como el indicador fiable: «the presence of the `foci` field in final leg of the grant flow is a **high confidence indicator** that the client belongs to the FOCI family». Si tu token no lo trae, no insistas en cambiar de cliente: fallará.

# Los 37 clientes

La lista se mantiene en `known-foci-clients.csv` del repositorio de la investigación. <mark style="background: #FFB8EBA6;">A 31 de diciembre de 2026 contiene **37 client IDs**</mark> —no 37 productos: `Microsoft Edge` aparece con tres IDs distintos— y el propio repositorio avisa de que «this list is not exhaustive». Los que importan en un engagement:

| Aplicación | `client_id` | Por qué te interesa |
| --- | --- | --- |
| **Microsoft Azure CLI** | `04b07795-8ddb-461a-bbee-02f9e1bf7b46` | La joya: llega a `management.azure.com` |
| **Microsoft Azure PowerShell** | `1950a258-227b-4e31-a9cf-717495945fc2` | Alternativa a la anterior |
| **Microsoft Teams** | `1fec8e78-bce4-4aaf-ab1b-5451cc387264` | El origen más habitual del token robado |
| **Microsoft Office** | `d3590ed6-52b3-4102-aeff-aad2292ab01c` | Mail, ficheros y Graph amplio |
| **Microsoft Intune Company Portal** | `9ba1a5c7-f17a-4de9-a1f1-6178c8d51223` | Puente a gestión de dispositivos → [[78 - De la nube al on-prem]] |
| **SharePoint** / **OneDrive** | `d326c1ce-…` / `b26aadf8-…` | Documentos y credential hunting en la nube |
| **Microsoft Authenticator App** | `4813382a-8fa7-425e-ab75-3b753aab3abb` | Registro de dispositivo y flujos de MFA |

<mark style="background: #FFB86CA6;">Un único refresh token robado abre, en la práctica, el catálogo completo de servicios de Microsoft 365 y Azure al que la víctima tenga acceso</mark>.

# Cómo se hace

Con `roadtx` (ROADtools, dirkjanm). La herramienta implementa la distinción exactamente: un refresh token normal exige que «the client ID used to refresh the token is identical to the client the token was issued to», y FOCI es «an exception to this».

```shell-session
$ roadtx listaliases                               # ver los alias de client IDs y recursos
$ roadtx gettokens --refresh-token <token> -c msteams
$ roadtx refreshtokento -c azcli -r azrm           # reusa el token cacheado y SALTA de familia
$ roadtx getscope -s https://graph.microsoft.com/mail.read --foci
$ roadtx gettokens --refresh-token file -c azcli -r azrm   # «file» lee el token de .roadtools_auth
```

La tercera línea es el ataque en una orden: `refreshtokento` reutiliza el refresh token y el cliente guardados en `.roadtools_auth`, y `-c azcli` lo canjea como Azure CLI. La palabra literal `file` como argumento de `--refresh-token` evita tener que pegar el token: `roadtx` lo lee de `.roadtools_auth`, que es donde lo dejó la autenticación anterior. La cuarta responde a la pregunta inversa y tiene un hermano, `findscope`, para el mismo trabajo desde el otro extremo —*¿qué cliente de la familia me da este permiso?*—: `getscope` (y su hermano `findscope`) lista los clientes capaces de obtener un scope, y `--foci` lo filtra a «only FOCI clients that can use each others refresh tokens».

> [!warning]+ El error que todo el mundo comete la primera vez
> Si omites `-r`, `roadtx` **no** te da Microsoft Graph: su defecto es el cliente de Azure AD PowerShell contra el **Azure AD Graph** heredado (`graph.windows.net`). El síntoma es un error de *invalid audience* al llamar a Graph. Hay que pedirlo explícitamente: `-r msgraph`.

Encadena de forma natural con lo anterior del sub-tema: el [[77 - El Primary Refresh Token|PRT]] te da el primer refresh token (`roadtx prtauth -c msteams -r msgraph`), y desde ahí FOCI te mueve lateralmente entre servicios **sin volver a tocar el endpoint de la víctima**. El *device code phishing* hace lo mismo sin malware ninguno, y es la vía que el propio paper documenta como camino de ataque principal.

# Lo que no lo para (y es lo que irá al informe)

Aquí está el hallazgo que de verdad sorprende a un cliente:

> [!danger]+ Cambiar la contraseña NO revoca el acceso
> El paper es explícito: «resetting a compromised user's password **does not automatically invalidate** bearer tokens that have already been issued in many circumstances». <mark style="background: #FF5582A6;">Un reset de contraseña, que es la respuesta refleja de cualquier SOC, deja intacto un refresh token con hasta 90 días de vida</mark> — y con FOCI ese token sigue abriendo toda la familia.
>
> La revocación hay que pedirla aparte. El paper usa `Revoke-AzureADUserAllRefreshToken`, del módulo `AzureAD` ya retirado; el equivalente vigente en Microsoft Graph PowerShell es:
> ```powershell
> Connect-MgGraph -Scopes "User.RevokeSessions.All"
> Revoke-MgUserSignInSession -UserId victima@contoso.com
> ```
> Y ni siquiera es instantáneo: reinicia `signInSessionsValidFromDateTime`, con unos minutos de propagación, y <mark style="background: #FFB8EBA6;">**no** anula los *access tokens* ya emitidos</mark>, que caducan solos (~1 h). La ventana de respuesta real no es cero.

Lo que sí ayuda al defensor: **Conditional Access**, porque se evalúa en cada petición de token y **por aplicación** — una política que restrinja Azure CLI frena el salto aunque el token de Teams sea válido. Y **CAE**, que revoca casi en tiempo real. Microsoft respondió al reporte de MSRC que «in the future we may move away from FOCI completely», pero a finales de 2026 la familia sigue viva y sigue sin documentación oficial.

> [!warning]+ Lo que enciendes
> El salto deja un *sign-in* en los registros de Entra con la **aplicación nueva** (Azure CLI, Office…), la **IP del atacante** y, de forma característica, **sin evento de MFA** — porque el claim de MFA viaja dentro del token, no se vuelve a pedir. El patrón a cazar es un mismo usuario apareciendo en varias apps *first-party* en minutos desde una IP que no es la suya. Correlaciona con *Unfamiliar sign-in properties* y *Anomalous Token* de Identity Protection. Detalle en [[79 - Detección y OPSEC en identidad híbrida]].

> [!info]+ Fuentes
> Mecanismo, campo `foci`, la frase sobre los scopes del cliente nuevo, el *pre-consent* y la cita de MSRC: [Secureworks — Abusing Family Refresh Tokens for Unauthorized Access and Persistence in Azure Active Directory](https://github.com/secureworks/family-of-client-ids-research) (Cobb & Gore; lista `known-foci-clients.csv` consultada el 2026-12-31, 37 entradas). Invocaciones y comportamiento de cliente/recurso: [ROADtools Token eXchange (roadtx) — wiki](https://github.com/dirkjanm/ROADtools/wiki/ROADtools-Token-eXchange-(roadtx)). Revocación: [Microsoft — Revoke-MgUserSignInSession](https://learn.microsoft.com/en-us/powershell/module/microsoft.graph.users.actions/revoke-mgusersigninsession) y [user: revokeSignInSessions](https://learn.microsoft.com/en-us/graph/api/user-revokesigninsessions).
