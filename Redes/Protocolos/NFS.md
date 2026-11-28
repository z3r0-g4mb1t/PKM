---
tags:
  - Redes
  - Protocolos
  - Linux
Descripción: "NFS de 0: sistema de ficheros en red de Unix sobre ONC RPC, el modelo de confianza AUTH_SYS de NFSv3 y las opciones de /etc/exports que lo convierten en vía a root"
Fecha de actualización: 2026-11-28
Area: "[[Protocolos de red.base|Protocolos de red]]"
---
---

<mark style="background: #ADCCFFA6;">`NFS` (*Network File System*, Sun Microsystems, 1984) permite a un cliente montar un sistema de ficheros remoto y usarlo **como si fuera local**</mark>: el directorio exportado aparece dentro del árbol del cliente y las operaciones de fichero viajan por la red de forma transparente. Cumple la misma función que [[📂🔗 SMB]] pero es el estándar del mundo **Unix/Linux**, con un protocolo totalmente distinto — un cliente NFS no habla con un servidor SMB ni al revés.

# Sobre qué se construye: ONC RPC y el portmapper

Esto es lo que hay que entender de 0, porque explica por qué NFS "nunca va solo". NFS no es un protocolo monolítico: es un conjunto de servicios que se invocan por **ONC RPC** (*Open Network Computing Remote Procedure Call*, antes "Sun RPC"), con los datos serializados en **XDR** (*External Data Representation*). En NFSv2/v3 esos servicios corren en puertos dinámicos, y hace falta un "directorio" que diga en qué puerto está cada uno:

- **`TCP/UDP 111`** — `portmapper` / `rpcbind`: el directorio RPC. Le preguntas "¿dónde está `mountd`?" y te da el puerto.
- **`TCP/UDP 2049`** — `nfsd`: el servicio NFS propiamente dicho.
- **`mountd`** — gestiona las peticiones de montaje (responde a `showmount`).
- **`statd` (NSM)** y **`lockd` (NLM)** — notificación de estado y bloqueo de ficheros, en puertos dinámicos.

<mark style="background: #FFB8EBA6;">Enumerar el `111` con `rpcinfo` revela el mapa RPC completo del host</mark>, no sólo NFS (también NIS, `ypbind`, etc.).

# Versiones y su modelo de confianza

| Versión | Transporte | Modelo de autenticación |
| - | - | - |
| **NFSv2** ([RFC 1094](https://datatracker.ietf.org/doc/html/rfc1094)) | UDP (límite 2 GB/fichero) | `AUTH_SYS` |
| **NFSv3** ([RFC 1813](https://datatracker.ietf.org/doc/html/rfc1813)) | TCP/UDP, ficheros grandes | <mark style="background: #FF5582A6;">`AUTH_SYS`: confía en el **equipo cliente**, no en el usuario</mark> |
| **NFSv4** ([RFC 7530](https://datatracker.ietf.org/doc/html/rfc7530)/[8881](https://datatracker.ietf.org/doc/html/rfc8881)) | TCP, **puerto único 2049** | Soporta `RPCSEC_GSS`/**Kerberos**; *stateful*; ACLs |

## AUTH_SYS: la "autenticación" que no autentica

El talón de Aquiles de NFSv2/v3. <mark style="background: #ADCCFFA6;">Con `AUTH_SYS`, la "autenticación" consiste en que el cliente **declara** su `UID` y `GID` en la cabecera RPC</mark>, y el servidor se lo cree sin verificar nada. No hay contraseña ni reto: el control de acceso se reduce a los permisos Unix del fichero comparados contra el UID que *dice* tener el cliente. Como el `root` de tu propia máquina puede ponerse el UID que quiera, <mark style="background: #FFB86CA6;">controlar tu cliente = presentarte con la identidad que necesites</mark>. Ese es el fallo estructural que se explota en [[06 - NFS|Footprinting de NFS]].

NFSv4 arregla esto de raíz cuando se despliega con `sec=krb5` (autenticación Kerberos real), elimina el portmapper/mountd/lockd (todo integrado en el 2049, *firewall-friendly*), es *stateful* y usa un *pseudo-filesystem* raíz. Pero **mucho v4 en producción sigue desplegado con `sec=sys`** — es decir, con la misma debilidad de v3.

# Exports y sus opciones peligrosas

Los recursos se definen en **`/etc/exports`** del servidor:

```text
/srv/share  10.0.0.0/24(rw,no_root_squash,no_subtree_check)
```

Las opciones son el origen de casi todo *finding*:

| Opción | Efecto | Riesgo |
| - | - | - |
| `root_squash` (defecto) | Mapea el `root` del cliente a `nobody`/`anonuid` | Protege |
| **`no_root_squash`** | <mark style="background: #8000E1A6;">el `root` del cliente **es** `root` en el export</mark> | **Grave**: plantar un SUID root → escalada |
| `all_squash` | Mapea **todos** los usuarios a anónimo | Depende; con `rw` permite escribir como `anon` |
| `anonuid`/`anongid` | A qué UID/GID mapea el anónimo | Si es un UID con valor, escribes como él |
| `insecure` | Acepta clientes desde puertos >1024 | Permite montar sin privilegios en el cliente |
| `rw` sin acotar red | Escritura desde cualquier IP | Amplía la superficie |

# Relevancia ofensiva

Un export mal configurado da lectura (o escritura) de ficheros de servidores Unix, y <mark style="background: #FF5582A6;">`no_root_squash` es una vía directa a `root`</mark>. La enumeración (`rpcinfo`, `showmount`, `mount`) y la explotación (UID spoofing, abuso de `no_root_squash`, `nfsshell`) se tratan en [[06 - NFS|Footprinting de NFS]].

> [!info]+ Fuentes
> - [RFC 1813](https://datatracker.ietf.org/doc/html/rfc1813) (NFSv3), [RFC 7530](https://datatracker.ietf.org/doc/html/rfc7530)/[8881](https://datatracker.ietf.org/doc/html/rfc8881) (NFSv4), [RFC 5531](https://datatracker.ietf.org/doc/html/rfc5531) (ONC RPC).
> - `man 5 exports` para la semántica exacta de las opciones de squash.
