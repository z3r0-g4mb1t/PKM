---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Post-Explotacion
Descripción: "La cadena de ataque de principio a fin, en modo playbook: no reexplica técnicas, las encadena con puntos de decisión y callejones sin salida de un dominio real"
Fecha de actualización: 2026-11-23
Nota previa: "[[77 - Detección y OPSEC en identidad híbrida]]"
Nota siguiente: ""
Area: "[[AD Playbook.base|Playbook]]"
---
---

Esta nota es el tejido conectivo del área: encadena las técnicas atómicas en el recorrido de un engagement real. <mark style="background: #ADCCFFA6;">No reexplica nada —enlaza—; lo que aporta son las **transiciones, los puntos de decisión y los callejones sin salida**</mark>, que es justo lo que no cabe en una nota de técnica. Todo, asumiendo el modelo de operación desde un C2 ([[05 - Operar AD desde un C2]]).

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

# 0 · Foothold y contexto

Partes de un implante en un host interno (phishing, servicio vulnerable) o de acceso de red sin credenciales. La primera pregunta es **qué identidad tienes**: ninguna, un usuario de dominio, o SYSTEM en un equipo unido. Eso decide la fase de entrada.

# 1 · Sin credenciales, en la red

El objetivo es la **primera credencial o contexto de máquina**:

- <mark style="background: #FFB86CA6;">Escucha y envenena</mark>: [[19 - Envenenamiento LLMNR y NBT-NS]] + [[21 - NTLM Relay]]; `mitm6` → relay a LDAPS es el vector más rentable en un AD por defecto.
- Sin tocar nada: [[27 - AS-REP Roasting]] con una lista de usuarios, y **Timeroasting** / enumeración de RIDs por NTP.
- **Decisión**: ¿el SMB signing está universal (24H2/Server 2025)? Entonces el relay a SMB está muerto → fuerza auth **HTTP** (WebClient/`mitm6`) para llegar a LDAP/ADCS.

# 2 · Primer usuario de dominio → enumerar

Con cualquier credencial, **mapea antes de atacar**: [[01 - Recolección con SharpHound|SharpHound]] → [[02 - Análisis, aristas y Cypher|BloodHound]] marca *Owned* y pide la ruta a DA. En paralelo, LDAP de alto valor ([[13 - Filtros de alto valor para el atacante]]) y [[48 - Configuraciones erróneas varias]] (GPP, `description`, gMSA).

# 3 · Quick wins de credenciales

Antes de exploits: [[26 - Kerberoasting]], [[27 - AS-REP Roasting]], GPP/Snaffler. Craquea o, mejor, **relaya** para no depender de contraseñas débiles. <mark style="background: #FFB8EBA6;">Decisión del etype</mark>: si el dominio es AES-only, no fuerces RC4 (ruidoso y no cuela).

# 4 · La ruta a privilegio — lo que diga el grafo

Aquí el playbook se bifurca según lo que BloodHound/enum revele. No son excluyentes; eliges la más limpia:

- **ACLs** → [[30 - Tácticas de abuso de ACLs]] → `GenericWrite`→shadow cred, o derechos de replicación → [[31 - DCSync]].
- **Delegación** → [[34 - Delegación restringida (constrained)]] / [[35 - Delegación basada en recursos (RBCD)]]; el *alternate service* convierte un SPN inocuo en DCSync.
- **ADCS** → el árbol de [[37 - Primer de ADCS]]; **decisión 2026**: si el *strong mapping* bloquea un ESC1 ingenuo, pivota a [[41 - Mapeo débil y ESCs modernos (ESC9-ESC16)|ESC9/ESC16]].
- **Coerción → relay** → [[20 - Coerción de autenticación]] + [[21 - NTLM Relay]] → RBCD/ADCS.

<mark style="background: #FF5582A6;">Callejón típico</mark>: la cuenta a suplantar está en `Protected Users` o marcada *sensitive* → la delegación la rechaza; elige otro admin o cambia de ruta.

# 5 · Movimiento lateral hacia el privilegio

Rara vez el objetivo está donde entraste. Muévete a donde hay **sesiones privilegiadas** ([[44 - Movimiento lateral]]), cuidando el *double hop* ([[46 - El problema Double Hop de Kerberos]]) y los *logon types* que cachean credenciales. `wmiexec`/WinRM antes que PsExec por huella.

# 6 · Domain Admin → dominación y persistencia

Con DA (o equivalente: DCSync), vuelca el NTDS y decide persistencia: [[58 - Golden ticket]]/[[60 - Diamond y Sapphire tickets|diamond]] (prefiere diamond por sigilo), o persistencia de directorio ([[61 - Persistencia de directorio]]). La detección de cada ticket, en [[69 - Forjado de tickets y su detección]].

# 7 · Más allá del dominio

El engagement rara vez acaba en un dominio: [[55 - Ataque a trust hijo a padre]] y [[56 - Abuso de trust cross-forest]] para el bosque, y <mark style="background: #8000E1A6;">el puente a la nube</mark> ([[74 - Del on-prem a la nube]]): desde DA, el silver ticket de `AZUREADSSOACC$` o la cuenta de sync te dan el tenant de Entra ID.

> [!important]+ OPSEC y documentación transversales
> En paralelo a todo: ritmo humano, AES sobre RC4, LotL y limpieza ([[64 - Detección y evasión en AD]], sub-tema [[Evasión y OPSEC.base|Evasión y OPSEC]]). Y documenta cada paso con su hora, host y ATT&CK ([[62 - Hardening de Active Directory]]) — el informe se escribe sobre la marcha, no al final.

> [!info]+ Fuentes
> Síntesis propia del área; metodología alineada con [[00 - Anatomía de un engagement completo|el capstone de Attacking Enterprise Networks]], [TheHacker.Recipes — AD](https://www.thehacker.recipes/ad/) y las rutas de [[02 - Análisis, aristas y Cypher|BloodHound]].
