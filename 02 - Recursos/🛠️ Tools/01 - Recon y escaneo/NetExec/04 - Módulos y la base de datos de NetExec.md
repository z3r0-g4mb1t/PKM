---
tags:
  - Active-Directory
  - Pentesting/Post-Explotacion
  - Tipo/Arsenal
Descripción: "Los módulos de nxc que de verdad se usan, cómo se descubren sus opciones, y nxcdb como inventario consultable del engagement"
Fecha de actualización: 2026-12-26
Nota previa: "[[03 - Ejecución y movimiento lateral con NetExec]]"
Nota siguiente: ""
Area: "[[NetExec.base|NetExec]]"
---

Los flags de NetExec cubren lo común; <mark style="background: #ADCCFFA6;">los módulos son donde vive lo específico</mark>, y son la razón por la que `nxc` sustituye a media docena de herramientas sueltas.

# La mecánica, que son tres comandos

```shell-session
$ nxc smb -L                                  # listar módulos del protocolo
$ nxc smb -M lsassy --options                 # ver las opciones de un módulo
$ nxc smb 172.16.5.25 -u forend -p 'Klmcargo2' -M lsassy
$ nxc ldap 172.16.5.5 -u forend -p 'Klmcargo2' -M daclread -o TARGET_DN="DC=inlanefreight,DC=local" ACTION=read
```

Tres reglas que resuelven el 90% de los tropiezos:

1. **Los módulos son por protocolo.** `nxc smb -L` y `nxc ldap -L` dan listas distintas. Buscar un módulo LDAP bajo `smb` es el error más común.
2. **`--options` antes de usar nada.** La documentación lo plantea así: `nxc <protocolo> -M <módulo> --options` te dice qué espera. <mark style="background: #FFB8EBA6;">Adivinar el nombre de una opción por su significado es cómo se pierde media hora</mark>.
3. **Las opciones van en `-o CLAVE=valor`**, «all options are specified in the form of KEY=value (msfvenom style)», y varias se encadenan separadas por espacios.

Se pueden apilar módulos en una invocación: `-M spooler -M iis -M winscp`.

# Los que de verdad se usan

| Módulo | Protocolo | Para qué, en concreto |
| --- | --- | --- |
| `lsassy` | `smb` | Extrae credenciales de LSASS **en remoto**, sin volcar el fichero a disco |
| `daclread` | `ldap` | Lee la DACL de un objeto — con qué comprobar los GUID de [[33 - DCSync\|DCSync]] |
| `laps` | `ldap` | Recupera las contraseñas LAPS que tu usuario pueda leer |
| `maq` | `ldap` | Lee `ms-DS-MachineAccountQuota`, el habilitador de [[37 - Delegación basada en recursos (RBCD)\|RBCD]] |
| `pre2k` | `ldap` | Cuentas de equipo *pre-Windows 2000*, cuya contraseña **es** el nombre en minúsculas |
| `spooler` | `smb` | Comprueba si el servicio Print Spooler está vivo → [[22 - Coerción de autenticación\|coerción]] |
| `gpp_password` | `smb` | Busca `cpassword` en los XML de GPP de SYSVOL |
| `ntdsutil` | `smb` | Volcado de NTDS por otra vía distinta a `--ntds` |

<mark style="background: #FF5582A6;">`pre2k` y `gpp_password` son *quick wins* puros</mark>: cuestan una consulta, no requieren privilegios más allá de un usuario de dominio y, cuando aciertan, dan credenciales directamente. Lánzalos en la primera pasada con credenciales, antes que nada caro.

`maq` merece su propia frase: el valor de `ms-DS-MachineAccountQuota` decide si puedes crear una cuenta de equipo, y de eso depende la ruta de RBCD entera. Es una lectura de un atributo que condiciona una rama completa del ataque.

> [!important]+ Un módulo no es inofensivo por ser un módulo
> `lsassy` toca LSASS en remoto: es *credential access* con todo lo que arrastra ([[10 - Enumeración de controles de seguridad]] para saber si PPL o Credential Guard lo van a bloquear primero). <mark style="background: #8000E1A6;">La comodidad de `-M` oculta que detrás hay la misma técnica que ejecutarías a mano</mark>, con la misma telemetría. Lee qué hace el módulo antes de lanzarlo contra un rango.

# `nxcdb`: el inventario del engagement

Todo lo que `nxc` descubre —hosts, credenciales válidas, shares, dónde eres admin— se guarda en una base de datos por *workspace*: «all workspaces and their relative databases are stored in `~/.nxc/workspaces`», consultable con el comando `nxcdb`.

```shell-session
$ nxcdb
nxcdb (default)(smb) > workspace create ilfreight
nxcdb (ilfreight)(smb) > hosts
nxcdb (ilfreight)(smb) > creds
```

<mark style="background: #FFB86CA6;">Esto es lo que diferencia un engagement documentado de un montón de capturas de terminal</mark>: al escribir el report, `creds` te da la lista de credenciales con dónde funcionaron y `hosts` el inventario con los `(Pwn3d!)` marcados. Crear un workspace por cliente al empezar evita mezclar datos de dos engagements, que además de incómodo es un problema de confidencialidad.

> [!warning]+ Esa base de datos contiene credenciales en claro
> `~/.nxc/workspaces` guarda contraseñas y hashes del cliente, sin cifrar. Entra en el alcance de la custodia de evidencias: va en el mismo contenedor cifrado que el resto del material del engagement y se destruye al cerrarlo. Lo mismo aplica a los ficheros de `--ntds`. Criterios en [[02 - Evidencias, capturas y redacción|custodia de evidencias]].

> [!info]+ Fuentes
> Sintaxis de módulos (`-L`, `-M`, `--options`, `-o KEY=value`) y ruta de los workspaces citadas de la [wiki oficial de NetExec](https://www.netexec.wiki/), páginas *Using Modules* y *Database General Usage*, consultada el 2026-12-26. La lista de módulos de alto valor es selección propia a partir del catálogo de `nxc <protocolo> -L`.
