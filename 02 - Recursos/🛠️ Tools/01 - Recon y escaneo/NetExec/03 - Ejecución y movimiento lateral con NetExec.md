---
tags:
  - Active-Directory
  - Pentesting/Post-Explotacion
Descripción: "Ejecutar comandos con nxc: los tres métodos de ejecución, por qué el failover automático es una firma de detección y qué protocolo elegir para moverse"
Fecha de actualización: 2026-12-26
Nota previa: "[[02 - Spraying y volcado de credenciales con NetExec]]"
Nota siguiente: "[[04 - Módulos y la base de datos de NetExec]]"
Area: "[[NetExec.base|NetExec]]"
---

Con un `(Pwn3d!)` en la mano, `nxc` ejecuta. <mark style="background: #ADCCFFA6;">«Executing commands on a windows system requires Administrator credentials»</mark> — no hay atajo: sin admin local no hay `-x`.

```shell-session
$ nxc smb 172.16.5.25 -u administrator -H <hash> --local-auth -x 'whoami /all'
$ nxc smb 172.16.5.25 -u forend -p 'Klmcargo2' -X '$PSVersionTable'
```

`-x` pasa el comando a `cmd`; `-X`, a PowerShell. La diferencia no es cosmética: <mark style="background: #FFB8EBA6;">`-X` levanta PowerShell, con todo lo que eso implica en telemetría</mark> — AMSI inspecciona el contenido y el *Script Block Logging* escribe un `4104` por cada bloque. Si el comando se puede expresar en `cmd`, `-x` deja menos escrito.

# Los tres métodos, y el failover que te delata

NetExec documenta tres métodos de ejecución y un comportamiento por defecto que conviene conocer antes de que te lo explique un analista:

| Método | Cómo ejecuta | Rastro característico |
| --- | --- | --- |
| `wmiexec` | Vía WMI | Proceso hijo de `WmiPrvSE.exe` |
| `atexec` | Programando una tarea | Creación/borrado de tarea programada (`4698`/`4699`) |
| `smbexec` | Creando y arrancando un servicio | Creación de servicio (`7045`), el más clásico y el más vigilado |

> [!danger]+ El failover automático dispara los tres
> «By default nxc will fail over to a different execution method if one fails. It attempts to execute commands in the following order: 1. wmiexec 2. atexec 3. smbexec.» Es cómodo y es un problema: <mark style="background: #FF5582A6;">si `wmiexec` lo bloquea el EDR, `nxc` prueba tarea programada y luego creación de servicio, dejando las tres firmas seguidas en el mismo host en segundos</mark>. Para un defensor, «intento de ejecución remota por tres técnicas distintas en diez segundos» es una señal mucho más fuerte que cualquiera de las tres por separado.
> 
> Fíjalo con `--exec-method` cuando el objetivo esté monitorizado:
> 
> ```shell-session
> $ nxc smb 172.16.5.25 -u administrator -H <hash> --exec-method wmiexec -x 'hostname'
> ```

# Mover ficheros

```shell-session
$ nxc smb 172.16.5.25 -u forend -p 'Klmcargo2' --put-file ./loader.exe \\Windows\\Temp\\loader.exe
$ nxc smb 172.16.5.25 -u forend -p 'Klmcargo2' --get-file \\Windows\\Temp\\out.txt ./out.txt
```

Útil y detectable a partes iguales: escribir un ejecutable en `C:\Windows\Temp` por SMB es de los patrones más instrumentados que existen. Para *tooling* real, el camino es la ejecución en memoria desde un C2 ([[07 - Operar AD desde un C2]]), no `--put-file`.

# Qué protocolo elegir para moverse

El mismo comando cambia de perfil según el protocolo, y esa elección es la decisión de OPSEC real:

```shell-session
$ nxc winrm 172.16.5.25 -u forend -p 'Klmcargo2' -x 'whoami'
$ nxc mssql 172.16.5.150 -u sa -p 'Password1' --local-auth -x 'whoami'
$ nxc rdp 172.16.5.0/23 -u forend -p 'Klmcargo2'
```

| Protocolo | Cuándo es la mejor opción |
| --- | --- |
| `smb` | Por defecto; el más universal y el más vigilado |
| `winrm` | <mark style="background: #8000E1A6;">Cuando 5985 está abierto: es administración legítima y se mezcla mucho mejor con el tráfico normal</mark> |
| `mssql` | Si hay un SQL Server: `xp_cmdshell` ejecuta como la cuenta de servicio ([[53 - MSSQL en Active Directory]]) |
| `rdp` | Para comprobar **dónde** tienes RDP sin abrir una sesión gráfica |

El `nxc rdp <rango>` sin acción merece una mención aparte: te dice en qué hosts tus credenciales tienen acceso RDP, que es la vía de movimiento lateral que menos se parece a un ataque porque es exactamente lo que hace un administrador.

> [!warning]+ Antes de ejecutar, piensa en el perfil del host
> Ejecutar en el host donde el grafo dice que hay una sesión de DA es la jugada correcta; hacerlo sobre veinte hosts «por si acaso» es cómo se termina un engagement antes de tiempo. <mark style="background: #FFB86CA6;">`-x` contra un rango es veinte creaciones de proceso remoto, veinte oportunidades de que un EDR hable</mark>. Movimiento lateral con criterio en [[46 - Movimiento lateral]]; su OPSEC, en [[73 - Movimiento lateral, ejecución y deception]].

> [!info]+ Fuentes
> Requisito de administrador, métodos de ejecución y orden de *failover* citados literalmente de la [wiki oficial de NetExec](https://www.netexec.wiki/), página *Execute Remote Command*, consultada el 2026-12-26. El método `mmcexec`, que aparece en material de terceros, **no** figura en la documentación oficial a esa fecha.
