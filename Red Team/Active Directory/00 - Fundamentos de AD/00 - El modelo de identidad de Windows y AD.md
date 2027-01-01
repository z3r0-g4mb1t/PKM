---
tags:
  - Active-Directory
  - Windows
  - Tipo/Introduccion
Descripción: "Cómo nombra Windows a cada principal (SID, RID, SID well-known) y cómo ese nombre acaba dentro de un token, que es lo que se compara contra la ACL de cada objeto del directorio"
Fecha de actualización: 2026-12-26
Nota previa: ""
Nota siguiente: "[[01 - Descriptores de seguridad de objetos de AD]]"
Area: "[[Fundamentos AD.base|Fundamentos AD]]"
---
Casi todo lo que se ataca en AD —abuso de ACLs, escalada por grupos, delegación, suplantación, `SID History`— es, por debajo, el mismo mecanismo de tres piezas: **quién eres** (tu SID), **qué llevas encima** (tu token) y **quién puede tocar qué** (el descriptor de seguridad de cada objeto). Esta nota construye las dos primeras; la tercera, que es donde vive el abuso de ACLs, tiene nota propia porque en AD es mucho más rica que en un sistema de ficheros: [[01 - Descriptores de seguridad de objetos de AD]].

> [!info]+ Altitud: esta nota es la cara "directorio" del modelo
> Los **internos del token** —token primario frente a token de suplantación, niveles de integridad, el token filtrado de UAC y los cuatro pasos del *access check*— se desarrollan en [[01 - El modelo de seguridad de Windows - SID, tokens e integridad|el modelo de seguridad de Windows]], dentro de la escalada local. Aquí se da por sabido lo local y se profundiza en lo que solo existe cuando hay un dominio: SID de dominio, RID privilegiados, pertenencia anidada e identidades aseveradas.

> [!tip]+ El mapa maestro
> El recorrido entero del compromiso, de la primera enumeración al dominio: [[Mapa maestro del compromiso de AD.excalidraw|ver el lienzo]].

# El SID: el verdadero nombre de un principal

Windows **no** identifica a usuarios, grupos ni equipos por su nombre. El nombre (`jsmith`, `Domain Admins`) es una etiqueta para humanos. Internamente usa el **SID** (`Security Identifier`), único e inmutable. <mark style="background: #ADCCFFA6;">Cambiar el nombre de una cuenta no cambia su SID; borrarla y recrearla con el mismo nombre genera un SID **distinto**</mark> — por eso la cuenta recreada pierde todos sus accesos aunque se llame igual, y por eso el nombre nunca es una referencia de seguridad fiable.

```text
S-1-5-21-2974783224-3764228556-2640795941-1104
│ │ │ |                                 |└─RID─┘
| |	| └────identificador de dominio─────┘
│ │ └─ autoridad emisora (5 = NT Authority)
│ └─ versión de la estructura (siempre 1)
└─ marca de SID
```

Dos piezas importan al atacante. El **identificador de dominio** (`21-2974783224-…`) es común a todos los principales de un mismo dominio: lo ves una vez y reconoces la procedencia de cualquier objeto — útil para distinguir, en un PAC o en un grupo, qué SID vienen de otro dominio del bosque. Y el **RID**, el último número, que distingue al principal dentro del dominio.

<mark style="background: #FFB8EBA6;">Un puñado de RID son fijos en todos los dominios del mundo</mark> y conviene reconocerlos de memoria, porque aparecen constantemente en PAC, en volcados y en ACL:

| **RID**           | **Nombre de Microsoft**                | **Por qué importa al atacante**                                                                                                        |
| ------------- | ---------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| `500`         | Administrator                      | Admin integrado del dominio; conserva el RID aunque lo renombren, así que renombrarlo no lo esconde                                |
| `502`         | KRBTGT                             | La cuenta cuya clave cifra y firma todos los TGT → Golden Ticket ([[60 - Golden ticket]])                                          |
| `512`         | Domain Admins                      | —                                                                                                                                  |
| `516`         | Domain Controllers                 | Pertenecer aquí es lo que legitima pedir una replicación ([[33 - DCSync]])                                                         |
| `519`         | Enterprise Admins                  | Solo existe en el dominio **raíz del bosque**: el objetivo del salto hijo→padre ([[57 - Ataque a trust hijo a padre]])             |
| `520`         | Group Policy Creator Owners        | Crear GPO es crear ejecución de código en masa ([[51 - Abuso de GPO]])                                                             |
| `525`         | Protected Users                    | Grupo **defensivo**: a sus miembros no se les puede hacer PtH ni suplantar por delegación ([[64 - Hardening de Active Directory]]) |
| `526` / `527` | Key Admins / Enterprise Key Admins | Escriben `msDS-KeyCredentialLink`, el atributo de las *shadow credentials*                                                         |

<mark style="background: #FF5582A6;">Ver que un SID acaba en `-519` o `-502` te dice al instante que estás ante material crítico</mark>, sin resolver el nombre contra el DC — y resolverlo es justo lo que deja rastro.

Los SID que **no** llevan `S-1-5-21-<dominio>` son *well-known* y significan lo mismo en cualquier máquina:

| SID | Nombre | Matiz operativo |
| --- | --- | --- |
| `S-1-1-0` | World / Everyone | Un ACE para `S-1-1-0` sobre un objeto de AD es un hallazgo por sí solo |
| `S-1-5-7` | Anonymous Logon | Lo que concede el *bind* anónimo ([[17 - Bind anónimo y enumeración sin credenciales]]) |
| `S-1-5-11` | Authenticated Users | **Cualquier** cuenta del dominio, incluida la de máquina: el ACE más peligroso que existe |
| `S-1-5-18` | System (LocalSystem) | En un host unido al dominio actúa en red como la cuenta de máquina `EQUIPO$` |
| `S-1-5-32-544` | Administrators | `32` es el identificador del dominio `Builtin`, que existe en cada equipo |

> [!important]+ `Authenticated Users` no significa "usuarios"
> Es el error de lectura más caro al revisar una DACL. `S-1-5-11` incluye a **las cuentas de máquina**, que también son cuentas de dominio autenticadas. <mark style="background: #8000E1A6;">Un `GenericWrite` concedido a `Authenticated Users` lo puede ejercer cualquier equipo del dominio</mark>, y una cuenta de máquina es exactamente lo que un atacante consigue primero (coerción, `MachineAccountQuota`, un host comprometido). Lo mismo vale para `Everyone` y para `Domain Users`.

## Identidades aseveradas: los SID que no son de nadie

Hay una familia que casi ninguna fuente menciona y que aparece en cuanto se toca ADCS o Windows Hello for Business: los SID de **autoridad 18**, que el KDC inserta en el PAC para declarar *cómo* se autenticó el cliente, no *quién* es. Microsoft los documenta como identidades especiales: `S-1-18-1` **Authentication authority asserted identity** ("la identidad del cliente la asevera una autoridad de autenticación… por prueba de posesión de credenciales"), `S-1-18-2` **Service asserted identity**, y además `S-1-18-3` *Fresh Public Key identity*, `S-1-18-4` *Key trust*, `S-1-18-5` *MFA key property* y `S-1-18-6` *Attested key property*.

<mark style="background: #FFB86CA6;">Son la base de las defensas que condicionan el acceso a la **forma** de autenticarse</mark>: una ACL puede exigir `S-1-18-4` para pedir que la autenticación haya venido de una clave de confianza y no de una contraseña. Importan al atacante porque un ticket forjado a mano no los lleva salvo que se los pongas, y porque el endurecimiento de ADCS gira alrededor de ellos ([[41 - Escalada por plantillas (ESC1-ESC4)]]).

# El token: donde el SID se convierte en poder

Al iniciar sesión, el `LSA` construye un **token de acceso** que acompaña a cada proceso. Para el dominio, lo que importa de su contenido es una sola cosa: además de tu SID, lleva <mark style="background: #ADCCFFA6;">los SID de **todos** los grupos a los que perteneces, directa e indirectamente</mark>. La pertenencia anidada se resuelve **al construir el token**, no al comprobar el acceso.

De ahí salen dos consecuencias que se notan en cada engagement:

- Tras meterte en un grupo <mark style="background: #FFB8EBA6;">necesitas una **sesión nueva** para usarlo</mark>: el token ya construido no se refresca. `Add-DomainGroupMember` seguido de un acceso inmediato falla, y mucha gente concluye que el ataque no funcionó.
- <mark style="background: #8000E1A6;">La pertenencia *efectiva* es invisible mirando las cuentas de una en una</mark> — un usuario puede ser Domain Admin a través de cuatro grupos encadenados. Esa es, literalmente, la razón de ser de BloodHound: resolver el cierre transitivo que el token resuelve, pero desde fuera y sobre todo el dominio a la vez.

En un dominio <mark style="background: #FFB86CA6;">el token se rellena desde el **PAC** del ticket Kerberos, no preguntando al DC en cada acceso</mark> ([[05 - El PAC por dentro]]). Esa delegación de confianza es la que convierte un PAC forjado en suplantación total.

```mermaid
flowchart TD
    SID["SID: nombre real e inmutable"] --> TOKEN
    GRP["SID de grupos, incluidos los anidados<br/>(del PAC del ticket, en dominio)"] --> TOKEN
    PRIV["Privilegios del sistema"] --> TOKEN
    TOKEN["Token de acceso"] --> CHECK
    SD["Descriptor de seguridad del objeto<br/>owner + DACL + SACL"] --> CHECK
    CHECK{"¿Algún ACE casa un SID del token<br/>con el derecho pedido?"} -->|sí| OK["Acceso concedido"]
    CHECK -->|no| DENY["Access Denied"]
```

El círculo se cierra en la comparación final: los SID del token contra los ACE de la DACL del objeto. Cómo es esa DACL en AD —derechos extendidos identificados por GUID, herencia, `AdminSDHolder`, y cómo se lee un descriptor en SDDL sin equivocarse— es [[01 - Descriptores de seguridad de objetos de AD]].

> [!info]+ Fuentes
> SID, RID y SID *well-known* verificados contra [Microsoft Learn — Security Identifiers](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/manage/understand-security-identifiers) (consultado 2026-12-26); las identidades de autoridad 18, contra [Special Identity Groups](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/manage/understand-special-identities-groups). Estructura del token: [Access Tokens](https://learn.microsoft.com/en-us/windows/win32/secauthz/access-tokens). Los internos locales del token, en [[01 - El modelo de seguridad de Windows - SID, tokens e integridad]].
