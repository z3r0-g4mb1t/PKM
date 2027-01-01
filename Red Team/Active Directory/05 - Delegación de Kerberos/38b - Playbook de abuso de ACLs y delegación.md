---
tags:
  - Active-Directory
  - Pentesting/Explotacion
  - ACL
  - Tipo/Playbook
Descripción: "El procedimiento que une los dos sub-temas: de un ACE cualquiera a Domain Admin, con el derecho concreto como punto de partida y la delegación como su caso extremo"
Fecha de actualización: 2026-12-29
Nota previa: "[[38 - Detección y OPSEC de delegación]]"
Nota siguiente: "[[39 - Primer de ADCS]]"
Area: "[[AD Delegación de Kerberos.base|AD Delegación de Kerberos]]"
---

Esta nota une **abuso de ACLs** y **delegación de Kerberos**, que son el mismo problema visto a dos escalas: un principal tiene un derecho sobre un objeto, y ese derecho vale más de lo que su dueño cree. Tres reglas:

1. <mark style="background: #ADCCFFA6;">**El punto de partida es el derecho, no el objetivo.**</mark> La pregunta operativa es «¿qué ACE tengo?», y de ahí sale la técnica. Buscar «cómo llego a Domain Admin» sin inventariar derechos es recorrer el camino al revés.
2. **Enumerar ACLs es buscar los pocos ACE que dan ventaja entre miles que no.** El trabajo no es listar, es filtrar — y saber leer lo que sale.
3. <mark style="background: #FF5582A6;">**`WriteDACL` y `WriteOwner` no son derechos: son la capacidad de darte cualquier derecho.**</mark> Si aparece uno, el inventario de ACE deja de importar.

> [!tip]+ El árbol completo en un lienzo
> Las tres variantes, los tres controles que las cortan y la comparación que explica cuál intentar.
>
> ![[Delegación de Kerberos - qué tienes y qué haces.excalidraw|100%]]

# El flujo

```mermaid
flowchart TD
    A["1 · Enumerar ACLs<br/>filtrar los ACE con ventaja"] --> B{"¿Qué derecho<br/>tienes, y sobre qué?"}
    B -->|"ForceChangePassword<br/>sobre usuario"| C["Resetear la contraseña"]
    B -->|"GenericWrite / AddMember<br/>sobre grupo"| D["Añadirte al grupo"]
    B -->|"GenericWrite / GenericAll<br/>sobre usuario"| E["Kerberoasting dirigido<br/>o Shadow Credentials"]
    B -->|"GenericWrite / GenericAll<br/>sobre EQUIPO"| F["RBCD: equipo → SYSTEM local"]
    B -->|"WriteDACL / WriteOwner"| G["Auto-concederte GenericAll<br/>o DCSync directo"]
    B -->|"DS-Replication-Get-Changes*"| H["DCSync: secretos del dominio"]
    F --> I["2 · Delegación<br/>¿qué tipo hay en el dominio?"]
    I -->|"unconstrained"| J["Coerción → TGT cacheado"]
    I -->|"constrained"| K["S4U2Self + S4U2Proxy"]
    I -->|"RBCD"| L["Escribir msDS-AllowedToActOnBehalfOf"]
    C --> M["3 · Reporte"]
    D --> M
    E --> M
    G --> H
    H --> M
    J --> M
    K --> M
    L --> M
    style B fill:#ffb86c
    style G fill:#ff5582,color:#fff
    style M fill:#8000e1,color:#fff
```

# Señales

## Del derecho a la técnica

| El ACE que tienes | Sobre qué | Qué hace |
| - | - | - |
| `ForceChangePassword` | usuario | resetear la contraseña sin conocer la anterior |
| `GenericWrite` / `AddMember` | grupo | añadirte al grupo |
| `GenericWrite` | usuario | <mark style="background: #FFB86CA6;">kerberoasting dirigido</mark>: le pones un SPN y pides su TGS |
| `GenericWrite` / `GenericAll` | usuario o equipo | *Shadow Credentials*: añadir una credencial de clave en `msDS-KeyCredentialLink` |
| `GenericWrite` / `GenericAll` | **objeto equipo** | habilita RBCD → [[37 - Delegación basada en recursos (RBCD)\|RBCD]] |
| `GenericWrite` / `GenericAll` | GPO | ejecución sobre todo lo que esa GPO alcanza |
| `WriteOwner` | cualquiera | te haces **dueño** del objeto, y desde ahí te das lo que quieras |
| `WriteDACL` | cualquiera | <mark style="background: #FF5582A6;">te concedes `GenericAll`, o directamente `DCSync` sobre el dominio</mark> |
| `DS-Replication-Get-Changes` + `-All` | dominio | [[33 - DCSync\|DCSync]]: los hashes de todo el dominio |

## Qué tipo de delegación tienes delante

| Lo que ves | Qué significa | A dónde va |
| - | - | - |
| `TRUSTED_FOR_DELEGATION` en un equipo | **unconstrained**: cachea el TGT de quien se autentique contra él | coerciona un DC hacia ahí y recoge su TGT → [[35 - Delegación sin restricciones (unconstrained)\|35]] |
| `msDS-AllowedToDelegateTo` poblado | **constrained**: S4U2Self + S4U2Proxy hacia esos servicios | y con *protocol transition* no hace falta que nadie se autentique → [[36 - Delegación restringida (constrained)\|36]] |
| `msDS-AllowedToActOnBehalfOfOtherIdentity` escribible | **RBCD**: se configura desde el objeto destino | un `GenericWrite` sobre un equipo se convierte en Domain Admin local → [[37 - Delegación basada en recursos (RBCD)\|37]] |
| La cuenta objetivo está en `Protected Users` | no se le puede delegar | <mark style="background: #FFB8EBA6;">la delegación muere ahí</mark>: busca otro principal |
| La cuenta tiene marcado *sensitive and cannot be delegated* | igual | ídem |

> [!danger]+ Sin control, no hay oráculo
> <mark style="background: #FF5582A6;">Antes de abusar un ACE, confirma que lo tienes de verdad</mark>: la enumeración lo deduce de la ACL, pero la herencia, los ACE de denegación y la pertenencia efectiva a grupos pueden cambiar el resultado real. El control barato es intentar una operación **reversible** con ese derecho (leer un atributo protegido, listar los miembros del grupo) antes de una irreversible (resetear una contraseña de producción). Y para la delegación: comprueba `Protected Users` y el flag de *sensitive* antes de montar la cadena, no después.

# 1 · Enumerar, que es filtrar

La enumeración produce miles de ACE y <mark style="background: #8000E1A6;">casi todos son ruido legítimo</mark>. Lo que se busca: ACE sobre objetos de alto valor concedidos a principales de bajo privilegio, derechos de escritura sobre equipos, y cualquier `WriteDACL`/`WriteOwner` fuera de los grupos administrativos. El método y cómo leer la salida, en [[31 - Enumeración de ACLs|31]]; las técnicas por derecho, en [[32 - Tácticas de abuso de ACLs|32]].

# 2 · Por qué la delegación va aquí

Porque es <mark style="background: #ADCCFFA6;">el caso extremo del mismo patrón</mark>: un atributo escribible sobre un objeto equipo concede la capacidad de **actuar como cualquier usuario** contra un servicio. Las tres variantes comparten el mecanismo S4U2Self/S4U2Proxy y se diferencian en dónde vive la autorización → [[34 - Primer de delegación de Kerberos|primer de delegación]].

# 3 · Reporte

El **camino completo**: qué principal, qué ACE, sobre qué objeto, y a dónde lleva — con el grafo si lo tienes, porque es lo que hace entender el problema al cliente. Todo cambio hecho (contraseña reseteada, miembro añadido, atributo escrito) listado para revertir. Formato y severidad: `Red Team/Pentesting/11 - Documentación y reporting/06 - Cómo redactar un hallazgo.md`.

> [!warning]+ Deja el directorio como lo encontraste
> <mark style="background: #FF5582A6;">Resetear la contraseña de una cuenta de producción rompe servicios</mark>, y añadirte a un grupo queda registrado y replicado. Prefiere *Shadow Credentials* y RBCD, que son reversibles y silenciosos, sobre el reseteo. Y lo que escribas (`msDS-KeyCredentialLink`, `msDS-AllowedToActOnBehalfOfOtherIdentity`), bórralo y **verifica que se borró**. La telemetría de cada variante está en [[38 - Detección y OPSEC de delegación|38]].

# Criterio de abandono

- Enumeración completa de ACLs y ningún ACE con ventaja desde tu principal → prueba desde **otro** principal: con una credencial más, el grafo cambia por completo. Esta es la fase que más rinde al repetirla con cada identidad nueva.
- Tienes un `GenericWrite` sobre un equipo pero el dominio tiene `MachineAccountQuota = 0` y no controlas ninguna cuenta de equipo → RBCD necesita un principal con SPN. Sin él, esa vía se cierra; busca uno que ya exista.
- El objetivo está en `Protected Users` o marcado como no delegable → <mark style="background: #FFB8EBA6;">el control funciona</mark>. Documéntalo y cambia de objetivo, no de técnica.
- No hay delegación de ningún tipo configurada en el dominio → excelente para el cliente, y se reporta así. Queda la vía de ACLs pura.
- Tienes `DCSync` → **para**. Ya tienes el dominio: lo que queda es demostrarlo con el mínimo (un solo hash, el de una cuenta de prueba) y pasar a reportar, no volcar `NTDS.dit`.
- Las ACL están limpias y la delegación contenida → el siguiente sub-tema es [[39 - Primer de ADCS|ADCS]], que es donde vive el camino a DA cuando el directorio está bien configurado.

> [!info]+ Notas que sostienen cada paso
> **ACLs**: [[30 - Primer de abuso de ACLs|30 · el modelo]] · [[31 - Enumeración de ACLs|31 · enumeración]] · [[32 - Tácticas de abuso de ACLs|32 · tácticas por derecho]] · [[33 - DCSync|33 · DCSync]].
> **Delegación**: [[34 - Primer de delegación de Kerberos|34 · primer]] · [[35 - Delegación sin restricciones (unconstrained)|35 · unconstrained]] · [[36 - Delegación restringida (constrained)|36 · constrained]] · [[37 - Delegación basada en recursos (RBCD)|37 · RBCD]] · [[38 - Detección y OPSEC de delegación|38 · OPSEC]].
> El playbook de área: `Red Team/Active Directory/15 - Playbook/80 - Playbook de un compromiso de AD.md`.
