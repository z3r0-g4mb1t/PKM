---
tags:
  - Active-Directory
  - Windows
  - Tipo/Introduccion
Descripción: "Qué es la delegación de Kerberos, por qué existe, los tres tipos (unconstrained, constrained, RBCD) y las extensiones S4U2Self/S4U2Proxy que todas abusan"
Fecha de actualización: 2026-12-29
Nota previa: "[[33 - DCSync]]"
Nota siguiente: "[[35 - Delegación sin restricciones (unconstrained)]]"
Area: "[[AD Delegación de Kerberos.base|Delegación de Kerberos]]"
---

<mark style="background: #ADCCFFA6;">La delegación de Kerberos permite que un servicio actúe **en nombre de un usuario** contra un tercer servicio</mark>. Es una función legítima y necesaria —el caso de libro es un servidor web que, en nombre del usuario que se conectó, consulta una base de datos SQL con la identidad de ese usuario—, pero su configuración es tan sutil que las tres variantes que existen son, hoy, de las vías más fiables y limpias a `Domain Admin`. Este sub-tema las desarrolla una a una; esta nota pone la base común, sin la cual cada ataque parece magia.

> [!tip]+ El lienzo de Kerberos
> Las tres delegaciones situadas sobre el flujo de tickets que manipulan: [[Kerberos - dónde pincha cada ataque.excalidraw|ver el árbol completo]].

> [!tip]+ El lienzo de delegación
> Las tres variantes enfrentadas, con lo que cada una te pide: [[Delegación de Kerberos - qué tienes y qué haces.excalidraw|ver el árbol]].

# El problema que resuelve: el "double hop" de servicio

Cuando te autenticas a un servicio (el web), ese servicio recibe un ticket **para él**. Si ahora el web necesita hablar con SQL **como tú**, no tiene credenciales tuyas que presentar — es el mismo [[48 - El problema Double Hop de Kerberos|double hop]] que sufres tú con WinRM, pero del lado del servidor. La delegación es el mecanismo de Microsoft para resolverlo: deja que el servicio obtenga, de forma controlada, tickets hacia otros servicios **a nombre del usuario**.

El abuso nace de que <mark style="background: #FFB86CA6;">"actuar en nombre de cualquiera" es, literalmente, suplantación</mark>. Si controlas un servicio con delegación mal configurada, controlas la capacidad de pedir tickets como otros usuarios — incluido un `Domain Admin`.

# Las extensiones que lo hacen posible: S4U

Dos extensiones del protocolo (`S4U`, *Service for User*) son el corazón de la delegación constrained y RBCD. Conviene tenerlas claras **antes** de ver los ataques:

- <mark style="background: #ADCCFFA6;">**S4U2Self** (*Service for User to Self*): un servicio pide al KDC un ticket de servicio **hacia sí mismo, a nombre de un usuario arbitrario**</mark>, sin que ese usuario haya intervenido. Sirve para que el servicio obtenga un ticket "del usuario" utilizable localmente. El ticket resultante es, por defecto, *forwardable* solo si la cuenta tiene *protocol transition* (ver [[36 - Delegación restringida (constrained)]]).
- <mark style="background: #ADCCFFA6;">**S4U2Proxy** (*Service for User to Proxy*): tomando un ticket *forwardable* del usuario (p. ej. el que produjo S4U2Self), el servicio pide al KDC un ticket **hacia otro servicio**, a nombre de ese usuario</mark>. Es el salto real: convierte "tengo un ticket del usuario hacia mí" en "tengo un ticket del usuario hacia SQL/CIFS/LDAP".

```mermaid
sequenceDiagram
    participant S as Servicio controlado
    participant KDC
    participant T as Servicio objetivo
    Note over S,KDC: S4U2Self
    S->>KDC: Dame un TGS de "Administrator" hacia MÍ
    KDC->>S: TGS(Administrator → S) [forwardable]
    Note over S,KDC: S4U2Proxy
    S->>KDC: Con ese TGS, dame un TGS de "Administrator" hacia T
    KDC->>S: TGS(Administrator → T)
    S->>T: Me autentico como Administrator
```

<mark style="background: #8000E1A6;">El atacante que controla la clave del servicio `S` puede ejecutar S4U a mano</mark> (con Rubeus o impacket) y fabricar tickets de cualquier usuario hacia los servicios permitidos — sin tocar la contraseña de la víctima.

# Los tres tipos de delegación

| Tipo | Dónde se configura | Qué permite delegar | Riesgo |
| --- | --- | --- | --- |
| **Unconstrained** (sin restricciones) | `userAccountControl` del host (`TRUSTED_FOR_DELEGATION`, bit `0x80000`) | A **cualquier** servicio, a nombre de cualquiera que se autentique al host | El mayor: el host cachea los TGT de quien se conecta |
| **Constrained** (restringida) | `msDS-AllowedToDelegateTo` de la cuenta (lista de SPNs) | Solo a los **servicios listados**, vía S4U | Alto, acotado a esos SPN (pero "saltables") |
| **RBCD** (basada en recursos) | `msDS-AllowedToActOnBehalfOfOtherIdentity` del **objetivo** | El objetivo decide **quién puede delegar hacia él** | Alto y a menudo alcanzable con solo `GenericWrite` |

<mark style="background: #FFB8EBA6;">La diferencia clave de la RBCD</mark>: las otras dos se configuran en el servidor que delega (y requieren privilegios de admin de dominio para ponerlas); la RBCD se configura en el **recurso de destino**, lo que la vuelve abusable si consigues escribir un solo atributo sobre un objeto equipo — un permiso mucho más común. Es, con diferencia, la variante que más te vas a encontrar como vía de escalada.

# Enumerar delegaciones

Localizar cuentas con delegación es el primer paso de los tres ataques. Desde Linux, `impacket-findDelegation` las lista todas de un vistazo:

```shell-session
$ impacket-findDelegation inlanefreight.local/forend:Klmcargo2 -dc-ip 172.16.5.5
```

Desde Windows, con PowerView:

```powershell
# Unconstrained (hosts de confianza para delegar)
Get-DomainComputer -Unconstrained | select samaccountname
# Constrained (cuentas con SPNs permitidos)
Get-DomainUser -TrustedToAuth | select samaccountname,msds-allowedtodelegateto
Get-DomainComputer -TrustedToAuth | select samaccountname,msds-allowedtodelegateto
```

Y `BloodHound` dibuja las aristas <mark style="background: #FF5582A6;">`AllowedToDelegate`</mark> (constrained) y <mark style="background: #FF5582A6;">`AllowedToAct`</mark> (RBCD), así que una ruta de delegación hacia un objetivo valioso aparece en el grafo sin tener que leer atributos a mano. Los filtros LDAP crudos para cada tipo están en [[15 - Filtros de alto valor para el atacante]].

> [!info]+ El mapa del sub-tema
> - [[35 - Delegación sin restricciones (unconstrained)]] — el host cachea TGT; combínalo con coerción para robar el del DC.
> - [[36 - Delegación restringida (constrained)]] — S4U2Self/Proxy, *protocol transition* y el truco del *alternate service name*.
> - [[37 - Delegación basada en recursos (RBCD)]] — el ataque de `GenericWrite` + cuota de cuentas de máquina, la vía más habitual.
> - [[38 - Detección y OPSEC de delegación]] — qué telemetría deja cada una y cómo reducirla.

> [!warning]+ Todo esto vive del PAC y del TGT
> Por qué un TGT cacheado permite suplantar, y por qué un ticket forjado por S4U lleva el PAC del usuario suplantado, solo tiene sentido con el flujo de tickets y el **PAC** de [[04 - Kerberos por dentro]]. Si la delegación te suena a recetas, vuelve ahí primero.

> [!example]+ Proyecto del catálogo
> El [[28 - Cartógrafo de abuso de delegación Kerberos]] enumera las tres variantes a la vez y traza las cadenas de abuso completas, coerción incluida, que BloodHound modela mal.

> [!info]+ El procedimiento completo
> Cómo se decide qué variante tienes delante y qué hacer con cada una: [[38b - Playbook de abuso de ACLs y delegación]].
