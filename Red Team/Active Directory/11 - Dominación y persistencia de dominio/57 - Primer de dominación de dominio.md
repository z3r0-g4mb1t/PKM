---
tags:
  - Active-Directory
  - Windows
  - Introduccion
  - Tipo/Introduccion
Descripción: "Qué significa dominar el dominio: el valor de krbtgt, el espectro dominancia→persistencia, y por qué la persistencia por certificado o por krbtgt sobrevive a la remediación"
Fecha de actualización: 2026-11-22
Nota previa: "[[56 - Abuso de trust cross-forest]]"
Nota siguiente: "[[58 - Golden ticket]]"
Area: "[[AD Dominación de dominio.base|Dominación de dominio]]"
---
---

Llegaste a `Domain Admin` o volcaste el hash de `krbtgt` ([[31 - DCSync]]). Este sub-tema es **qué hacer con eso**: suplantar a cualquiera a voluntad y, sobre todo, **persistir** de forma que sobreviva al reseteo de contraseñas que un equipo de respuesta a incidentes lanzará en cuanto te detecte. En un Red Team y en CRTO, la dominación no es el final: es el punto desde el que demuestras control duradero.

# Dominancia vs. persistencia

Dos conceptos que conviene separar:

- <mark style="background: #ADCCFFA6;">**Dominancia**: capacidad de actuar como cualquiera **ahora**</mark> — forjar tickets (golden/silver/diamond) para acceder a cualquier recurso como cualquier usuario, sin volver a autenticarte.
- <mark style="background: #ADCCFFA6;">**Persistencia**: mantener el acceso **a futuro**</mark>, incluso después de que el defensor rote contraseñas y limpie — AdminSDHolder, DSRM, custom SSP, golden certificate, dMSA.

La diferencia práctica está en <mark style="background: #FFB86CA6;">a qué sobrevive cada técnica</mark>. Un hash de usuario robado muere cuando le cambian la contraseña. El hash de `krbtgt`, en cambio, solo muere si lo rotan **dos veces** (Kerberos mantiene la clave anterior) — por eso un golden ticket es persistencia, no solo dominancia.

# Por qué krbtgt es la joya

<mark style="background: #FF5582A6;">`krbtgt` es la cuenta cuyo hash firma **todos** los TGT del dominio</mark>. Quien tiene su clave puede fabricar TGT arbitrarios con el PAC que quiera (cualquier usuario, cualquier grupo, incluidos SIDs de otro dominio del bosque — es lo que explota el [[55 - Ataque a trust hijo a padre]]). Es el fundamento del **golden ticket** ([[58 - Golden ticket]]). Y como `krbtgt` casi nunca se rota, un golden ticket puede durar **años**.

Por qué el hash de krbtgt permite forjar tickets con cualquier PAC está en [[03 - Kerberos por dentro]] — si no lo tienes claro, el resto del sub-tema parecerá magia.

# El espectro de técnicas

| Técnica | Qué necesitas | A qué sobrevive | Nota |
| --- | --- | --- | --- |
| **Golden ticket** | hash/clave de `krbtgt` | Cambio de contraseña de usuarios; hasta rotar krbtgt 2× | [[58 - Golden ticket]] |
| **Silver ticket** | clave de una cuenta de servicio | No toca el DC; dura hasta rotar esa cuenta | [[59 - Silver ticket]] |
| **Diamond / Sapphire** | hash/clave de `krbtgt` | Como el golden, pero sigiloso | [[60 - Diamond y Sapphire tickets]] |
| **AdminSDHolder** | DA temporal | Reaplicación de ACLs cada 60 min | [[61 - Persistencia de directorio]] |
| **DSRM / custom SSP / Skeleton Key** | DA / admin del DC | Reinicio del DC o rotación general | [[61 - Persistencia de directorio]] |
| **Golden certificate** | clave de la CA | Casi todo; solo muere reconstruyendo la PKI | [[42 - Persistencia por ADCS y detección]] |
| **Golden gMSA / dMSA (BadSuccessor)** | KDS root key / permisos de OU | Rotación de contraseñas (las gMSA se derivan de la root key) | [[61 - Persistencia de directorio]] |

> [!important]+ Persistencia = responsabilidad, no trofeo
> En un engagement real, instalar persistencia que sobrevive a la remediación es potente **y peligroso**: si no la documentas y no la retiras, dejas al cliente con una puerta trasera real. <mark style="background: #8000E1A6;">Anota cada mecanismo de persistencia que instales, dónde y cómo revertirlo</mark>, y retíralo al cerrar. El golden certificate y el golden ticket, en particular, obligan al cliente a acciones drásticas (reconstruir la PKI, rotar krbtgt dos veces) si se quedan.

> [!warning]+ Casi nada de esto es sigiloso en un entorno con MDI
> Golden ticket, DCSync y compañía se detectan sí o sí donde `Microsoft Defender for Identity` está bien puesto. La contraparte de detección de todo el forjado de tickets —y por qué diamond/sapphire envejecen mejor que golden— está en [[69 - Forjado de tickets y su detección]], que conviene leer **en paralelo** a las notas de ataque de este sub-tema.
