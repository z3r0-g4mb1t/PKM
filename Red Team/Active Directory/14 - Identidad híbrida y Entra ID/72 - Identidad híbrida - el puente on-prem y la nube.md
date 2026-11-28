---
tags:
  - Active-Directory
  - Entra-ID
  - Tipo/Introduccion
Descripción: "Qué es la identidad híbrida, en qué se diferencia Entra ID de AD DS, y por qué el servidor de sincronización es un Tier 0 que conecta dos mundos atacables en ambos sentidos"
Fecha de actualización: 2026-11-23
Nota previa: "[[71 - Movimiento lateral, ejecución y deception]]"
Nota siguiente: "[[73 - Entra Connect y la sincronización de identidades]]"
Area: "[[AD Identidad híbrida.base|Identidad híbrida]]"
---
---

Casi ningún Active Directory vive ya solo. <mark style="background: #ADCCFFA6;">La **identidad híbrida** es el modelo en el que un AD on-prem y un tenant de **Entra ID** (antes Azure AD) coexisten y se enlazan mediante sincronización</mark>, de forma que los usuarios usan las mismas credenciales en los recursos locales (Kerberos/NTLM) y en los de Microsoft 365/Azure (OAuth/SAML). Para el atacante de AD esto no es un tema "cloud" aparte: es **superficie nueva pegada al dominio que ya estás atacando**, y el puente cruza en los dos sentidos.

# Entra ID no es "un AD en la nube"

El error de partida es tratar Entra ID como un DC remoto. Son modelos distintos:

| | AD DS (on-prem) | Entra ID (nube) |
| --- | --- | --- |
| Protocolos | Kerberos, NTLM, LDAP | OAuth 2.0, OIDC, SAML |
| Estructura | bosque, dominios, OUs, GPO | tenant plano, roles de directorio |
| "Credencial" | hash NT, TGT | *access/refresh token*, PRT |
| Admin máximo | Domain/Enterprise Admin | Global Administrator |
| Consulta | LDAP (`389`) | Microsoft Graph API |

<mark style="background: #FFB8EBA6;">No hay Kerberos ni LDAP en Entra ID</mark>: las técnicas de este área (Kerberoasting, DCSync, delegación) **no aplican** directamente a la nube. Lo que las conecta es la capa de sincronización.

# El puente: el servidor de sincronización

El enlace lo monta normalmente **Entra Connect** (antes Azure AD Connect) o su variante ligera **Entra Cloud Sync**: un servidor on-prem que replica objetos del AD al tenant y gestiona la autenticación.

```mermaid
flowchart LR
    subgraph OP [On-prem · AD DS]
      DC[(DC / NTDS)]
    end
    subgraph BR [Servidor de sincronización · Tier 0]
      EC[Entra Connect<br/>cuenta de sync]
    end
    subgraph CL [Nube · Entra ID]
      EID[(Tenant)]
    end
    DC <--> EC
    EC <--> EID
```

<mark style="background: #FF5582A6;">Ese servidor es un **Tier 0** de facto, y casi nadie lo protege como a un DC</mark>: guarda la **cuenta de sincronización**, que tiene privilegios altos a **ambos** lados —derechos de replicación tipo DCSync en el on-prem y un rol con permiso de escritura de directorio en el tenant—. Comprometer Entra Connect suele equivaler a comprometer el dominio *y* el tenant a la vez. Por eso es el primer objetivo del ataque híbrido ([[73 - Entra Connect y la sincronización de identidades]]).

# Las dos direcciones del ataque

Todo el sub-tema se organiza por el sentido del pivote:

- <mark style="background: #FFB86CA6;">**On-prem → nube**</mark>: ya eres DA y quieres el tenant. Vías: robar la cuenta de sync, forjar un *silver ticket* de Seamless SSO (`AZUREADSSOACC$`), Golden SAML si hay AD FS → [[74 - Del on-prem a la nube]]. Y el robo del **PRT** desde un endpoint unido a Entra → [[75 - El Primary Refresh Token]].
- <mark style="background: #FFB86CA6;">**Nube → on-prem**</mark>: tienes un rol privilegiado en el tenant (p. ej. Global Admin por *phishing*) y quieres el AD. Vías: empujar scripts por **Intune** a los equipos como SYSTEM, saltar al servidor de Connect, o abusar del **Cloud Kerberos Trust** → [[76 - De la nube al on-prem]].

> [!important]+ Alcance de este sub-tema
> Esto es el **puente** híbrido, no un curso completo de pentest de Entra ID / Azure (gestión de tokens, Conditional Access, abuso de aplicaciones y *service principals*, roles de Azure RM…), que es un área propia a futuro. Aquí se cubre lo que conecta con el AD on-prem que ya dominas, que es lo que diferencia a un operador de AD "clásico" de uno de 2026. Para CRTO basta con entender el puente; la profundidad cloud llega con su propia certificación (tipo CARTP).
>
> Fuentes: [Microsoft — ¿Qué es la identidad híbrida?](https://learn.microsoft.com/en-us/entra/identity/hybrid/whatis-hybrid-identity), [dirkjanm — Azure AD / hybrid research](https://dirkjanm.io/), [SpecterOps / AADInternals](https://aadinternals.com/).
