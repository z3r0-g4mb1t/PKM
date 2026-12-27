---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Post-Explotacion
Descripción: "Los dos subcomandos de Certipy que no atacan plantillas: shadow para secuestrar una cuenta por su msDS-KeyCredentialLink, y account para crear o modificar cuentas de máquina"
Fecha de actualización: 2026-12-26
Nota previa: "[[01 - Certipy - find y explotación de los ESC]]"
Nota siguiente: ""
Area: "[[Certipy.base|Certipy]]"
---

Certipy se asocia a los ESC, pero dos de sus subcomandos no tienen nada que ver con plantillas vulnerables: <mark style="background: #ADCCFFA6;">`shadow` y `account` explotan la **infraestructura de certificados que el dominio ya tiene**, aprovechando que ADCS convierte cualquier escritura sobre un atributo en una vía de autenticación</mark>. Son los que resuelven el «tengo `GenericWrite` sobre esta cuenta, ¿y ahora qué?».

# `shadow`: secuestrar una cuenta sin tocar su contraseña

El ataque de *shadow credentials* escribe una clave pública tuya en el atributo `msDS-KeyCredentialLink` del objetivo, y luego se autentica por PKINIT con la privada correspondiente. <mark style="background: #FFB86CA6;">No cambias la contraseña, no la reseteas, no rompes nada</mark> — por eso es la primera opción cuando el objetivo es una cuenta en uso y un reseteo delataría el compromiso.

Las acciones que documenta el propio Certipy son seis: `list`, `add`, `remove`, `clear`, `info` y `auto`.

```shell-session
# El flujo completo en un paso: añade la clave, autentica, limpia
$ certipy shadow auto -u forend@inlanefreight.local -p Klmcargo2 -account 'DC01$' -dc-ip 172.16.5.5

# Y el flujo manual, cuando quieres control de cada paso
$ certipy shadow list   -u forend@inlanefreight.local -p Klmcargo2 -account 'DC01$'
$ certipy shadow add    -u forend@inlanefreight.local -p Klmcargo2 -account 'DC01$' -out dc01.pfx
$ certipy shadow remove -u forend@inlanefreight.local -p Klmcargo2 -account 'DC01$' -device-id <id>
```

> [!important]+ `list` e `info` antes de `auto`, siempre
> `auto` «automatically exploit» hace las tres cosas de golpe, y es cómodo. Pero mira primero: <mark style="background: #FF5582A6;">si el atributo ya tenía entradas, necesitas saber cuáles eran</mark>, porque Windows Hello for Business las usa de verdad. Borrar lo que había con `clear` en una cuenta que usa Hello **le quita el inicio de sesión al usuario**, y eso se nota el mismo día.
>
> `remove -device-id <id>` retira solo la tuya, que es la limpieza correcta. `clear` vacía el atributo entero y casi nunca es lo que quieres en un engagement real. El `-device-id` lo saca precisamente de `list`.

El flag `-out` guarda el `.pfx` resultante; `-account` apunta al objetivo y, si lo omites, «if omitted, the user specified in the target will be used» — es decir, actúa sobre ti mismo, que es lo que quieres cuando el ataque es sobre tu propia cuenta para obtener un certificado.

# `account`: crear y amasar cuentas de máquina

El otro subcomando cubre el ciclo de vida de cuentas: `create`, `read`, `update` y `delete`. Su uso principal es **crear la cuenta de máquina** que hace falta para RBCD ([[37 - Delegación basada en recursos (RBCD)]]), aprovechando el `ms-DS-MachineAccountQuota`:

```shell-session
$ certipy account create -u forend@inlanefreight.local -p Klmcargo2 \
      -user 'EVIL$' -pass 'Password123!' -dns evil.inlanefreight.local
```

Y su uso más interesante es `update`, que escribe atributos sobre una cuenta que ya existe:

| Flag | Qué pone |
| --- | --- |
| `-dns hostname` | «set the DNS hostname for the account (e.g., computer.domain.local)» |
| `-upn principal name` | «set the User Principal Name for the account» |
| `-sam account name` | «set the SAM Account Name for the account (e.g., computer$ or username)» |
| `-spns service names` | «set the Service Principal Names for the account (**comma-separated**)» |
| `-pass password` | «set the password for the account» |

<mark style="background: #8000E1A6;">`-upn` es el que convierte esto en escalada</mark>: si tienes escritura sobre una cuenta y le pones el UPN de un administrador, un certificado emitido para ella se mapea a ese administrador — que es exactamente el mecanismo de [[43 - Mapeo débil y ESCs modernos (ESC9-ESC17)|ESC9 y ESC10]]. El `account update` es la mitad de ese ataque, y por eso vive en esta herramienta y no en un módulo de LDAP genérico.

> [!warning]+ `-spns`, en plural, y dos cosas que la ayuda no dice
> El flag es `-spns`, no `-spn`, y acepta varios separados por comas. Es un error fácil y el mensaje de ayuda no es obvio.
>
> Y dos huecos honestos en la documentación: <mark style="background: #FFB8EBA6;">ni `shadow` ni `account` documentan qué derechos necesitan</mark> — la ayuda no menciona `msDS-KeyCredentialLink`, ni permisos de escritura, ni ninguna ACL. Lo que necesitas de verdad para cada uno está en las notas del ataque ([[32 - Tácticas de abuso de ACLs]]), no aquí. Tampoco dice qué flags de atributo aplican a qué acción: `-dns` con `read` o con `delete` no está especificado.
>
> El único requisito que la ayuda sí declara es de conexión: `-target` es «required for Kerberos authentication» y `-dc-host` «required for Kerberos authentication during certain operations». Si autenticas con `-k`, esos dos son los que te faltan cuando falla sin explicación.

> [!info]+ Fuentes
> Acciones, flags y sus descripciones citadas de la [referencia de comandos de Certipy](https://github.com/ly4k/Certipy/wiki/08-%E2%80%90-Command-Reference) (la página fija la ayuda de la v5.0.0; consultada el 2026-12-26). La ausencia de documentación sobre derechos necesarios está comprobada contra esa misma página.
