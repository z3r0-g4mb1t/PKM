---
tags:
  - Active-Directory
  - Linux
  - Pentesting/Post-Explotacion
  - Tipo/Introduccion
Descripción: "bloodyAD convierte cada abuso de ACL en un subcomando legible, con una gramática de cuatro verbos y autenticación por contraseña, hash, Kerberos o certificado"
Fecha de actualización: 2026-12-26
Nota previa: ""
Nota siguiente: "[[01 - Enumerar con bloodyAD - get writable y resolve-sd]]"
Area: "[[bloodyAD.base|bloodyAD]]"
---

<mark style="background: #ADCCFFA6;">`bloodyAD` es la herramienta que convierte «tengo `GenericWrite` sobre este objeto» en un comando de una línea</mark>. Donde impacket reparte cada abuso entre un script distinto —`rbcd.py`, `dacledit.py`, `owneredit.py`, `addcomputer.py`— bloodyAD los unifica bajo cuatro verbos con nombres que se leen. Es el complemento natural de BloodHound: el grafo señala la arista, bloodyAD la ejecuta.

# La gramática: cuatro verbos

```shell-session
$ bloodyAD --host dc01.inlanefreight.local -d inlanefreight.local -u forend -p 'Klmcargo2' <verbo> <subcomando> [args]
```

| Verbo | Para qué |
| --- | --- |
| `get` | Leer: objetos, atributos, descriptores de seguridad, qué puedes escribir |
| `add` | Añadir: miembros a grupos, derechos, credenciales de clave, equipos, registros DNS |
| `set` | Modificar: contraseñas, atributos |
| `remove` | Deshacer — <mark style="background: #FF5582A6;">el verbo que hace que esta herramienta sea usable en un engagement</mark> |
| `msldap` | Grupo experimental, con operaciones de bajo nivel sobre descriptores |

Que `remove` sea un verbo de primera clase y no una nota al pie importa más de lo que parece: todo abuso de ACL exige revertir el cambio ([[32 - Tácticas de abuso de ACLs]]), y una herramienta que te deja deshacer con la misma sintaxis con la que hiciste reduce muchísimo la probabilidad de dejarte algo puesto.

# Autenticarse

```shell-session
$ bloodyAD --host dc01 -d inlanefreight.local -u forend -p 'Klmcargo2' get children
$ bloodyAD --host dc01 -d inlanefreight.local -u forend -p ':<NTHASH>' get children
$ bloodyAD --host dc01 -d inlanefreight.local -u forend -k get children
$ bloodyAD --host dc01 -d inlanefreight.local -c 'path/to/key:path/to/cert' get children
$ bloodyAD --host dc01 -d inlanefreight.local -u forend -p 'Klmcargo2' -s get children
```

| Flag | Qué es |
| --- | --- |
| `-H`, `--host` | El DC objetivo. Es **obligatorio** |
| `-d`, `-u`, `-p` | Dominio, usuario, contraseña (o hash) |
| `-k` | «Enable Kerberos authentication. If '-p' is provided it will try to query a TGT with it» |
| `-c` | «Schannel authentication or krb pkinit if -k also provided, e.g: "path/to/key:path/to/cert"» |
| `-f` | Formato de la credencial: `b64`, `hex`, `aes`, `rc4`, `default` |
| `-s`, `--secure` | «Use LDAP/GC over TLS (LDAPS/GCS)» |
| `--gc` | Consultar el **Global Catalog** en vez del DC |
| `-i`, `--dc-ip` | IP del DC cuando el nombre no resuelve |
| `--json` | Salida en JSON |

<mark style="background: #8000E1A6;">`-s` no es opcional para varias operaciones</mark>: escribir una contraseña o un `unicodePwd` exige canal cifrado, igual que con cualquier cliente LDAP. Si una escritura falla con un error de operación inesperado, probar con `-s` es lo primero.

El `-c` con PKINIT es la pieza que cierra el círculo del abuso de ADCS: con un certificado obtenido por ESC1 te autenticas directamente, sin pasar por el hash ([[41 - Escalada por plantillas (ESC1-ESC4)]]).

# El mapa de subcomandos que importan

Agrupados por lo que consiguen, no por su verbo:

| Objetivo | Subcomando |
| --- | --- |
| Tomar control total de un objeto | `add genericAll <target> <trustee>` |
| Conseguir DCSync | `add dcsync <trustee>` |
| Shadow credentials | `add shadowCredentials` |
| Configurar RBCD | `add rbcd` |
| Crear una cuenta de equipo | `add computer` |
| Meter a alguien en un grupo | `add groupMember` |
| Cambiar una contraseña | `set password` |
| Tocar flags de `userAccountControl` | `add uac <target> -f <FLAG>` |
| Crear un registro DNS (ADIDNS) | `add dnsRecord` |
| El ataque **BadSuccessor** (dMSA) | `add badSuccessor` |

Dos de estos dicen en su propia ayuda qué permiso necesitan, lo que ahorra tanteo:

- `add genericAll`: «Give full control to trustee on target and descendants (**you must own the object or have WriteDacl**)».
- `add dcsync`: «Add DCSync right on domain to provided trustee (**Requires to own or to have WriteDacl on domain object**)».

<mark style="background: #FFB86CA6;">`add uac` acepta varios flags a la vez</mark> —«can be called multiple times if multiple flags to add (e.g `-f DONT_REQ_PREAUTH -f DONT_EXPIRE_PASSWORD`)»—, que es exactamente cómo se prepara una cuenta para [[29 - AS-REP Roasting|AS-REP Roasting]] cuando tienes escritura sobre ella. Los valores de cada flag están en [[15 - Filtros de alto valor para el atacante]].

Y `add badSuccessor` merece atención: es el abuso de **dMSA** (*delegated Managed Service Accounts*) de Server 2025, y que esté implementado como subcomando de primera clase indica lo accesible que es el vector. Impacket también lo trae ya como `badsuccessor.py`.

> [!warning]+ Cada escritura queda registrada
> Todo lo que hace el verbo `add` o `set` sobre el directorio genera un **`5136`** (objeto modificado) en el DC, y sobre atributos que en condiciones normales no cambian nunca: `msDS-KeyCredentialLink`, `msDS-AllowedToActOnBehalfOfOtherIdentity`, `nTSecurityDescriptor`. <mark style="background: #FF5582A6;">No hay forma sigilosa de escribir en el directorio</mark>; lo que se controla es cuántas veces escribes y si lo reviertes. Telemetría en [[66 - Detección y evasión en AD]].

> [!info]+ Fuentes
> Verbos, flags globales y textos de ayuda citados del [User Guide de CravateRouge/bloodyAD](https://github.com/CravateRouge/bloodyAD/wiki/User-Guide), consultado el 2026-12-26. El subcomando `set owner` aparece en la documentación pero no pudo verificarse de forma literal; `msldap changeowner` sí está confirmado, y el propio wiki marca el grupo `msldap` como experimental.
