---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Post-Explotacion
  - Tipo/Playbook
Descripción: "La cadena de ataque de principio a fin: no reexplica técnicas, las encadena con puntos de decisión, callejones sin salida y la tabla de qué ya no funciona en 2026"
Fecha de actualización: 2026-12-29
Nota previa: "[[79 - Detección y OPSEC en identidad híbrida]]"
Nota siguiente: ""
Area: "[[AD Playbook.base|Playbook]]"
---

Esta nota es el tejido conectivo del área: encadena las técnicas atómicas en el recorrido de un engagement real. <mark style="background: #ADCCFFA6;">No reexplica nada —enlaza—; lo que aporta son las **transiciones, los puntos de decisión y los callejones sin salida**</mark>, que es justo lo que no cabe en una nota de técnica. Todo, asumiendo el modelo de operación desde un C2 ([[07 - Operar AD desde un C2]]).

> [!tip]+ El mismo flujo, en lienzo clicable
> Para usarlo **delante de un dominio real** —ver el "todo" de un vistazo sin leer notas— está el lienzo [[Mapa maestro del compromiso de AD.excalidraw|Mapa maestro del compromiso de AD]]: siete zonas, cada caja enlazada a su nota, con las trampas de 2026 y la telemetría que enciende cada paso en columnas transversales. Esta nota es la versión en texto, con los criterios de abandono desarrollados.

![[Mapa maestro del compromiso de AD.excalidraw|100%]]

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

# Señales

Lo que devuelve el dominio, traducido. <mark style="background: #ADCCFFA6;">Es la tabla que se mira cuando algo «no funciona» y no se sabe si es la técnica, el parche o el reloj</mark>.

| Lo que ves | Qué significa | A dónde va |
| - | - | - |
| `KDC_ERR_C_PRINCIPAL_UNKNOWN` (`0x6`) | la cuenta **no existe** | oráculo de `userenum`, sin tocar el contador de bloqueo → [[00 - Kerbrute - el oráculo de Kerberos y userenum\|Kerbrute]] |
| `KDC_ERR_PREAUTH_REQUIRED` (`0x19`) | la cuenta **existe** | lista de usuarios válidos → paso 3 |
| `KDC_ERR_ETYPE_NOTSUPP` (`0xE`) | el KDC **rechazó el downgrade** a RC4 | dominio AES-only: no fuerces RC4, es ruido y no cuela → [[28 - Kerberoasting\|28]] |
| `KRB_AP_ERR_SKEW` | desfase de reloj **> 5 min** con el DC | no es una defensa: sincroniza y repite. Mata cualquier paso de Kerberos → [[04 - Kerberos por dentro\|04]] |
| `Ticket Encryption Type 0x17` en un dominio que emite AES | tu propio intento de downgrade, visible en el log del cliente | cambia a AES antes de seguir → [[70 - OPSEC de Kerberos\|70]] |
| Relay que conecta y muere al negociar | **firma SMB** obligatoria (24H2 / Server 2025) | el relay a SMB está muerto en ese host → fuerza auth **HTTP** hacia LDAP/ADCS (paso 1) |
| `STATUS_LOGON_FAILURE` repetido en el mismo usuario | contraseña mala, cuenta viva | revisa la ventana antes de insistir: el `4625` en ráfaga es el patrón que busca todo SIEM → [[27 - Password Spraying interno\|27]] |
| Delegación que falla contra un admin concreto | la cuenta está en `Protected Users` o marcada *sensitive* | callejón: cambia de admin o de ruta (paso 4) |
| `badPwdCount` bajo leído de un DC al azar | valor **local y parcial**, no el total del dominio | no lo uses como presupuesto de intentos → [[27 - Password Spraying interno\|27]] |

> [!danger]+ Sin control, no hay oráculo
> Antes de tachar una técnica por un error, comprueba que el error es **de esa técnica** y no del entorno. Dos controles que cuestan una petición cada uno: una autenticación **que sabes buena** contra el mismo DC (separa «mi credencial es mala» de «el servicio rechaza»), y `nxc smb <rango>` para leer la versión de sistema de todo el segmento. <mark style="background: #FF5582A6;">Un `KRB_AP_ERR_SKEW` sin diagnosticar parece un bloqueo y es un reloj</mark>.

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

# Reporte

Lo que se captura **por el camino**, porque repetir un paso de AD cuesta mucho más que repetir una petición web.

| Pieza | Por qué el triaje la pide |
| - | - |
| La **cadena completa**, paso a paso, con hora y host | es el hallazgo: en AD lo que se reporta es la ruta, no la técnica suelta |
| El **nivel de parche** del host donde funcionó una técnica de la tabla de arriba | convierte «conseguí DA» en un **hallazgo de parcheo** accionable |
| La arista de BloodHound que habilitó el salto | el cliente la puede borrar; es la corrección concreta |
| Cuentas y SPN tocados, con sus `etype` | permite al defensor reconstruir y cazar |
| Hashes y tickets **redactados** | se demuestra la lectura, no se entrega el material |
| Lo que quedó **persistido** | un shadow credential, un SPN añadido, un RBCD escrito: hay que listarlo para que lo limpien |
| Cobertura ATT&CK de cada paso | lo pide el informe de red team → [[64 - Hardening de Active Directory\|64]] |

Formato y severidad: `Red Team/Pentesting/11 - Documentación y reporting/06 - Cómo redactar un hallazgo.md`.

> [!danger]+ Límites de alcance
> - **DCSync y NTDS**: demuestra que puedes, vuelca lo mínimo, y **no** saques el fichero del entorno del cliente.
> - **Golden / diamond ticket**: se forja para probar la persistencia, no para operar con él. Documenta el `krbtgt` usado y pide la doble rotación.
> - **Trusts y Entra ID**: cruzar al bosque padre o al tenant puede salirse del alcance firmado. <mark style="background: #FF5582A6;">Es la frontera que más engagements rompe</mark>: confírmalo antes, no después.
> - Lo escrito en el directorio (RBCD, shadow cred, SPN) es un **cambio en producción**. Anótalo en el momento o no se limpia.

# Criterio de abandono

- <mark style="background: #FF5582A6;">BloodHound no pinta ninguna ruta desde lo que controlas</mark> → no insistas en el grafo: vuelve al paso 3 a por **más credenciales**, que es lo que redibuja el grafo. Un grafo sin ruta casi siempre es un grafo con pocos *owned*.
- Firma SMB universal **y** EPA en LDAPS **y** sin WebClient → la familia de relay está cerrada en ese entorno. Pivota a credenciales (roasting, GPP, Snaffler) o a ADCS por enrolamiento directo.
- El *strong certificate mapping* bloquea los ESC de plantilla y no hay ESC9/ESC16 → cierra ADCS y vuelve al grafo.
- Tienes DA pero el objetivo del engagement estaba en otro bosque o en el tenant → no es abandono, es **cambio de fase**: paso 7, con el alcance confirmado.
- Cada intento devuelve el **mismo** error con entradas muy distintas → no es la técnica, es el entorno (reloj, etype, canal). Diagnostica con los controles de § Señales antes de probar la quinta variante.

> [!info]+ Notas que sostienen cada paso
> [[04 - Kerberos por dentro|04 · Kerberos y el reloj]] · [[05 - El PAC por dentro|05 · el PAC]] · [[09 - Enumeración inicial del dominio|09 · userenum]] · [[21 - Envenenamiento LLMNR y NBT-NS|21 · envenenamiento]] · [[22 - Coerción de autenticación|22 · coerción]] · [[23 - NTLM Relay|23 · relay]] · [[27 - Password Spraying interno|27 · spraying y bloqueo]] · [[28 - Kerberoasting|28 · kerberoasting]] · [[29 - AS-REP Roasting|29 · AS-REP]] · [[32 - Tácticas de abuso de ACLs|32 · ACLs]] · [[33 - DCSync|33 · DCSync]] · [[36 - Delegación restringida (constrained)|36 · constrained]] · [[37 - Delegación basada en recursos (RBCD)|37 · RBCD]] · [[39 - Primer de ADCS|39 · ADCS]] · [[43 - Mapeo débil y ESCs modernos (ESC9-ESC17)|43 · ESC9-ESC17]] · [[46 - Movimiento lateral|46 · lateral]] · [[48 - El problema Double Hop de Kerberos|48 · double hop]] · [[50 - Configuraciones erróneas varias|50 · misconfigs]] · [[57 - Ataque a trust hijo a padre|57 · trust hijo-padre]] · [[58 - Abuso de trust cross-forest|58 · cross-forest]] · [[60 - Golden ticket|60 · golden]] · [[62 - Diamond y Sapphire tickets|62 · diamond]] · [[63 - Persistencia de directorio|63 · persistencia]] · [[66 - Detección y evasión en AD|66 · evasión]] · [[70 - OPSEC de Kerberos|70 · OPSEC Kerberos]] · [[71 - Forjado de tickets y su detección|71 · detección de tickets]] · [[76 - Del on-prem a la nube|76 · a la nube]].

> [!info]+ Fuentes
> Síntesis propia del área; metodología alineada con [[00 - Anatomía de un engagement completo|el capstone de Attacking Enterprise Networks]], [TheHacker.Recipes — AD](https://www.thehacker.recipes/ad/) y las rutas de [[02 - Las aristas de BloodHound y qué técnica es cada una|BloodHound]].
