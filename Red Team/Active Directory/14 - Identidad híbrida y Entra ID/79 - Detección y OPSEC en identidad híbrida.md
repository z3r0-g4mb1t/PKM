---
tags:
  - Active-Directory
  - Entra-ID
  - Tipo/Deteccion
Descripción: "Qué telemetría deja cada ataque híbrido (sign-in logs, MDI, Entra ID Protection, unified audit log) y las defensas que de verdad cortan el puente on-prem↔cloud"
Fecha de actualización: 2026-11-23
Nota previa: "[[78 - De la nube al on-prem]]"
Nota siguiente: "[[80 - Playbook de un compromiso de AD]]"
Area: "[[AD Identidad híbrida.base|Identidad híbrida]]"
---

El puente híbrido está instrumentado a **ambos lados**, y la telemetría cloud correla con la on-prem. Esta es la contraparte de detección del sub-tema — la que CRTO y cualquier Red Team serio exigen entender para elegir el momento y asumir el ruido.

# El defensor híbrido

- **Entra ID sign-in logs** y **unified audit log**: cada inicio de sesión y cada cambio administrativo del tenant, con IP, dispositivo y método.
- **Entra ID Protection**: señales de riesgo (viajes imposibles, IP anónima, *token replay*, intento de acceso al PRT).
- **Microsoft Defender for Identity (MDI)**: en híbrido correla el DCSync/forjado on-prem con la actividad cloud; marca el uso de `AZUREADSSOACC$` y de la cuenta de sync.
- **Defender for Cloud Apps / XDR**: unifica ambos mundos.

# Ataque → telemetría → reducción

| Técnica | Rastro principal | Cómo reducirlo |
| --- | --- | --- |
| Robo de la cuenta de sync | acceso al servidor de Connect, lectura de su config/DPAPI | solo si ya tienes el servidor; evita herramientas firmadas |
| Silver ticket `AZUREADSSOACC$` | *sign-in* de Seamless SSO desde IP/dispositivo anómalo; DCSync previo (`4662`) | un único usuario, desde un origen creíble |
| PTA backdoor (`PTASpy`) | enganche al proceso del agente, logons que no cuadran | muy ruidoso en EDR; úsalo como persistencia consciente |
| Golden SAML | tokens SAML sin `AS-REQ` cloud correlativo, exportación del cert de AD FS | asumir detección; es persistencia, no sigilo |
| Pass-the-PRT | alerta de acceso al PRT (con MDE), token usado desde otra IP | contexto de usuario (ROADtoken) < dump con admin |
| Device code phishing | consentimiento del *broker*, registro de dispositivo nuevo | señuelo creíble; vigila el registro de dispositivos |
| Salto [[77b - FOCI - la familia de client IDs|FOCI]] entre apps | *sign-ins* del mismo usuario en varias apps first-party en minutos, desde una IP ajena y **sin evento de MFA** | un solo salto, al cliente que de verdad necesitas |
| Intune → SYSTEM | despliegue de script en el audit del tenant, `powershell` sospechoso en el EDR | un solo equipo objetivo, no "All devices" |
| Cloud Kerberos Trust | TGT parcial anómalo, actividad sobre `AzureADKerberos` | asumir ruido; es escalada, no sigilo |

# Las defensas que de verdad cortan el puente

<mark style="background: #FF5582A6;">Si entiendes estas, sabes qué buscar como atacante y qué recomendar en el informe</mark>:

- **Servidor de Connect como Tier 0**: sin admins de estación, sin navegación, parcheo prioritario. Es el *single point of pwn* del híbrido.
- **gMSA para la sincronización** y **rotación periódica de `AZUREADSSOACC$`** (es el "krbtgt de la nube": si no se rota, el silver ticket es eterno).
- **Token Protection + claves ligadas a TPM**: rompen el pass-the-PRT.
- **Revocar, no solo resetear**: cambiar la contraseña NO invalida los refresh tokens ya emitidos ([[77b - FOCI - la familia de client IDs|FOCI]]). Hace falta `Revoke-MgUserSignInSession`, y aun así los access tokens vivos caducan solos. Es el hueco de respuesta a incidentes que más se repite.
- **CAE** (revocación casi en tiempo real) y **Conditional Access** estricto (bloquear *legacy auth*, exigir dispositivo conforme). Y validarlo **desde fuera**, no solo en el portal: el *What If* de Entra no modela las dependencias de servicio, así que la postura real se comprueba sondeando — ver [[31 - Inferencia de Conditional Access en Entra ID]].
- **PHS sobre PTA/AD FS**: reduce la superficie on-prem (sin agente que parasitar, sin cert de firma que robar), y Golden SAML desaparece al retirar AD FS.
- **Separar las identidades privilegiadas**: que una cuenta on-prem **no** sea Global Admin, y que los GA sean *cloud-only* — rompe el salto "admin sincronizado".

> [!warning]+ El principio híbrido
> <mark style="background: #8000E1A6;">Ningún lado es independiente</mark>: el compromiso de uno casi siempre alcanza al otro, y la correlación de logs cloud↔on-prem es justo lo que caza al atacante que asume que la nube "no se ve" desde el SIEM on-prem. Trátalo como un único Tier 0 extendido, no como dos entornos.
>
> Fuentes: [Microsoft — proteger Entra Connect](https://learn.microsoft.com/en-us/entra/identity/hybrid/connect/how-to-connect-security), [Microsoft — Token Protection / CAE](https://learn.microsoft.com/en-us/entra/identity/conditional-access/concept-token-protection), [MITRE ATT&CK — Cloud/Identity matrix](https://attack.mitre.org/matrices/enterprise/cloud/). Visión de conjunto en [[74 - Identidad híbrida - el puente on-prem y la nube]].
