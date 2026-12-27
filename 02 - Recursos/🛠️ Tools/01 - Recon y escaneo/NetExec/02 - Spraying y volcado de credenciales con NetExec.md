---
tags:
  - Active-Directory
  - Pentesting/Explotacion
Descripción: "Las dos trampas que bloquean cuentas en un spraying con nxc y los flags que las evitan, más el volcado de SAM, LSA y NTDS con sus requisitos reales"
Fecha de actualización: 2026-12-26
Nota previa: "[[01 - Enumeración con NetExec]]"
Nota siguiente: "[[03 - Ejecución y movimiento lateral con NetExec]]"
Area: "[[NetExec.base|NetExec]]"
---

Esta es la nota donde se bloquean cuentas. <mark style="background: #ADCCFFA6;">NetExec hace *spraying* con la misma sintaxis con la que valida una credencial, y esa comodidad es la trampa</mark>: dos comportamientos por defecto, los dos razonables por separado, se combinan para producir exactamente lo que no quieres.

# Las dos trampas

> [!danger]+ Trampa 1: `-u fichero -p fichero` prueba **todas** las combinaciones
> La documentación lo dice sin ambigüedad. Con `nxc smb <ip> -u user.txt -p password.txt`, «the result will be: user1 => password1, user1 => password2, user2 => password1, user2 => password2». <mark style="background: #FF5582A6;">Dos ficheros de 50 líneas son 2500 intentos de login</mark>, y con un umbral de bloqueo de 5 has bloqueado el dominio entero antes de levantar la vista.
> 
> La solución es **`--no-bruteforce`**, que empareja las líneas una a una: «no bruteforce possible with this one as 1 user = 1 password». Es decir, `user1 => password1`, `user2 => password2`. Es el modo correcto cuando tienes pares credencial-usuario (de un volcado, de una brecha) y no un diccionario.

> [!danger]+ Trampa 2: `nxc` **se para** en el primer acierto
> «By default nxc will exit after a successful login is found.» Para validar una credencial eso es lo deseable. Para un spraying es el fallo silencioso perfecto: <mark style="background: #FFB86CA6;">encuentras una cuenta válida, la herramienta termina, y te vas creyendo que solo había una</mark> cuando quizá había doce. El flag es **`--continue-on-success`**, descrito como «useful for spraying a single password against a large user list».
> 
> Un aviso de la propia documentación que ahorra un desconcierto: `--continue-on-success` «is incompatible with command execution». No lo combines con `-x`.

# El spraying correcto

```shell-session
# 1. Primero, SIEMPRE, la política de bloqueo
$ nxc smb 172.16.5.5 -u forend -p 'Klmcargo2' --pass-pol

# 2. Una contraseña contra muchos usuarios, sin parar en el primer acierto
$ nxc smb 172.16.5.5 -u valid_users.txt -p 'Welcome2026!' --continue-on-success

# 3. Pares usuario/credencial emparejados línea a línea, sin producto cartesiano
$ nxc smb 172.16.5.5 -u users.txt -H hashes.txt --no-bruteforce --continue-on-success
```

<mark style="background: #8000E1A6;">La forma segura es una contraseña contra muchos usuarios, nunca muchas contraseñas contra un usuario</mark>: el contador de bloqueo es por cuenta, así que N usuarios × 1 contraseña gasta un intento por cuenta. Entre rondas, espera la ventana de observación completa. La metodología y la aritmética del bloqueo están en [[27 - Password Spraying interno]].

Otro aviso de la documentación que se pasa por alto: «avoid range or a list of IPs when using the `--no-bruteforce` option». Con un rango, los intentos se multiplican por host.

# Volcar credenciales del host

Requiere ser **administrador local** del objetivo — el `(Pwn3d!)` de la nota 00 es el permiso de entrada:

```shell-session
$ nxc smb 172.16.5.25 -u administrator -H <hash> --local-auth --sam
$ nxc smb 172.16.5.25 -u administrator -H <hash> --local-auth --lsa
$ nxc smb 172.16.5.25 -u forend -p 'Klmcargo2' --sam --history
```

| Acción | Qué saca | Nota |
| --- | --- | --- |
| `--sam` | Hashes de las cuentas **locales** | `--history` añade el historial; `--sam secdump` usa el método antiguo |
| `--lsa` | Secretos de LSA: contraseñas de servicios, cuentas cacheadas, DPAPI | <mark style="background: #FFB8EBA6;">Suele dar más que `--sam`</mark> |
| `--ntds` | **Todo el dominio** desde un DC | Ver abajo |

La diferencia práctica entre los dos primeros: `--sam` te da credenciales de esa máquina; <mark style="background: #FFB86CA6;">`--lsa` te da credenciales de **otras** máquinas y de cuentas de servicio de dominio</mark>, porque ahí es donde viven las contraseñas con las que arrancan los servicios. Si solo vas a lanzar uno, lanza `--lsa`. El modelo completo de dónde vive cada secreto está en [[02 - Dónde viven las credenciales en Windows]].

# `--ntds`: DCSync por otro nombre

```shell-session
$ nxc smb 172.16.5.5 -u adunn -p 'Pwn3d!' --ntds
$ nxc smb 172.16.5.5 -u adunn -p 'Pwn3d!' --ntds --enabled
$ nxc smb 172.16.5.5 -u adunn -p 'Pwn3d!' --ntds --user Administrator
$ nxc smb 172.16.5.5 -u adunn -p 'Pwn3d!' --ntds vss
```

Dos métodos: `drsuapi` por defecto —que **es** [[33 - DCSync|DCSync]], con su misma telemetría— y `vss`, que crea una instantánea de volumen y copia el fichero. <mark style="background: #FF5582A6;">No son intercambiables desde el punto de vista del defensor</mark>: `drsuapi` dispara las detecciones de replicación anómala; `vss` deja rastro en el DC (creación de Shadow Copy, eventos de VSS) pero no parece replicación. Elegir uno u otro es una decisión de OPSEC, no de comodidad.

`--enabled` filtra las cuentas deshabilitadas, y `--user <cuenta>` extrae **una sola** — la versión quirúrgica, y la única que deberías usar si lo que quieres es `krbtgt`. NetExec también documenta que se puede «DCSYNC with the computer account of the DC», útil cuando lo que tienes es el hash de la máquina y no el de un usuario.

> [!warning]+ Volcar es la acción más vigilada del repertorio
> `--sam` y `--lsa` acceden al registro remoto y leventan los artefactos clásicos que todo EDR instrumenta; `--ntds` con `drsuapi` es DCSync y lo detecta MDI con alta fiabilidad. <mark style="background: #FFB8EBA6;">Ninguna de estas acciones es sigilosa y ninguna admite serlo</mark>: lo que se controla es el alcance (un host, una cuenta) y el momento. OPSEC de credential access en [[72 - OPSEC de credential access]].

> [!info]+ Fuentes
> Comportamiento de `-u`/`-p` con ficheros, `--no-bruteforce` y `--continue-on-success` citados literalmente de la [wiki oficial de NetExec](https://www.netexec.wiki/) (*Password Spraying*, *Using Credentials*); opciones de volcado de las páginas *Dump SAM*, *Dump LSA* y *Dump NTDS.dit*. Consultado el 2026-12-26.
