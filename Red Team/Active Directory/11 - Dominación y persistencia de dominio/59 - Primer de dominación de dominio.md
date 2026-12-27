---
tags:
  - Active-Directory
  - Windows
  - Tipo/Introduccion
Descripción: "Qué significa dominar el dominio: el valor de krbtgt, el espectro dominancia→persistencia, y por qué la persistencia por certificado o por krbtgt sobrevive a la remediación"
Fecha de actualización: 2026-12-26
Nota previa: "[[58 - Abuso de trust cross-forest]]"
Nota siguiente: "[[60 - Golden ticket]]"
Area: "[[AD Dominación de dominio.base|Dominación de dominio]]"
---

Llegaste a `Domain Admin` o volcaste el hash de `krbtgt` ([[33 - DCSync]]). Este sub-tema es **qué hacer con eso**: suplantar a cualquiera a voluntad y, sobre todo, **persistir** de forma que sobreviva al reseteo de contraseñas que un equipo de respuesta a incidentes lanzará en cuanto te detecte. En un Red Team y en CRTO, la dominación no es el final: es el punto desde el que demuestras control duradero.

# Dominancia vs. persistencia

Dos conceptos que conviene separar:

- <mark style="background: #ADCCFFA6;">**Dominancia**: capacidad de actuar como cualquiera **ahora**</mark> — forjar tickets (golden/silver/diamond) para acceder a cualquier recurso como cualquier usuario, sin volver a autenticarte.
- <mark style="background: #ADCCFFA6;">**Persistencia**: mantener el acceso **a futuro**</mark>, incluso después de que el defensor rote contraseñas y limpie — AdminSDHolder, DSRM, custom SSP, golden certificate, dMSA.

La diferencia práctica está en <mark style="background: #FFB86CA6;">a qué sobrevive cada técnica</mark>. Un hash de usuario robado muere cuando le cambian la contraseña. El de `krbtgt` no, y esa asimetría es la que convierte un golden ticket en persistencia y no en mero acceso.

> [!important]+ «Hay que rotar `krbtgt` dos veces»: de dónde sale realmente
> Es la frase más repetida del tema y casi siempre se cita sin fuente. <mark style="background: #ADCCFFA6;">Microsoft **sí** la documenta</mark>, aunque en un sitio que nadie mira: la guía de recuperación de bosque, no la de respuesta a incidentes. Dice literalmente «you should perform this operation **twice**», y explica el porqué con un dato concreto: «the password history value for the krbtgt account is **2**, meaning it includes the two most recent passwords».
>
> <mark style="background: #FFB8EBA6;">El matiz que importa</mark>: la razón que da Microsoft **no** es invalidar tickets forjados, sino la replicación — «by resetting the password twice you effectively clear any old passwords from the history, so there's no way another DC replicates with this DC by using an old password». Que la doble rotación mate además un golden ticket es la consecuencia del **mismo mecanismo** (el KDC sigue aceptando la clave anterior mientras esté en el historial), pero es lectura de la comunidad, no una afirmación del fabricante. La página no menciona en ningún momento golden tickets ni compromiso.
>
> Y el dato operativo que de verdad decide tu ventana: <mark style="background: #FF5582A6;">«you must wait **10 hours** between password resets»</mark>, porque son «the default *Maximum lifetime for user ticket* and *Maximum lifetime for service ticket* policy settings» — y si esos valores están cambiados, la espera debe superar el valor configurado. Traducido: entre que el defensor hace la primera rotación y la segunda pasan como mínimo diez horas, y <mark style="background: #8000E1A6;">tu golden ticket sigue vivo durante toda esa ventana</mark>. En una respuesta a incidentes real, eso es casi medio día de acceso después de que te hayan descubierto.
>
> Dos cosas que la página **no** dice, y conviene no inventar: si la rotación invalida también los tickets de servicio (TGS) ya emitidos, y qué les pasa exactamente a los tickets emitidos antes del reseteo.

# Por qué krbtgt es la joya

<mark style="background: #FF5582A6;">`krbtgt` es la cuenta cuyo hash firma **todos** los TGT del dominio</mark>. Quien tiene su clave puede fabricar TGT arbitrarios con el PAC que quiera (cualquier usuario, cualquier grupo, incluidos SIDs de otro dominio del bosque — es lo que explota el [[57 - Ataque a trust hijo a padre]]). Es el fundamento del **golden ticket** ([[60 - Golden ticket]]). Y como `krbtgt` casi nunca se rota, un golden ticket puede durar **años**.

Por qué el hash de krbtgt permite forjar tickets con cualquier PAC está en [[04 - Kerberos por dentro]], y qué lleva el PAC exactamente —sus buffers, sus cuatro checksums y el endurecimiento de 2022-2023— en [[05 - El PAC por dentro]]. Si eso no lo tienes claro, el resto del sub-tema parecerá magia.

# El espectro de técnicas

| Técnica | Qué necesitas | A qué sobrevive | Nota |
| --- | --- | --- | --- |
| **Golden ticket** | hash/clave de `krbtgt` | Cambio de contraseña de usuarios; hasta rotar krbtgt 2× | [[60 - Golden ticket]] |
| **Silver ticket** | clave de una cuenta de servicio | No toca el DC; dura hasta rotar esa cuenta | [[61 - Silver ticket]] |
| **Diamond / Sapphire** | hash/clave de `krbtgt` | Como el golden, pero sigiloso | [[62 - Diamond y Sapphire tickets]] |
| **AdminSDHolder** | DA temporal | Se **apoya** en la reaplicación de ACLs cada 60 min: el proceso que borraría tu ACE lo propaga | [[63 - Persistencia de directorio]] |
| **DSRM / custom SSP / Skeleton Key** | DA / admin del DC | Reinicio del DC o rotación general | [[63 - Persistencia de directorio]] |
| **Golden certificate** | clave de la CA | Casi todo; solo muere reconstruyendo la PKI | [[44 - Persistencia por ADCS y detección]] |
| **Golden gMSA / dMSA (BadSuccessor)** | KDS root key / permisos de OU | Rotación de contraseñas (las gMSA se derivan de la root key) | [[63 - Persistencia de directorio]] |

> [!important]+ Persistencia = responsabilidad, no trofeo
> En un engagement real, instalar persistencia que sobrevive a la remediación es potente **y peligroso**: si no la documentas y no la retiras, dejas al cliente con una puerta trasera real. <mark style="background: #8000E1A6;">Anota cada mecanismo de persistencia que instales, dónde y cómo revertirlo</mark>, y retíralo al cerrar. El golden certificate y el golden ticket, en particular, obligan al cliente a acciones drásticas (reconstruir la PKI, rotar krbtgt dos veces) si se quedan.

> [!info]+ Fuentes
> Historial de contraseñas de `krbtgt`, la doble rotación y la espera de 10 horas, citados de [AD Forest Recovery — Reset the krbtgt password](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/manage/forest-recovery-guide/ad-forest-recovery-reset-the-krbtgt-password) (actualizada 2025-09-15, consultada 2026-12-26). El resto del sub-tema es síntesis propia sobre [[04 - Kerberos por dentro]] y [[05 - El PAC por dentro]].

> [!warning]+ Casi nada de esto es sigiloso en un entorno con MDI
> Golden ticket, DCSync y compañía se detectan sí o sí donde `Microsoft Defender for Identity` está bien puesto. La contraparte de detección de todo el forjado de tickets —y por qué diamond/sapphire envejecen mejor que golden— está en [[71 - Forjado de tickets y su detección]], que conviene leer **en paralelo** a las notas de ataque de este sub-tema.
