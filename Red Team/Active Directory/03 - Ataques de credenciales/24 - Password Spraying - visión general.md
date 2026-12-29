---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Explotacion
Descripción: "Una contraseña contra muchos usuarios: cómo cuenta AD los fallos de verdad, por qué repartir entre DC no te da más intentos y las dos cuentas que no se bloquean nunca"
Fecha de actualización: 2026-12-29
Nota previa: "[[23 - NTLM Relay]]"
Nota siguiente: "[[25 - Enumerar políticas de contraseñas]]"
Area: "[[AD Ataques de credenciales.base|Ataques de credenciales]]"
---

<mark style="background: #ADCCFFA6;">El *password spraying* prueba UNA contraseña contra MUCHOS usuarios</mark>, al revés que la fuerza bruta (muchas contraseñas contra un usuario). El motivo es puramente defensivo: <mark style="background: #FFB86CA6;">evitar el bloqueo de cuentas</mark>. El concepto general —spraying vs stuffing vs *defaults*, patrones de contraseña— ya está en [[06 - Password spraying, stuffing y defaults]]; aquí va el flujo concreto contra un dominio, y sobre todo la mecánica que decide cuántos intentos tienes de verdad.

# Por qué no fuerza bruta

Cualquier dominio serio tiene política de bloqueo: tras N fallos la cuenta se bloquea. Probar 50 contraseñas contra `jsmith` la bloquea al quinto intento. <mark style="background: #8000E1A6;">Spraying le da la vuelta</mark>: una sola contraseña (`Welcome1`) contra los 2.000 usuarios del dominio se queda muy por debajo del umbral de cada cuenta, y basta con que **una** persona la use.

# Cómo cuenta AD los fallos (el detalle que la mayoría tiene mal)

El contador es el atributo `badPwdCount`, y tiene una propiedad que genera una creencia muy extendida y falsa. La referencia de esquema de Microsoft dice: <mark style="background: #ADCCFFA6;">«this attribute is **not replicated** and is maintained separately on each domain controller in the domain»</mark>, y «is reset on a specific domain controller when the user successfully logs onto that domain controller».

De ahí sale el mito: «si hay cinco DC, reparto los intentos y multiplico por cinco mi margen». <mark style="background: #FF5582A6;">No funciona así</mark>, y la razón está en la especificación del rol de emulador de PDC:

> «If a logon authentication fails at a given DC in a domain due to a bad password, the DC will **forward the authentication request to the PDC emulator** to validate the request against the most current password.»

> «**Account lockout is processed on the PDC emulator.**»

```mermaid
flowchart LR
    A[Intento con mala contraseña] --> B[DC02 recibe el intento]
    B --> C{¿Contraseña mala?}
    C -->|Sí| D[DC02 reenvía al emulador de PDC]
    D --> E[El PDC revalida con la contraseña actual]
    E --> F[El PDC decide el bloqueo]
    F --> G[DC02 devuelve el fallo al cliente]
```

<mark style="background: #8000E1A6;">Es decir: cada contraseña fallida llega al emulador de PDC de todos modos</mark>. El contador local es per-DC, pero la **decisión de bloqueo está centralizada**. Repartir el rocío entre controladores reparte el ruido de los eventos, no amplía tu presupuesto de intentos.

> [!warning]+ Qué sí consigues repartiendo, y qué no
> Lo que no consigues: más intentos antes del bloqueo. Lo que sí: <mark style="background: #FFB8EBA6;">los eventos `4625`/`4771` se reparten entre varios registros</mark> en vez de amontonarse en uno, lo que dificulta la correlación si el SOC no centraliza los logs — cosa que cualquier SIEM hace. Es una ventaja menor y cada vez más teórica.
>
> El doble reenvío tiene además un efecto que confunde al depurar: el `badPwdCount` puede verse **más alto de lo esperado** en el PDC, porque le llegan los intentos de todos los DC. Si estás auditando una cuenta y los números no cuadran entre controladores, es esto y no un error de medida.

# Las cuentas que no se bloquean (y por qué importan)

Dos excepciones cambian la estrategia por completo:

| Cuenta | Comportamiento | Qué permite |
| --- | --- | --- |
| **Administrator integrado** (RID 500) | Microsoft: «the built-in Administrator account… has a different risk profile and **is excluded from this policy**» | <mark style="background: #FF5582A6;">Fuerza bruta real, sin límite de intentos</mark> |
| Cuentas bajo un PSO permisivo | Un `msDS-LockoutThreshold` de `0` desactiva el bloqueo para ese principal | Rociado sin freno sobre ese conjunto |

<mark style="background: #FFB86CA6;">La primera fila es la que más se infrautiliza</mark>. La cuenta `Administrator` original —no un administrador cualquiera, la del RID 500— está exenta del bloqueo por diseño. Contra ella no haces spraying: haces fuerza bruta, con una lista de contraseñas larga, sin riesgo de bloquear nada. El precio es ruido: cada fallo es un evento, y una ráfaga contra la cuenta más vigilada del dominio es exactamente lo que un SOC busca. Úsala con ritmo, no a cañonazos.

La segunda es el motivo de enumerar los PSO antes de calcular nada ([[25 - Enumerar políticas de contraseñas]]): hay organizaciones que relajan el bloqueo precisamente en las cuentas de servicio, para que un script mal configurado no tire un sistema.

# El flujo en AD

1. Obtén la **política de contraseñas**, la por defecto **y los PSO** → [[25 - Enumerar políticas de contraseñas]].
2. Construye la **lista de usuarios** → [[26 - Construir la lista de usuarios objetivo]].
3. Elige 1-2 contraseñas plausibles que cumplan la longitud mínima.
4. **Rocía** respetando la ventana de observación → [[27 - Password Spraying interno]].
5. Un acierto reabre la enumeración con un usuario nuevo — el bucle de siempre.

# Elegir la contraseña

Las que funcionan siguen patrones humanos y respetan la política mínima:

- Estación + año: `Autumn2025!`, `Winter2026`.
- Empresa + número: `Inlanefreight1`, `Freight2026!`.
- Clásicos: `Welcome1`, `Password123!`, `Changeme123`.

El filtro que más candidatas descarta es la **longitud mínima**, no la complejidad: si el mínimo son 12 caracteres, la mitad de la lista de arriba sobra. Léela antes de generar nada.

> [!danger]+ Spraying mal hecho = DoS + engagement quemado
> Si ignoras el umbral y la ventana, <mark style="background: #FF5582A6;">bloqueas cientos de cuentas de golpe</mark>: interrumpes el negocio (posible DoS) y avisas al SOC. Nunca rocíes sin haber leído antes la política.
>
> Los valores de referencia de Microsoft dan una idea del margen típico: las *security baselines* recomiendan umbral **10**, ventana de reinicio **15** minutos y duración de bloqueo «approximately 15 minutes». Con esos números tienes 9 intentos por cuenta cada cuarto de hora — mucho más margen del que suele asumirse. Pero <mark style="background: #FFB8EBA6;">el valor por defecto de la política de dominio es `0`, es decir, **sin bloqueo**</mark>, así que lo que te encuentres depende enteramente de si alguien la configuró.

> [!info]+ Si el dominio está sincronizado con Entra ID
> Contra el endpoint híbrido o cloud no juega la política on-prem sino el **Smart Lockout** de Entra ID, con reglas distintas y bien documentadas:
>
> - Umbral por defecto: **10** intentos fallidos (3 en tenants de Azure US Government).
> - Duración: «the default is 60 seconds (one minute)», y «the lockout period is one minute at first, and **longer in subsequent attempts**» — con el detalle de que Microsoft «**don't disclose the rate** at which the lockout period increases».
> - <mark style="background: #FF5582A6;">Contadores separados por ubicación</mark>: «both unfamiliar and familiar locations have separate lockout counters», aunque la página no explica cómo se determina la familiaridad.
> - El dato más útil para el atacante: «smart lockout tracks the **last three bad password hashes** to avoid incrementing the lockout counter for the same password». Repetir la misma contraseña errónea no suma — pero solo dentro de esa ventana de tres, y **no funciona con pass-through authentication**.
> - El estado se sincroniza: «once an account is locked out, it's locked out everywhere across all Microsoft Entra data centers». No hay región que rociar por separado.
>
> Y una guía de Microsoft que es, leída al revés, información para el atacante: recomienda que el umbral de AD DS sea «at least two or three times greater than the Microsoft Entra lockout threshold». <mark style="background: #8000E1A6;">En un entorno híbrido bien configurado, Entra bloquea **antes** que el AD on-prem</mark>, así que el endpoint cloud es el límite real aunque la política de dominio diga otra cosa.
>
> La práctica actual sigue siendo muy lento y rotando IP de origen (p. ej. `fireprox`). No extrapoles los tiempos del lab —sin propagación ni rate-limiting real— a un objetivo real.

> [!example]+ Proyecto del catálogo
> El umbral seguro de spraying no es un número fijo: el [[04 - Planificador de spraying con modelo de bloqueo]] lo calcula leyendo los PSO por usuario y la mecánica de `badPwdCount`, y lo cruza con el riesgo de detección, que empuja en sentido contrario.

> [!info]+ Fuentes
> Replicación y reinicio del contador: [esquema de AD — `badPwdCount`](https://learn.microsoft.com/windows/win32/adschema/a-badpwdcount). Reenvío al emulador de PDC y procesamiento del bloqueo: [MS-ADTS § 6.1.5.4 — PDC Emulator FSMO Role](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-adts/f96ff8ec-c660-4d6c-924f-c0dbbcac1527). Exención del Administrator integrado, valores por defecto y baselines: [Account lockout threshold](https://learn.microsoft.com/en-us/windows/security/threat-protection/security-policy-settings/account-lockout-threshold) y [Account lockout duration](https://learn.microsoft.com/en-us/windows/security/threat-protection/security-policy-settings/account-lockout-duration). Smart Lockout: [Microsoft Entra smart lockout](https://learn.microsoft.com/en-us/entra/identity/authentication/howto-password-smart-lockout). Todo consultado el 2026-12-26.

> [!info]+ El procedimiento completo
> El spraying es el único vector de este sub-tema que gasta intentos, así que va **después** de los cinco que no: el orden completo, por coste de bloqueo, está en [[29b - Playbook de ataques de credenciales]].
