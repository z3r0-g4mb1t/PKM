---
tags:
  - C2/Sliver
  - Red-Team
  - Pentesting/Post-Explotacion
Descripción: "Cómo se instala Sliver, la relación servidor/cliente/daemon, dónde vive el estado, y cómo se da de alta un equipo de operadores en multiplayer"
Fecha de actualización: 2026-11-23
Nota previa: "[[00 - Qué es Sliver y por qué]]"
Nota siguiente: "[[02 - La consola de Sliver]]"
Area: "[[Sliver.base|Sliver]]"
---
---

# Instalación

En Linux, el *one-liner* oficial deja el servidor listo:

```shell-session
$ curl https://sliver.sh/install|sudo bash
```

Instala `sliver-server` y `sliver-client` y crea un servicio systemd **`sliver`**. <mark style="background: #FFB8EBA6;">El servicio no arranca solo al reiniciar</mark>: compruébalo y arráncalo a mano.

```shell-session
$ systemctl status sliver
$ sudo systemctl start sliver
```

La alternativa manual es descargar los binarios de release y ejecutarlos; no necesitan instalación. <mark style="background: #ADCCFFA6;">Bishop Fox recomienda encarecidamente correr el servidor en Linux (o macOS), no en Windows</mark> — algunas funciones son difíciles de levantar en un servidor Windows, aunque el cliente Windows contra un servidor Linux funciona sin problema.

**Dependencias que importan:**

- **`git`** es obligatorio para las *builds* ofuscadas (la ofuscación de símbolos se puede desactivar por-build con `generate --skip-symbols`).
- **MinGW** (`mingw-w64`) para generar formatos de Windows como shellcode, DLL o servicio.
- **Metasploit 6.2+** (opcional) si quieres las integraciones MSF; se recomiendan los instaladores *nightly*.
- <mark style="background: #FFB8EBA6;">8 GB+ de RAM</mark> para compilar implantes ofuscados: el ofuscador consume mucha memoria. En un VPS pequeño se usan *external builders* para descargar esa carga.

# La arquitectura

Sliver son dos binarios y tres roles:

| Pieza | Rol | Estado en disco |
| - | - | - |
| `sliver-server` | Servidor C2 + *team server* + compilador de implantes + consola local | `~/.sliver/` |
| `sliver-client` | Consola del operador remoto, conecta por mTLS | `~/.sliver-client/` |
| *builder* | Compila implantes (puede externalizarse del servidor) | — |

<mark style="background: #ADCCFFA6;">El `sliver-server` lo hace casi todo</mark>: escucha los *listeners* C2, guarda la base de datos, genera los implantes y, si lo ejecutas de forma interactiva, te da directamente una consola de operador. El estado vive bajo **`~/.sliver/`**: certificados, configuraciones (`configs/`), la base de datos y los implantes generados. Por defecto usa **SQLite** embebida; para despliegues grandes o multi-operador se puede apuntar a MySQL/PostgreSQL vía el `configs/database.json`.

El `sliver-client` es solo la interfaz: no tiene lógica de C2, se conecta al servidor con un fichero de configuración de operador (`.cfg`) que lleva su certificado mTLS.

# Modo daemon

Para un equipo, el servidor no se opera interactivamente sino como *daemon*, que es lo que hace el servicio systemd. A mano:

```shell-session
$ sliver-server daemon
```

Escucha conexiones de operadores según `~/.sliver/configs/server.json` (host y puerto del *listener* de multiplayer). A partir de ahí, los operadores (incluido tú) se conectan con `sliver-client`.

# Multiplayer — dar de alta operadores

El flujo para que un equipo comparta el servidor:

```shell-session
# En la consola del servidor: habilitar el listener de operadores
sliver > multiplayer

# Generar la config de un operador (crea alice_<host>.cfg con su cert mTLS)
sliver > new-operator --name alice --lhost c2.example.com --save ./

# Ver quién está conectado / revocar a alguien
sliver > operators
sliver > kick-operator --name alice
```

El operador recibe su `.cfg`, lo importa y conecta:

```shell-session
$ sliver-client import alice_c2.example.com.cfg
$ sliver-client
```

<mark style="background: #8000E1A6;">`kick-operator` revoca el certificado mTLS del operador</mark>, no solo lo desconecta: no podrá volver a entrar con esa config. Delta de versión: desde la **v1.7.6 el WireGuard de multiplayer es opt-in**, no viene activado por defecto.

> [!warning]+ OPSEC del propio servidor
> El servidor concentra todo: certificados de implantes, base de datos, perfiles. <mark style="background: #FF5582A6;">Si cae el servidor, cae la operación entera y el cliente tiene tu infraestructura</mark>. En un engagement real nunca expones el servidor directo a Internet: va detrás de **redirectores** (ver [[06 - Redirectores HTTP y DNS]]), el puerto de operadores se firewallea a las IPs del equipo, y el host se trata como el activo más sensible. El diseño por capas está en [[05 - Diseño de infraestructura por capas]].

Una vez dentro, lo siguiente es manejarse en la consola: [[02 - La consola de Sliver]].

> [!info]+ Fuentes
> [Sliver Docs — Getting Started](https://sliver.sh/docs?name=Getting+Started) (one-liner, servicio systemd, dependencias, requisitos); flujo multiplayer y `--skip-symbols` verificados contra `sliver-server` y la ayuda de `generate`. Delta WireGuard-multiplayer opt-in: [release notes v1.7.6](https://github.com/BishopFox/sliver/releases). Consultadas 2026-11-23.
