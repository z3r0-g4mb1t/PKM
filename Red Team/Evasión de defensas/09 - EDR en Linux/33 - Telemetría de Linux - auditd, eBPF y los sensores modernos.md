---
tags:
  - Evasion
  - Linux
  - EDR
Descripción: "Dónde mira un EDR en Linux: del audit subsystem clásico a eBPF, qué puntos de enganche existen y cómo averiguar quién te observa en un host o un contenedor"
Fecha de actualización: 2026-12-26
Nota previa: "[[32 - Tamper protection y el fin del kill del agente]]"
Nota siguiente: "[[34 - Evasión de sensores eBPF y rootkits de observabilidad]]"
Area: "[[EDR en Linux.base|EDR en Linux]]"
---

El área ha sido hasta aquí 100 % Windows, y eso refleja dónde ha estado históricamente el EDR. Ya no: <mark style="background: #ADCCFFA6;">la carga de trabajo que importa —servidores, contenedores, nodos de Kubernetes, funciones cloud— es Linux, y la detección en Linux ha madurado muy rápido alrededor de **eBPF**</mark>. Un operador que domina la evasión en Windows y aterriza en un nodo de Kubernetes con Tetragon sin saber qué es un *tracepoint* está trabajando a ciegas.

Esta nota es el equivalente de [[01 - Mapa de telemetría de Windows|la nota 01]] para Linux: el mapa de quién recoge qué.

# Las cuatro generaciones de sensor

| Generación | Mecanismo | Estado en 2026 |
| --- | --- | --- |
| **Audit subsystem** (`auditd`) | Reglas en el kernel sobre syscalls, ficheros y usuarios | Vivo y omnipresente por cumplimiento normativo; caro y con pérdida de eventos |
| **Módulos de kernel** (LKM) | Driver propio del vendor | En retirada: se rompe en cada actualización de kernel |
| **eBPF** | Bytecode verificado, cargado en el kernel y enganchado a eventos | <mark style="background: #FFB86CA6;">El estándar actual</mark>: Falco, Tetragon, Tracee, Elastic Defend, Falcon, Sysdig |
| **BPF-LSM** | Programas eBPF enganchados a los *hooks* de seguridad del kernel | La frontera: permite **bloquear**, no solo observar |

## El audit subsystem, en corto

Reglas declarativas que el kernel evalúa y envía a `auditd`:

```shell-session
$ sudo auditctl -l                     # reglas activas
-a always,exit -F arch=b64 -S execve -k exec_monitor
$ ls /etc/audit/rules.d/               # reglas persistentes
$ sudo ausearch -k exec_monitor -ts recent
```

Es el sensor que encontrarás en cualquier servidor con CIS benchmark aplicado. Dos propiedades que te interesan: <mark style="background: #FFB8EBA6;">genera **muchísimo** volumen y pierde eventos bajo carga</mark> (el contador `lost` de `auditctl -s` lo confirma), y sus reglas son explícitas — si la regla nombra `execve` y tú usas `execveat`, no hay evento. Es un bypass lógico de manual.

# eBPF: cómo funciona el sensor moderno

```mermaid
flowchart LR
  AG["Agente en userland<br/>(falco, tetragon, elastic-agent)"] -->|bpf| VER["Verificador del kernel"]
  VER --> PROG["Programa eBPF cargado"]
  PROG -.->|enganche| TP["tracepoint / kprobe /<br/>fentry / LSM hook"]
  TP --> EV["Eventos del sistema"]
  PROG --> MAP[("BPF maps<br/>config, filtros, estado")]
  PROG --> RB[("ring buffer")]
  RB --> AG
  classDef edr fill:#FF5582A6,stroke:#333;
  class PROG,AG edr
```

Las cuatro piezas que hay que entender:

1. **El programa** es bytecode que pasa por un **verificador** del kernel (garantiza terminación y acceso seguro a memoria) antes de ejecutarse, normalmente compilado JIT. No puede colgar el kernel como un LKM mal escrito.
2. **El punto de enganche** determina qué ve y lo estable que es:
   - **`tracepoint`** — puntos estáticos definidos por el kernel (`sched_process_exec`, `sys_enter_openat`). ABI estable, es lo que usa el código de producción.
   - **`kprobe` / `kretprobe`** — enganche dinámico a cualquier función del kernel. Potentísimo y **frágil**: los nombres de función cambian entre versiones.
   - **`fentry` / `fexit`** — más rápidos que kprobe, requieren **BTF** (información de tipos del kernel) y CO-RE.
   - **`LSM hook`** vía BPF-LSM — se engancha a las decisiones de seguridad del kernel y puede **denegar**.
   - **`uprobe`** — funciones de userland (p. ej. `SSL_write` de OpenSSL, para ver TLS en claro).
3. **Los *maps*** son la memoria compartida entre el programa y el agente: configuración, filtros, listas de PIDs, estado. <mark style="background: #FF5582A6;">Son la superficie de ataque del sensor, y la nota siguiente se ocupa de ello</mark>.
4. **El *ring buffer*** transporta los eventos a userland. Si se llena, se pierden eventos.

# Qué telemetría genera tu operación

| Evento del kernel | Qué captura | Qué delata |
| --- | --- | --- |
| `sched_process_exec` / `execve` | Ejecución con `argv` y `envp` | Todo comando que lances |
| `openat` / `openat2` | Apertura de ficheros | Lectura de `/etc/shadow`, escritura de payloads |
| `connect` / `accept` / socket | Conexiones con proceso y usuario | C2, escaneo, pivoting |
| `ptrace` | Depuración e inyección entre procesos | Inyección de código en Linux |
| `bpf()` | <mark style="background: #8000E1A6;">Carga de programas eBPF — incluido el tuyo</mark> | Rootkits de eBPF |
| `init_module` / `finit_module` | Carga de módulos de kernel | Rootkits LKM |
| `memfd_create` + `execveat` | Ejecución sin fichero en disco | Payload *fileless* en Linux |
| `setuid` / `capset` / cambios de credenciales | Escalada | Escalada local |
| `mount`, `unshare`, `setns` | Manipulación de *namespaces* | Escape de contenedor |

> [!important]+ Los dos eventos que más miran en 2026
> `execve` con `argv` completo y `memfd_create`. El primero porque en Linux casi todo se hace lanzando binarios (la ejecución *in-process* del tradecraft de Windows apenas tiene equivalente cómodo), y el segundo porque <mark style="background: #FFB86CA6;">`memfd_create` + `execveat` es la ejecución sin fichero canónica de Linux</mark> y no tiene uso legítimo frecuente. Si tu técnica pasa por cualquiera de los dos, asume que se ve.

# Quién te observa: el inventario

El equivalente del [[04 - Enumerar las defensas del objetivo|inventario de Windows]], adaptado:

```shell-session
# 1 · Agentes en ejecución
$ ps -eo comm,args | grep -Ei 'falco|tetragon|tracee|elastic-(agent|endpoint)|falcon|sysdig|wazuh|auditd'
$ systemctl list-units --type=service --state=running | grep -Ei 'falco|tetragon|sensor|agent'

# 2 · Programas eBPF cargados (requiere root o CAP_BPF)
$ sudo bpftool prog list
$ sudo bpftool map list
$ sudo bpftool perf list                 # a qué están enganchados
$ ls /sys/fs/bpf                         # programas pinneados

# 3 · Audit subsystem
$ sudo auditctl -l ; sudo auditctl -s    # reglas y contador de eventos perdidos

# 4 · Módulos de kernel de terceros
$ lsmod | head -30 ; cat /proc/sys/kernel/tainted

# 5 · Interposición en userland
$ cat /etc/ld.so.preload 2>/dev/null ; env | grep -i LD_

# 6 · ¿Hay BTF? (condiciona qué puede usar el agente y qué puedes usar tú)
$ ls -l /sys/kernel/btf/vmlinux
```

<mark style="background: #ADCCFFA6;">`bpftool prog list` es el `fltmc filters` de Linux</mark>: te dice exactamente cuántos programas hay, de qué tipo (`tracepoint`, `kprobe`, `lsm`…) y desde qué proceso se cargaron. Un host con veinte programas `tracepoint` y tres `lsm` está mucho mejor instrumentado que uno con solo `auditd`.

# Por qué la visibilidad en Linux sigue siendo más débil

Y conviene saberlo, porque define dónde está tu margen:

- **Fragmentación de kernel.** Un agente que usa `kprobe` sobre una función renombrada en el kernel del cliente simplemente no engancha. El soporte CO-RE/BTF mitiga esto, pero los kernels antiguos de distribuciones *enterprise* y los nodos gestionados por el proveedor cloud siguen siendo un mosaico.
- **Contenedores y *namespaces*.** Muchas reglas se escriben pensando en PIDs y rutas del host; un proceso en su propio *PID namespace* y su propio *mount namespace* puede caer fuera del filtro aunque el evento se capture.
- **Configuración por defecto permisiva.** Falco y Tetragon vienen con reglas de ejemplo que hay que adaptar; muchos despliegues se quedan con el conjunto básico.
- **Enforcement mal configurado.** Tetragon puede *bloquear*, pero su aplicación depende de opciones de compilación del kernel: <mark style="background: #FF5582A6;">en el kernel equivocado, la política de bloqueo **no hace nada y no avisa**</mark>. Comprobarlo es un hallazgo de informe por sí solo.
- **El propio agente amplía la superficie.** Un agente que carga programas eBPF privilegiados es un componente más que comprometer, y se han documentado escaladas desde herramientas de observabilidad en contenedores aprovechando fallos del verificador.

La evasión concreta de estos sensores, y el ecosistema de rootkits que los ataca, va en [[34 - Evasión de sensores eBPF y rootkits de observabilidad|la nota siguiente]]. El lado defensivo y el detalle de cada herramienta, en [[27 - Telemetría y detección en Linux]].

Fuentes: [eBPF.io — *What is eBPF?*](https://ebpf.io/what-is-ebpf/) · [Kernel docs — *BPF program types y attachment*](https://docs.kernel.org/bpf/) · [Kernel docs — *The Linux audit framework*](https://github.com/linux-audit/audit-documentation/wiki) · [Falco — *Rules y drivers*](https://falco.org/docs/) · [Cilium — *Tetragon documentation*](https://tetragon.io/docs/) · [Aqua — *Tracee*](https://aquasecurity.github.io/tracee/) · [Elastic — *Elastic Defend on Linux*](https://www.elastic.co/guide/en/security/current/install-endpoint.html) · [`bpftool` manual](https://man7.org/linux/man-pages/man8/bpftool.8.html) · [systemshardening.com — *eBPF verifier bugs: privilege escalation from container observability tools*](https://www.systemshardening.com/articles/observability/ebpf-verifier-privilege-escalation/).
