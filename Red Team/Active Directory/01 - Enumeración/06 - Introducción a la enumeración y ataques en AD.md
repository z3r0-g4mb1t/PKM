---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Enumeracion
  - Tipo/Introduccion
Descripción: "Qué es Active Directory y por qué su modelo —base jerárquica que centraliza identidad y autorización— define toda la superficie de ataque del dominio"
Fecha de actualización: 2026-11-23
Nota previa: "[[05 - El PAC por dentro]]"
Nota siguiente: "[[07 - Operar AD desde un C2]]"
Area: "[[AD Enumeración.base|Enumeración]]"
---

<mark style="background: #ADCCFFA6;">Active Directory (AD) es el servicio de directorio de Microsoft para redes Windows empresariales: una base de datos jerárquica y distribuida que centraliza la identidad y el control de acceso</mark> de usuarios, equipos, grupos, políticas y recursos de toda la organización. Desde Windows Server 2000 es el estándar de facto para gestionar quién es quién y quién puede hacer qué en el entorno corporativo *on-premise*.

Para un atacante esa centralización es justo el premio. <mark style="background: #FFB86CA6;">Comprometer AD equivale a controlar la organización entera</mark>: cuentas, estaciones, servidores, ficheros y la propia política de seguridad que los gobierna. Por eso el dominio —y en particular el `Domain Controller` (DC) que aloja la base de datos `NTDS.dit`— es el objetivo prioritario de casi cualquier intrusión interna. Esta área recorre el ciclo completo: del reconocimiento sin credenciales al dominio total y el salto entre dominios y bosques.

> [!important]+ Si te falta base, empieza por los Fundamentos
> Los ataques de esta área (kerberoasting, abuso de ACLs, golden/diamond tickets, relay, delegación) manipulan cuatro mecanismos de bajo nivel que conviene entender **antes**, o las técnicas parecen recetas sueltas. Están explicados a fondo y con calma en el sub-tema [[Fundamentos AD.base|Fundamentos de AD]]: el [[00 - El modelo de identidad de Windows y AD|modelo de identidad]] (SIDs, tokens, ACLs), [[02 - Dónde viven las credenciales en Windows|dónde viven las credenciales]], [[03 - NTLM por dentro|NTLM]] y [[04 - Kerberos por dentro|Kerberos]] (con el PAC). Cada nota de ataque enlaza al fundamento que necesita.

> [!tip]+ El área entera en un lienzo
> Las 87 notas de esta área encadenadas en un solo mapa visual y clicable: [[Mapa maestro del compromiso de AD.excalidraw|Mapa maestro del compromiso de AD]]. Siete zonas (de estar solo en la red a dominar el bosque y saltar al tenant), con dos columnas transversales que suelen faltar en los mapas al uso: **los seis controles de 2026 que te rompen el plan** y **la telemetría que enciende cada paso**. Úsalo delante de un dominio real; vuelve aquí para el porqué.

# Por qué AD es tan atacable

AD no se rompe solo por *bugs*: <mark style="background: #FFB8EBA6;">gran parte de su superficie de ataque son características de diseño funcionando como se pretende</mark>. Se construyó para la interoperabilidad y la comodidad administrativa, no para resistir a un atacante que ya está dentro de la red:

- Protocolos heredados de resolución de nombres (`LLMNR`, `NBT-NS`, `mDNS`) activos por defecto → envenenamiento y captura de hashes.
- Kerberos y sus extensiones (`SPNs`, delegación) → Kerberoasting y abuso de delegación.
- Un modelo de permisos enorme y granular (ACLs sobre objetos del directorio) → cadenas de escalada difíciles de auditar.
- Relaciones de confianza (`trusts`) entre dominios y bosques → el compromiso de un dominio "menor" se propaga hacia arriba.

<mark style="background: #8000E1A6;">La consecuencia práctica: la enumeración no es un paso inicial que se cierra, sino un bucle continuo</mark> que acompaña a cada fase. Cada credencial, grupo o ACL descubiertos reabren el mapa de ataque.

> [!info]+ AD on-prem vs. Entra ID (contexto 2026)
> El grueso de esta área cubre **Active Directory on-premises** (`AD DS`). Su primo en la nube, **Microsoft Entra ID** (renombrado desde "Azure AD" en 2023), usa protocolos y ataques distintos (OAuth, tokens, *consent phishing*). En los entornos **híbridos** —los más comunes hoy— ambos coexisten y se sincronizan vía `Entra Connect`, y ese puente es una vía de escalada por derecho propio: el sub-tema [[AD Identidad híbrida.base|Identidad híbrida]] lo desarrolla en los dos sentidos (on-prem↔cloud).

# Piezas clave del vocabulario

Para moverse por el resto del área conviene tener claro:

- **Dominio**: unidad administrativa y de seguridad que agrupa objetos bajo un mismo espacio de nombres (p. ej. `INLANEFREIGHT.LOCAL`).
- **Bosque (`forest`)**: uno o más dominios que comparten esquema y catálogo global. <mark style="background: #FFB8EBA6;">El bosque, no el dominio, es el verdadero límite de seguridad en AD.</mark>
- **Domain Controller (DC)**: servidor que ejecuta `AD DS`, autentica peticiones y aloja `NTDS.dit`, la base de datos con **todos** los hashes del dominio.
- **Objeto y ACL**: cada usuario, equipo o grupo es un objeto con una lista de control de acceso que define quién puede leerlo o modificarlo — el terreno del abuso de ACLs.
- **Kerberos y NTLM**: los dos protocolos de autenticación de Windows; su funcionamiento a bajo nivel ya está en [[07 - Autenticación de Windows - NTLM y Kerberos]].
- **LDAP**: el protocolo con el que se consulta el directorio. Es la vía principal para enumerar AD —con credenciales o incluso sin ellas vía `rootDSE`— y la mecánica de filtros, atributos de alto valor y su detección viven en su propio sub-tema: [[13 - LDAP en Active Directory]].

# El modelo de "assumed breach"

Las evaluaciones internas modernas parten de una premisa realista: <mark style="background: #ADCCFFA6;">el *assumed breach* asume que el atacante ya dispone de un punto de apoyo</mark> —una posición en la red o una cuenta de dominio de bajos privilegios— en vez de gastar toda la evaluación intentando el acceso inicial.

Tiene sentido: en un incidente real el acceso inicial acaba llegando (phishing, una VPN expuesta, un servicio vulnerable), así que el valor del ejercicio está en demostrar **hasta dónde** escala el atacante desde ese punto. <mark style="background: #FF5582A6;">Desde un único usuario de dominio sin privilegios se alcanza, con más frecuencia de la deseable, el control total del dominio (`Domain Admin`)</mark>. En la práctica alternarás dos modos: **sin credenciales** (posición de red, capturando y envenenando) y **con credenciales** (ya autenticado, enumerando y escalando).

# El ciclo de vida del ataque a AD

```mermaid
flowchart TD
    A[Recon externo<br/>sin credenciales] --> B[Foothold interno<br/>LLMNR/NBT-NS poisoning]
    B --> C[Enumeración<br/>con y sin credenciales]
    C --> D[Acceso a credenciales<br/>Password Spraying · Kerberoasting]
    D --> E[Escalada en el dominio<br/>Abuso de ACLs · DCSync]
    E --> F[Movimiento lateral<br/>y dominio total]
    F --> G[Trusts: hijo→padre<br/>y cross-forest]
    G --> H[Identidad híbrida<br/>salto al tenant Entra ID]
    D -.nuevas credenciales.-> C
```

No es lineal: cada credencial nueva devuelve a la fase de enumeración con más visibilidad. Ese bucle es el corazón del ataque a AD.

# Cómo está organizada esta área

El área recorre el *kill-chain* completo, de los fundamentos a la dominación del bosque, en estos sub-temas (en orden de lectura):

| Sub-tema | Qué cubre |
| --- | --- |
| [[Fundamentos AD.base\|Fundamentos de AD]] | Modelo de identidad (SIDs/tokens/ACLs), dónde viven las credenciales, NTLM y Kerberos por dentro. |
| [[AD Enumeración.base\|Enumeración]] | Recon externo, enumeración del dominio con y sin credenciales, controles de seguridad, *living off the land*. |
| [[AD LDAP.base\|LDAP y enumeración]] | Filtros LDAP, atributos de alto valor, bind anónimo, enumeración con y sin credenciales. |
| [[AD Ataques de credenciales.base\|Ataques de credenciales]] | Envenenamiento `LLMNR`/`NBT-NS`, password spraying, Kerberoasting, AS-REP roasting. |
| [[AD Abuso de ACLs.base\|Abuso de ACLs]] | Primer y enumeración de ACLs, tácticas de abuso, DCSync. |
| [[AD Delegación de Kerberos.base\|Delegación de Kerberos]] | Unconstrained, constrained (S4U) y RBCD. |
| [[AD ADCS.base\|ADCS]] | Catálogo `ESC1`-`ESC16`, Certipy, golden certificate. |
| [[AD Escalada y movimiento.base\|Escalada y movimiento]] | Acceso privilegiado, *double hop*, vulnerabilidades *bleeding-edge*, misconfiguraciones. |
| [[AD Abuso de GPO.base\|Abuso de GPO]] | Abuso de permisos sobre GPO y enlaces de OU para ejecución masiva. |
| [[AD MSSQL y SCCM.base\|MSSQL y SCCM]] | MSSQL en AD (enlaces, coerción) y ataques a SCCM/MECM. |
| [[AD Trusts de dominio.base\|Trusts de dominio]] | Confianzas hijo→padre y *cross-forest*. |
| [[AD Dominación de dominio.base\|Dominación y persistencia]] | Golden/silver/diamond/sapphire y persistencia de directorio. |
| [[AD Defensa y arsenal.base\|Defensa, detección y arsenal]] | Hardening, auditoría, detección/evasión y arsenal de herramientas. |
| [[Evasión y OPSEC.base\|Evasión y OPSEC]] | OPSEC a nivel CRTO: mindset, recon sigiloso, Kerberos, tickets, credential access, movimiento lateral. |
| [[AD Identidad híbrida.base\|Identidad híbrida]] | El puente on-prem↔Entra ID: Entra Connect, Seamless SSO, PRT, pivotes en ambos sentidos. |
| [[AD Playbook.base\|Playbook]] | La cadena completa encadenada, con puntos de decisión y callejones sin salida. |

# Atacar AD desde Linux y desde Windows

Aunque AD es tecnología Windows, <mark style="background: #FFB8EBA6;">rara vez atacarás solo desde Windows</mark>: el host de ataque suele ser Linux —con `impacket`, `NetExec`, `BloodHound`, `Responder`— y en otras ocasiones un Windows unido al dominio —con `PowerView`, `Rubeus`, `SharpHound`, `Inveigh`—. Por eso cada técnica de esta área cubre **ambos toolsets**. El inventario completo, con el estado 2026 de cada herramienta, vive en [[67 - Arsenal de herramientas AD]].

> [!warning]+ Todo esto se registra
> El AD moderno está fuertemente instrumentado: DCs con auditoría avanzada y, sobre todo, **Microsoft Defender for Identity** (MDI), que detecta Kerberoasting, DCSync, reconocimiento LDAP y movimiento lateral casi en tiempo real. Cada técnica de esta área tiene su contrapartida de telemetría; la opsec se trata en [[66 - Detección y evasión en AD]].

> [!example]+ Estas técnicas encadenadas en un engagement real
> El [[80 - Playbook de un compromiso de AD]] encadena toda el área en el recorrido de un engagement, con los puntos de decisión y los callejones sin salida. Y el capstone [[13 - Compromiso del dominio]] muestra la cadena `GenericWrite → Kerberoasting dirigido → GenericAll → DCSync` sobre una red completa, integrada con la parte web, de infraestructura y de pivoting — un pentest de principio a fin donde AD es solo el último tramo.
