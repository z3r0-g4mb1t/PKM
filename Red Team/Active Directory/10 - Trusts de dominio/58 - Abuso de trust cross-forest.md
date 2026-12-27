---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Post-Explotacion
Descripción: "Entre bosques el ExtraSid no pasa porque el protocolo filtra los SID privilegiados: el vector es roasting por el trust, membresías foráneas y reutilización"
Fecha de actualización: 2026-12-26
Nota previa: "[[57 - Ataque a trust hijo a padre]]"
Nota siguiente: "[[59 - Primer de dominación de dominio]]"
Area: "[[AD Trusts de dominio.base|Trusts de dominio]]"
---

Entre bosques distintos el truco del SID History deja de funcionar, y conviene entender **por qué** con precisión, porque la explicación que circula —«el SID filtering está activado por defecto»— no es exactamente lo que ocurre.

# Por qué el ExtraSid no cruza un bosque

`[MS-PAC]` define cinco **fronteras de confianza** y, para cada una, qué clases de SID se descartan. No es una opción de configuración: <mark style="background: #ADCCFFA6;">es la regla del protocolo asociada al tipo de trust</mark>.

| Frontera | Qué pasa y qué no |
| --- | --- |
| `WithinForest` | «Each domain controller trusts every other domain controller within the forest» |
| `QuarantinedWithinForest` | Solo el SID `S-1-5-9` y los descritos por el TDO |
| `CrossForest` | «allows all the SIDs from the domains in the other forest to pass», pero «does not allow SIDs that are local to its forest» |
| `External` | «does not allow SIDs that are local to its forest to come over an external trust» |
| `QuarantinedExternal` | «The only SIDs that are allowed to be passed… are those of the trusted domain» |

La clase que importa es **`ForestSpecific`**, que incluye los RID `500`–`520` del dominio — y por tanto <mark style="background: #FFB86CA6;">el `-519` de `Enterprise Admins`</mark>. El spec dice que esa clase «is filtered out for **QuarantinedWithinForest, CrossForest, External, and QuarantinedExternal** trust boundaries».

<mark style="background: #8000E1A6;">Fíjate en qué frontera **no** está en esa lista: `WithinForest`</mark>. Ahí está, al nivel del protocolo, toda la asimetría entre [[57 - Ataque a trust hijo a padre|el ataque dentro del bosque]] y su fracaso entre bosques. No es que alguien active un filtro: es que cruzar a otro bosque descarta esos SID por definición, y quedarse dentro del tuyo no.

> [!important]+ Precisión sobre los "defaults"
> Ninguna de las fuentes primarias —ni `[MS-PAC]`, ni `[MS-ADTS]`— <mark style="background: #FFB8EBA6;">declara si el SID filtering viene activado o desactivado por defecto</mark> en un trust concreto. Definen las reglas, no los valores iniciales. Lo único que Microsoft afirma sobre defaults es de 2002 (`MS02-001`, para NT 4.0 y Windows 2000): «SID Filtering must be **explicitly enabled**».
>
> Así que la formulación correcta no es «por defecto está activo entre bosques», sino **«la frontera `CrossForest` filtra esos SID por regla del protocolo»**. Para el informe conviene decirlo así, y comprobar el valor real en el trust concreto en vez de presumirlo.

# Qué sí funciona entre bosques

## Kerberoasting a través del trust

Un trust permite pedir tickets de servicio a través de él: <mark style="background: #FFB86CA6;">puedes kerberoastear cuentas con SPN del bosque en el que confías</mark> y crackearlas offline en tu lado, sin ruido en el suyo.

```powershell
Get-DomainUser -SPN -Domain trusted-forest.local
```

```shell-session
$ GetUserSPNs.py -target-domain trusted-forest.local inlanefreight.local/forend:pass -request
```

Es [[28 - Kerberoasting]] apuntando al otro lado. El crackeo ocurre en tu infraestructura, así que el único rastro en el bosque objetivo son los `4769` de la petición.

## Membresías foráneas

Usuarios o grupos de tu bosque pueden estar añadidos a grupos del otro (*foreign members*). <mark style="background: #FF5582A6;">Encontrar dónde tus principals ya tienen acceso al otro lado es acceso gratis</mark>, sin explotar nada:

```powershell
Get-DomainForeignGroupMember -Domain trusted-forest.local
```

Es el hallazgo más común en fusiones y adquisiciones: un grupo creado «temporalmente» para que un equipo accediera al otro bosque, que lleva cuatro años ahí.

## Reutilización de credenciales

Los administradores que gestionan dos bosques reutilizan contraseñas. Un hash de admin de un bosque, probado con `--local-auth`/PtH contra el otro, cruza la frontera sin tocar el trust ([[27 - Password Spraying interno]]). No es elegante y es lo que más funciona.

# Los dos flags que hay que mirar en el trust

`[MS-ADTS]` define los bits de `trustAttributes`, y dos deciden si el camino está abierto:

| Flag | Valor | Qué significa |
| --- | --- | --- |
| `TRUST_ATTRIBUTE_QUARANTINED_DOMAIN` (TAQD) | `0x00000004` | «the trusted domain is quarantined and is subject to the rules of SID Filtering» |
| `TRUST_ATTRIBUTE_TREAT_AS_EXTERNAL` (TATE) | `0x00000040` | Trata un trust de bosque «as an external trust for the purposes of SID Filtering» |
| `TRUST_ATTRIBUTE_FOREST_TRANSITIVE` (TAFT) | `0x00000008` | Es un trust entre las raíces de dos bosques |
| `TRUST_ATTRIBUTE_WITHIN_FOREST` (TAWF) | `0x00000020` | El dominio de confianza está en el mismo bosque |

<mark style="background: #FF5582A6;">`TATE` es contraintuitivo y merece leerse dos veces</mark>: el spec aclara que «cross-forest trusts are **more stringently** filtered than external trusts», así que marcar un trust de bosque «como externo» **relaja** el filtrado, no lo endurece. Es un flag que un administrador pone para arreglar un problema de acceso y que, sin saberlo, amplía la superficie. Si lo ves puesto, mira qué SID pasan a estar permitidos.

> [!warning]+ Selective Authentication: la vía puede estar cerrada sin que sea culpa tuya
> Con **Selective Authentication** activa en el trust (`netdom trust /selectiveauth:yes`), cada principal necesita una ACE *«Allowed to Authenticate»* explícita sobre cada recurso del otro lado. <mark style="background: #FFB8EBA6;">Sin esa ACE, un kerberoasting o una enumeración de membresías foráneas devuelve **vacío**</mark> — y parece que no hay nada que encontrar. Comprueba `Get-ADTrust → SelectiveAuthentication` antes de descartar la vía; es la causa número uno de concluir que «el trust no da nada».

> [!info]+ Y el `sIDHistory` olvidado
> Si una migración con ADMT dejó `EnableSidHistory` activo en el trust, el ExtraSid vuelve a pasar cross-forest. `Microsoft Defender for Identity` tiene una evaluación dedicada —*Unsecure SID History attributes*— que describe el riesgo así: «if you have a forest trust without SID Filtering enabled (also called Quarantine)… it's possible to inject a SID from another forest and it will be added to the user token». Que MDI lo mida indica cuánto se encuentra en la práctica.

> [!info]+ Fuentes
> Fronteras de confianza y clases de SID: [MS-PAC § 4.1.2.2 — SID Filtering and Claims Transformation](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-pac/55fc19f2-55ba-4251-8a6a-103dd7c66280). Flags: [MS-ADTS — trustAttributes](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-adts/e9a2d23c-c31e-4a6f-88a0-6646fdb51a3c). Origen del SID filtering y la cita sobre defaults: [MS02-001](https://learn.microsoft.com/en-us/security-updates/SecurityBulletins/2002/ms02-001). Evaluación de MDI: [Account security posture assessments](https://learn.microsoft.com/en-us/defender-for-identity/security-posture-assessments/accounts). Todo consultado el 2026-12-26.
