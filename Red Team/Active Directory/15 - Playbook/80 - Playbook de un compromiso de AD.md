---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Post-Explotacion
  - Tipo/Playbook
Descripción: "La cadena de ataque de principio a fin: no reexplica técnicas, las encadena con puntos de decisión, callejones sin salida y la tabla de qué ya no funciona en 2026"
Fecha de actualización: 2026-12-26
Nota previa: "[[79 - Detección y OPSEC en identidad híbrida]]"
Nota siguiente: ""
Area: "[[AD Playbook.base|Playbook]]"
---

Esta nota es el tejido conectivo del área: encadena las técnicas atómicas en el recorrido de un engagement real. <mark style="background: #ADCCFFA6;">No reexplica nada —enlaza—; lo que aporta son las **transiciones, los puntos de decisión y los callejones sin salida**</mark>, que es justo lo que no cabe en una nota de técnica. Todo, asumiendo el modelo de operación desde un C2 ([[07 - Operar AD desde un C2]]).

```mermaid
flowchart TD
    A[En red, sin credenciales] --> B[Primer usuario de dominio]
    B --> C[Quick wins de credenciales]
    C --> D{¿Qué ruta a privilegio<br/>pinta BloodHound?}
    D -->|ACL / shadow| E[ACL → DCSync]
    D -->|delegación| F[S4U / RBCD]
    D -->|ADCS| G[ESC → cert → TGT]
    D -->|coerción| H[coerción → relay → RBCD]
    E & F & G & H --> I[Movimiento lateral a sesión privilegiada]
    I --> J[Domain Admin]
    J --> K[Dominación y persistencia]
    K --> L[Trusts y / o tenant Entra ID]
```

# Lo que ya no funciona: la tabla que ahorra la mitad del tiempo

La diferencia entre un playbook de 2021 y uno de 2026 no está en las técnicas nuevas, está en saber cuáles **ya no pagan**. Microsoft ha ido cerrando por fases, y cada fecha de *enforcement* retira una técnica del repertorio o le quita la ventaja que la hacía interesante.

| Técnica | Qué la frena | Desde | ¿Muerta? |
| --- | --- | --- | --- |
| Relay NTLM a SMB | Firma SMB por defecto | Win 11 24H2 / Server 2025 | Solo contra hosts sin actualizar |
| Relay a LDAPS | Channel binding (EPA) | Endurecimiento por fases desde 2024 | Sí, con EPA activo |
| noPac | `PacRequestorEnforcement` | 11-oct-2022 | <mark style="background: #FF5582A6;">Sí</mark> |
| Silver ticket "puro" | *FullPacChecksum* + Network Ticket Logon | 10-oct-2023 / abr-2025 | Prácticamente |
| ESC1 ingenuo | *Strong certificate mapping* | 11-feb-2025 | Pivota a ESC9/ESC16 |
| Certificados fuera del NTAuth store | `CVE-2025-26647` | oct-2025 | Sí |
| Kerberoasting con RC4 forzado | KDC por defecto a AES-SHA1 | 14-abr-2026 | No, pero se nota |
| NTLMv1 / `--disable-ess` | Retirado del sistema | Win 11 24H2 | Sí |
| Robo clásico de la NAA de SCCM | Fin del modo HTTP-only | MECM 2509 (2026) | Sí en entornos al día |
| Pass-the-PRT fuera del equipo | Clave de sesión en el TPM | — | Salvo en Android, iOS y **Linux** |

> [!important]+ Cómo usar esta tabla sin equivocarse en las dos direcciones
> <mark style="background: #8000E1A6;">El error caro no es intentar algo muerto: es **descartar** algo que sigue vivo</mark>. Ninguna de estas fechas describe el parque que te vas a encontrar: describe el plan publicado por Microsoft. En un entorno real convives con servidores de 2016 sin tocar, un DC que se quedó en una rama anterior y hosts fuera del ciclo de parcheo.
>
> La regla operativa: <mark style="background: #FFB8EBA6;">comprueba el nivel de parche **antes** de tachar una técnica</mark>, y cuando la tabla dice «sí, muerta», tradúcelo a «muerta **si está parcheado**». Un `nxc smb <rango>` te da las versiones de sistema de todo el segmento en un comando, y es la primera consulta que justifica media hora de trabajo posterior.
>
> Y al revés, para el informe: una técnica que funciona porque el host no está al día **es un hallazgo de parcheo**, no solo un paso del ataque. Esa distinción es la que separa un informe de pentester de una lista de comandos.

# 0 · Foothold y contexto

Partes de un implante en un host interno (phishing, servicio vulnerable) o de acceso de red sin credenciales. La primera pregunta es **qué identidad tienes**: ninguna, un usuario de dominio, o SYSTEM en un equipo unido. Eso decide la fase de entrada.

# 1 · Sin credenciales, en la red

El objetivo es la **primera credencial o contexto de máquina**:

- <mark style="background: #FFB86CA6;">Escucha y envenena</mark>: [[21 - Envenenamiento LLMNR y NBT-NS]] + [[23 - NTLM Relay]]; `mitm6` → relay a LDAPS es el vector más rentable en un AD por defecto.
- Sin tocar nada: [[29 - AS-REP Roasting]] con una lista de usuarios, y **Timeroasting** / enumeración de RIDs por NTP.
- **Decisión**: ¿el SMB signing está universal (24H2/Server 2025)? Entonces el relay a SMB está muerto → fuerza auth **HTTP** (WebClient/`mitm6`) para llegar a LDAP/ADCS.

# 2 · Primer usuario de dominio → enumerar

Con cualquier credencial, **mapea antes de atacar**: [[01 - Recolección con SharpHound|SharpHound]] → [[02 - Las aristas de BloodHound y qué técnica es cada una|BloodHound]] marca *Owned* y pide la ruta a DA. En paralelo, LDAP de alto valor ([[15 - Filtros de alto valor para el atacante]]) y [[50 - Configuraciones erróneas varias]] (GPP, `description`, gMSA).

# 3 · Quick wins de credenciales

Antes de exploits: [[28 - Kerberoasting]], [[29 - AS-REP Roasting]], GPP/Snaffler. Craquea o, mejor, **relaya** para no depender de contraseñas débiles. <mark style="background: #FFB8EBA6;">Decisión del etype</mark>: si el dominio es AES-only, no fuerces RC4 (ruidoso y no cuela).

# 4 · La ruta a privilegio — lo que diga el grafo

Aquí el playbook se bifurca según lo que BloodHound/enum revele. No son excluyentes; eliges la más limpia:

- **ACLs** → [[32 - Tácticas de abuso de ACLs]] → `GenericWrite`→shadow cred, o derechos de replicación → [[33 - DCSync]].
- **Delegación** → [[36 - Delegación restringida (constrained)]] / [[37 - Delegación basada en recursos (RBCD)]]; el *alternate service* convierte un SPN inocuo en DCSync.
- **ADCS** → el árbol de [[39 - Primer de ADCS]]; **decisión 2026**: si el *strong mapping* bloquea un ESC1 ingenuo, pivota a [[43 - Mapeo débil y ESCs modernos (ESC9-ESC17)|ESC9/ESC16]].
- **Coerción → relay** → [[22 - Coerción de autenticación]] + [[23 - NTLM Relay]] → RBCD/ADCS.

<mark style="background: #FF5582A6;">Callejón típico</mark>: la cuenta a suplantar está en `Protected Users` o marcada *sensitive* → la delegación la rechaza; elige otro admin o cambia de ruta.

# 5 · Movimiento lateral hacia el privilegio

Rara vez el objetivo está donde entraste. Muévete a donde hay **sesiones privilegiadas** ([[46 - Movimiento lateral]]), cuidando el *double hop* ([[48 - El problema Double Hop de Kerberos]]) y los *logon types* que cachean credenciales. `wmiexec`/WinRM antes que PsExec por huella.

# 6 · Domain Admin → dominación y persistencia

Con DA (o equivalente: DCSync), vuelca el NTDS y decide persistencia: [[60 - Golden ticket]]/[[62 - Diamond y Sapphire tickets|diamond]] (prefiere diamond por sigilo), o persistencia de directorio ([[63 - Persistencia de directorio]]). La detección de cada ticket, en [[71 - Forjado de tickets y su detección]].

# 7 · Más allá del dominio

El engagement rara vez acaba en un dominio: [[57 - Ataque a trust hijo a padre]] y [[58 - Abuso de trust cross-forest]] para el bosque, y <mark style="background: #8000E1A6;">el puente a la nube</mark> ([[76 - Del on-prem a la nube]]): desde DA, el silver ticket de `AZUREADSSOACC$` o la cuenta de sync te dan el tenant de Entra ID.

> [!important]+ OPSEC y documentación transversales
> En paralelo a todo: ritmo humano, AES sobre RC4, LotL y limpieza ([[66 - Detección y evasión en AD]], sub-tema [[Evasión y OPSEC.base|Evasión y OPSEC]]). Y documenta cada paso con su hora, host y ATT&CK ([[64 - Hardening de Active Directory]]) — el informe se escribe sobre la marcha, no al final.

> [!info]+ Fuentes
> Síntesis propia del área; metodología alineada con [[00 - Anatomía de un engagement completo|el capstone de Attacking Enterprise Networks]], [TheHacker.Recipes — AD](https://www.thehacker.recipes/ad/) y las rutas de [[02 - Las aristas de BloodHound y qué técnica es cada una|BloodHound]].
