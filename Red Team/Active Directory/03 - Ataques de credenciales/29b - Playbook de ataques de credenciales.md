---
tags:
  - Active-Directory
  - Pentesting/Explotacion
  - Credenciales
  - Tipo/Playbook
Descripción: "El procedimiento de principio a fin para obtener credenciales en un dominio: de cero credenciales a hash crackeable, con el coste de bloqueo controlado en cada paso"
Fecha de actualización: 2026-12-29
Nota previa: "[[29 - AS-REP Roasting]]"
Nota siguiente: "[[30 - Primer de abuso de ACLs]]"
Area: "[[AD Ataques de credenciales.base|AD Ataques de credenciales]]"
---

Este sub-tema responde a una sola pregunta: **cómo pasar de no tener credenciales a tener un hash que se pueda crackear**. Esta nota ordena sus nueve técnicas por coste de detección y de bloqueo, que es el criterio que importa en un engagement real. Tres reglas:

1. <mark style="background: #ADCCFFA6;">**Primero lo que no cuesta un intento fallido.**</mark> Envenenamiento, coerción y roasting no tocan `badPwdCount`. El spraying sí, y por eso va después.
2. **La política de contraseñas se enumera antes de rociar.** Umbral de bloqueo, ventana de observación y, sobre todo, <mark style="background: #FF5582A6;">qué cuentas están exentas</mark> — el Administrator integrado lo está por diseño.
3. **El tipo de cifrado decide si el hash sirve.** Un `$krb5tgs$23$` es RC4 y cae; un `$krb5tgs$18$` es AES-256 y en la práctica no.

> [!tip]+ El sub-árbol más denso, en lienzo aparte
> Coerción y relay tienen tantas bifurcaciones que no caben en el flujo de abajo sin ahogarlo. Van en su propio lienzo: [[Coerción y NTLM Relay - árbol de decisión.excalidraw|Coerción y NTLM Relay — árbol de decisión]].

# El flujo

```mermaid
flowchart TD
    A["0 · ¿Tienes credenciales?"] -->|"No, ninguna"| B["1 · Envenenamiento LLMNR/NBT-NS<br/>y coerción de autenticación"]
    A -->|"Sí, una cualquiera"| C["3 · Roasting<br/>no gasta intentos"]
    B --> D{"¿Hash capturado?"}
    D -->|"NetNTLMv2"| E["Crackear offline<br/>o relay si la firma lo permite"]
    D -->|"No"| F["2 · Spraying<br/>pero antes: la política"]
    E --> C
    F --> G["Enumerar política<br/>+ construir lista de usuarios"]
    G --> H["Rociar 1 contraseña<br/>× N usuarios"]
    H --> C
    C --> I{"¿Qué etype<br/>devuelve?"}
    I -->|"23 = RC4"| J["Crackeable"]
    I -->|"17/18 = AES"| K["Inviable: busca otro SPN"]
    J --> L["4 · Credencial válida<br/>→ ACLs y delegación"]
    style F fill:#ffb86c
    style J fill:#ff5582,color:#fff
    style L fill:#8000e1,color:#fff
```

# Señales

| Lo que ves | Qué significa | A dónde va |
| - | - | - |
| `KDC_ERR_PREAUTH_REQUIRED` (`0x19`) | <mark style="background: #FFB86CA6;">el usuario **existe**</mark> y tiene pre-autenticación | enumeración válida sin gastar un intento |
| `KDC_ERR_C_PRINCIPAL_UNKNOWN` (`0x6`) | el usuario no existe | depura la lista: ese nombre no vale |
| No pide pre-autenticación y devuelve el AS-REP directamente | `DONT_REQ_PREAUTH` activo | [[29 - AS-REP Roasting\|AS-REP roastable]] |
| `KDC_ERR_ETYPE_NOTSUPP` (`0xE`) | el etype pedido no está soportado | fija cuál sí, y con ello si el hash servirá |
| Hash con prefijo `$krb5tgs$23$` | RC4-HMAC: <mark style="background: #FF5582A6;">la clave **es** el hash NT</mark> | crackeable offline |
| Hash con prefijo `$krb5tgs$18$` o `$17$` | AES-256 / AES-128 | en la práctica no se craquea: busca otro SPN |
| `badPwdCount` distinto según el DC que consultes | <mark style="background: #FFB8EBA6;">lo lleva **cada DC** por separado</mark> | el valor de un DC al azar es local y parcial, no el total |
| `badPwdCount` más alto de lo esperado en el PDC | el PDC agrega | cuenta el presupuesto de bloqueo contra el PDC, no contra cualquiera |
| Una cuenta no se bloquea nunca | `RID 500`, o un PSO con `msDS-LockoutThreshold = 0` | rociado sin freno sobre ese conjunto |
| Llega una autenticación de una máquina a tu listener | coerción funcionó | [[22 - Coerción de autenticación\|coerción]] |
| El hash capturado es NetNTLMv2 y el objetivo no firma SMB | relay disponible | no hace falta crackear |
| El objetivo **sí** firma SMB | <mark style="background: #FF5582A6;">el relay muere ahí</mark> | queda crackear, o relay a otro protocolo |

> [!danger]+ Sin control, no hay oráculo
> <mark style="background: #FF5582A6;">Enumera la política de contraseñas **antes** del primer intento</mark>, y consúltala contra el PDC. Un umbral de 3 con ventana de 30 minutos cambia el plan entero. El segundo control: valida tu lista de usuarios con `KDC_ERR_C_PRINCIPAL_UNKNOWN` antes de rociar — cada nombre inválido es un intento desperdiciado que sí cuenta contra alguien si el nombre resulta existir con otra forma.

# El orden, por coste

| # | Técnica | Cuesta intentos | Nota |
| - | - | - | - |
| 1 | Envenenamiento LLMNR/NBT-NS | no | [[21 - Envenenamiento LLMNR y NBT-NS|el primer ataque que da credenciales sin tener ninguna]] |
| 2 | Coerción de autenticación (PrinterBug, PetitPotam…) | no | [[22 - Coerción de autenticación\|22]] |
| 3 | Relay NTLM, si la matriz de firma lo permite | no | [[23 - NTLM Relay\|relay y matriz de firma]] |
| 4 | Kerberoasting | no | cualquier usuario autenticado pide un TGS → [[28 - Kerberoasting\|28]] |
| 5 | AS-REP Roasting | no | solo necesita el nombre de usuario → [[29 - AS-REP Roasting\|29]] |
| 6 | **Password spraying** | <mark style="background: #FF5582A6;">sí</mark> | [[24 - Password Spraying - visión general\|24]], tras [[25 - Enumerar políticas de contraseñas\|25]] y [[26 - Construir la lista de usuarios objetivo\|26]] |

<mark style="background: #8000E1A6;">Los cinco primeros no mueven `badPwdCount`</mark>. Agotarlos antes de rociar es gratis y reduce el riesgo de que el engagement acabe en una llamada por cuentas bloqueadas.

# Reporte

Qué técnica dio la credencial, **el hash o el ticket como evidencia** (redactado, no la contraseña en claro), el etype obtenido, y si hubo spraying: cuántos intentos, contra cuántas cuentas, en qué ventana y <mark style="background: #FFB8EBA6;">si alguna se bloqueó, con la hora</mark>. Formato y severidad: `Red Team/Pentesting/11 - Documentación y reporting/06 - Cómo redactar un hallazgo.md`.

> [!warning]+ La recomendación que más vale
> Para el cliente, el hallazgo no es «se craqueó una contraseña»: es que una cuenta de servicio con SPN tenía RC4 habilitado y una contraseña humana. La recomendación —cuentas gestionadas (gMSA) y retirada de RC4— cuesta poco y cierra la clase entera, no un caso.

# Criterio de abandono

- Los cinco vectores sin coste agotados y sin un solo hash → el dominio está razonablemente endurecido en esta capa. Antes de rociar, comprueba si hay cuentas exentas de bloqueo: ahí el coste vuelve a ser cero.
- Spraying hecho dentro del presupuesto de bloqueo, sin un acierto → cambia la **contraseña**, no la lista. Una sola contraseña bien elegida (estacional, el nombre de la empresa, el patrón que impone la política) rinde más que diez genéricas.
- Todos los SPN devuelven AES → kerberoasting está cerrado. <mark style="background: #FFB8EBA6;">Es un control efectivo y se reporta como tal</mark>.
- Relay muerto porque todo firma SMB → mira otros protocolos antes de cerrar: LDAP sin binding de canal, ADCS por HTTP (ESC8) → [[23 - NTLM Relay|matriz de firma]].
- Coerción bloqueada y envenenamiento sin tráfico → la red está segmentada o los protocolos están apagados. Documéntalo: es exactamente lo que se recomienda hacer.
- Tienes una credencial válida → **para de buscar credenciales**. El siguiente movimiento es [[30 - Primer de abuso de ACLs|abuso de ACLs]], no una credencial más: con una basta para enumerar el directorio entero.

> [!info]+ Notas que sostienen cada paso
> [[22 - Coerción de autenticación|22 · coerción]] · [[23 - NTLM Relay|23 · relay]] · [[24 - Password Spraying - visión general|24 · spraying]] · [[25 - Enumerar políticas de contraseñas|25 · política]] · [[26 - Construir la lista de usuarios objetivo|26 · lista de usuarios]] · [[27 - Password Spraying interno|27 · flujo interno]] · [[28 - Kerberoasting|28 · kerberoasting]] · [[29 - AS-REP Roasting|29 · AS-REP]]. El playbook de área: `Red Team/Active Directory/15 - Playbook/80 - Playbook de un compromiso de AD.md`.
