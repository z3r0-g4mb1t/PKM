---
tags:
  - Active-Directory
  - Pentesting/Post-Explotacion
  - Movimiento-Lateral
  - Tipo/Playbook
Descripción: "El procedimiento completo: elegir el método de ejecución por huella y no por costumbre, qué logon type deja tu credencial volcable, y diagnosticar el double hop en diez segundos"
Fecha de actualización: 2026-12-29
Nota previa: "[[50 - Configuraciones erróneas varias]]"
Nota siguiente: "[[51 - Abuso de GPO]]"
Area: "[[AD Escalada y movimiento.base|AD Escalada y movimiento]]"
---

Con credenciales válidas, la pregunta deja de ser «cómo entro» y pasa a ser «dónde ejecuto, cómo, y qué dejo detrás». Tres reglas que gobiernan este sub-tema:

1. <mark style="background: #ADCCFFA6;">**El método de ejecución se elige por huella, no por costumbre.**</mark> `psexec` funciona siempre y deja un `7045` y un fichero en disco; `dcomexec` hace lo mismo casi sin rastro. Usar el primero por inercia es regalar la detección.
2. <mark style="background: #FF5582A6;">**El logon type decide si tu credencial queda volcable en el host destino.**</mark> Un RDP deja tu contraseña en memoria de una máquina que no controlas. Un network logon, no.
3. **El double hop no es un fallo tuyo.** Es cómo funciona Kerberos, y se diagnostica con un `klist` en diez segundos en vez de con media hora de prueba y error.

# El flujo

```mermaid
flowchart TD
    A["1 · ¿Dónde puedo ejecutar?<br/>pertenencia a grupos locales"] --> B{"¿Qué necesitas?"}
    B -->|"solo leer/enumerar"| C["Network logon:<br/>no cachea credencial"]
    B -->|"ejecutar comandos"| D["2 · Elegir método por huella"]
    D -->|"sigilo"| E["dcomexec · wmiexec<br/>sin fichero, sin 7045"]
    D -->|"necesito SYSTEM"| F["smbexec · atexec<br/>(psexec solo si no hay otra)"]
    E --> G{"¿Falla el segundo salto?"}
    F --> G
    G -->|"Sí"| H["3 · klist:<br/>¿hay TGT o solo un TGS?"]
    H -->|"solo TGS"| I["Double hop confirmado<br/>→ 4 salidas por coste de OPSEC"]
    G -->|"No"| J["4 · Cosechar:<br/>LAPS · DPAPI · GPP · credenciales"]
    I --> J
    J --> K["5 · Reporte"]
    style D fill:#ffb86c
    style I fill:#ff5582,color:#fff
    style K fill:#8000e1,color:#fff
```

# Señales

## El toolbox, por huella

| Herramienta | Mecanismo | Corre como | Huella | Disco |
| - | - | - | - | - |
| `psexec.py` | sube binario a `ADMIN$` y crea servicio | `SYSTEM` | <mark style="background: #FF5582A6;">altísima</mark> (`7045` + fichero) | sí |
| `smbexec.py` | servicio que lanza cada comando por `cmd` | `SYSTEM` | alta (`7045`) | no |
| `wmiexec.py` | `Win32_Process.Create` | el **usuario** | media (`4688` de `wmiprvse`) | no |
| `atexec.py` | tarea programada (`TSCH`) | `SYSTEM` | media (`4698`) | no |
| `dcomexec.py` | objeto DCOM (MMC20, ShellWindows…) | el usuario | <mark style="background: #FFB86CA6;">baja-media</mark> | no |

## Dónde quedan tus credenciales

| Método | Logon type | ¿Cachea tu credencial en el host? |
| - | - | - |
| PsExec / WMI / WinRM / `net use` | `3` (network) | **No** — por eso son seguros para ti |
| RDP | `10` (RemoteInteractive) | <mark style="background: #FF5582A6;">Sí</mark>: tu credencial queda volcable en ese host |
| Tarea programada | `4` (batch) | sí, la de la tarea |
| Servicio | `5` (service) | sí, la del servicio |

## Diagnóstico rápido

| Lo que ves | Qué significa | A dónde va |
| - | - | - |
| `klist` en la sesión remota muestra un TGS para el host actual pero **ningún TGT** (`krbtgt/DOMINIO`) | <mark style="background: #FF5582A6;">double hop confirmado</mark> | las cuatro salidas, por coste → [[48 - El problema Double Hop de Kerberos\|48]] |
| `whoami /groups` no lista grupos que sí tienes | token filtrado por UAC remoto en un network logon | se parece al double hop y no lo es |
| `STATUS_LOGON_FAILURE` donde la credencial es buena | no es el logon: es el **tipo** de logon o el protocolo | prueba otro método de ejecución |
| El acceso funciona por WinRM y no por SMB (o al revés) | la pertenencia a grupos locales difiere por servicio | [[45 - Acceso privilegiado\|45]] |
| Un `7045` nuevo en el log tras tu ejecución | creaste un servicio | era `psexec` o `smbexec`: declara la huella |
| La cuenta destino está en `Protected Users` | sin NTLM, sin delegación, sin caché de credenciales | la mitad de las técnicas mueren ahí |
| Hay LAPS desplegado y puedes leer el atributo | <mark style="background: #FFB86CA6;">la contraseña de administrador local, en claro</mark> | [[47 - LAPS y DPAPI de dominio\|47]] |
| Tienes la clave de respaldo DPAPI del dominio | descifras los secretos de **cualquier** usuario | ídem |
| Un `Groups.xml` legible en SYSVOL | GPP: la clave de cifrado es pública | [[50 - Configuraciones erróneas varias\|50]] |

> [!danger]+ Sin control, no hay oráculo
> <mark style="background: #FF5582A6;">Antes de culpar a la credencial, mira el `klist`</mark>. La mitad de los «mis credenciales no funcionan» en AD son double hop, token filtrado o un protocolo que exige firma — ninguno es un problema de credencial, y los tres se diagnostican en una orden. El segundo control: comprueba la pertenencia a grupos locales **por servicio** antes de probar métodos; un mismo usuario puede tener WinRM y no SMB.

# 1 · Dónde puedes ejecutar

No es una propiedad del usuario, es de la **pertenencia a grupos locales en cada host**: administradores locales, `Remote Desktop Users`, `Remote Management Users`, y en MSSQL el mapeo de logins. El inventario, por protocolo, en [[45 - Acceso privilegiado|45]].

# 3 · Las cuatro salidas del double hop

Ordenadas por coste de OPSEC, no por comodidad — el detalle de cada una, con su huella, en [[48 - El problema Double Hop de Kerberos|48]]. <mark style="background: #8000E1A6;">La peor es la más obvia</mark>: volver a autenticarte en la sesión remota deja la credencial en ese host.

# 4 · Lo que se cosecha en cada salto

LAPS y la clave de respaldo DPAPI del dominio → [[47 - LAPS y DPAPI de dominio|47]]. Credenciales en GPP, en ficheros de configuración y en el historial → [[50 - Configuraciones erróneas varias|50]]. Y las vías que llevan de un usuario cualquiera a Domain Admin sin pasar por nada de esto → [[49 - Vulnerabilidades bleeding-edge|49]].

# 5 · Reporte

La **ruta**: desde qué identidad, a qué host, por qué protocolo y gracias a qué pertenencia. El método de ejecución usado **con su huella declarada** — es lo que permite al cliente comprobar si su detección funcionó. Y todo lo plantado (servicios, tareas, ficheros) retirado y verificado. Formato y severidad: `Red Team/Pentesting/11 - Documentación y reporting/06 - Cómo redactar un hallazgo.md`.

> [!warning]+ El equivalente impacket ↔ Beacon
> Si el engagement corre sobre un C2, el método cambia de nombre pero no de huella: el mapeo está en [[46 - Movimiento lateral|46]]. No asumas que ejecutar desde un Beacon es más silencioso — el `7045` lo deja el **mecanismo**, no la herramienta.

# Criterio de abandono

- Credencial válida y ninguna pertenencia a grupos locales en ningún host del inventario → no hay ejecución desde esa identidad. El siguiente movimiento es **otra credencial**, no otra herramienta.
- Todos los métodos fallan en un host concreto con la credencial confirmada → comprueba `Protected Users`, firma obligatoria y el tipo de logon antes de concluir. Casi siempre es uno de los tres.
- Double hop confirmado y las cuatro salidas tienen un coste de OPSEC que el engagement no admite → <mark style="background: #FFB8EBA6;">trabaja desde donde estás</mark>: enumera con el TGS que sí tienes en vez de forzar el segundo salto.
- LAPS desplegado y bien delegado (solo los administradores leen el atributo) → control efectivo, y se reporta como tal.
- Sin GPP, sin credenciales en SYSVOL, sin DPAPI accesible y sin vulnerabilidades bleeding-edge aplicables → el dominio está mantenido. Vuelve a ACLs y ADCS con las identidades nuevas que hayas conseguido.
- Tienes ejecución como `SYSTEM` en un DC → **para**. Eso es el final del camino: demuéstralo con lo mínimo y pasa a reportar.

> [!info]+ Notas que sostienen cada paso
> [[45 - Acceso privilegiado|45 · dónde puedes ejecutar]] · [[46 - Movimiento lateral|46 · el toolbox y su huella]] · [[47 - LAPS y DPAPI de dominio|47 · LAPS y DPAPI]] · [[48 - El problema Double Hop de Kerberos|48 · double hop]] · [[49 - Vulnerabilidades bleeding-edge|49 · bleeding-edge]] · [[50 - Configuraciones erróneas varias|50 · misconfiguraciones]]. El pivoting de red: `Red Team/Pentesting/08 - Pivoting y túneles/`. El playbook de área: `Red Team/Active Directory/15 - Playbook/80 - Playbook de un compromiso de AD.md`.
