---
tags:
  - Active-Directory
  - Pentesting/Enumeracion
Descripción: "Las acciones de enumeración de nxc smb y nxc ldap, qué devuelve cada una y en qué orden pedirlas para no gastar ruido antes de tiempo"
Fecha de actualización: 2026-12-26
Nota previa: "[[00 - NetExec - qué es y la gramática de una invocación]]"
Nota siguiente: "[[02 - Spraying y volcado de credenciales con NetExec]]"
Area: "[[NetExec.base|NetExec]]"
---

Las acciones de enumeración de `nxc` son baratas y abundantes, y por eso se usan mal: se lanzan todas de golpe contra todo el rango. <mark style="background: #ADCCFFA6;">El orden importa porque el coste en ruido no es uniforme</mark> — preguntar al DC por la política de contraseñas es una consulta; preguntar a 500 hosts quién tiene sesión abierta son 500 autenticaciones.

# Sin credenciales

```shell-session
$ nxc smb 172.16.5.0/23
$ nxc smb 172.16.5.5 -u '' -p '' --shares
$ nxc smb 172.16.5.5 -u '' -p '' --rid-brute 4000
$ nxc smb 172.16.5.5 -u 'guest' -p '' --users
```

El primero no autentica: solo recoge el banner. De ahí salen el hostname, el dominio, la build y las dos banderas que importan (`signing`, `SMBv1`). <mark style="background: #FF5582A6;">`--rid-brute` es la joya cuando queda una sesión nula</mark>: recorre los RID del dominio y te devuelve los nombres de usuarios y grupos sin credencial ninguna, incluido el mapeo RID→nombre que delata quién es el `500` real.

# Con credenciales, contra el DC

Lo barato primero, y todo contra un único host:

```shell-session
$ nxc smb 172.16.5.5 -u forend -p 'Klmcargo2' --pass-pol
$ nxc ldap 172.16.5.5 -u forend -p 'Klmcargo2' --users
$ nxc ldap 172.16.5.5 -u forend -p 'Klmcargo2' --groups
$ nxc ldap 172.16.5.5 -u forend -p 'Klmcargo2' --trusted-for-delegation
$ nxc ldap 172.16.5.5 -u forend -p 'Klmcargo2' --kerberoasting kerb.txt
$ nxc ldap 172.16.5.5 -u forend -p 'Klmcargo2' --asreproast asrep.txt
```

`--pass-pol` va **siempre primero**: la longitud mínima, el umbral de bloqueo y la ventana de observación deciden si el spraying de la nota siguiente es viable o es una forma de bloquear 300 cuentas ([[25 - Enumerar políticas de contraseñas]]).

<mark style="background: #FFB8EBA6;">`--users` de `nxc ldap` devuelve además el campo `description` y la fecha del último cambio de contraseña</mark>. La descripción es, con una frecuencia que no deja de sorprender, donde alguien escribió la contraseña; y `pwdLastSet` te dice qué cuentas son antiguas, que es el criterio de selección para [[28 - Kerberoasting]].

`--kerberoasting` y `--asreproast` hacen el ataque completo en un flag —piden los tickets y escriben los hashes al fichero— así que **no son enumeración**, aunque se usen como tal. Úsalos cuando ya has decidido atacar, no en la primera pasada.

# Con credenciales, contra el parque

Aquí es donde se gasta el ruido. Cada línea es una autenticación contra cada host vivo:

```shell-session
$ nxc smb 172.16.5.0/23 -u forend -p 'Klmcargo2'
$ nxc smb 172.16.5.0/23 -u forend -p 'Klmcargo2' --shares
$ nxc smb 172.16.5.0/23 -u forend -p 'Klmcargo2' --loggedon-users
$ nxc smb 172.16.5.0/23 -u forend -p 'Klmcargo2' --sessions
```

| Acción | Qué responde | Por qué importa |
| --- | --- | --- |
| *(sin acción)* | Dónde valen las credenciales y dónde eres admin (`Pwn3d!`) | El mapa de tu alcance actual |
| `--shares` | Shares y tus permisos `READ`/`WRITE` sobre cada uno | Entrada a *credential hunting* y a escritura en SYSVOL |
| `--loggedon-users` | Quién tiene **sesión** en cada host | <mark style="background: #FFB86CA6;">Dónde hay credenciales privilegiadas en memoria</mark> |
| `--sessions` | Sesiones SMB establecidas | Complementa lo anterior desde otro ángulo |

<mark style="background: #8000E1A6;">`--loggedon-users` es la acción que convierte "tengo credenciales" en "sé a por dónde ir"</mark>: un Domain Admin con sesión abierta en un servidor donde eres admin local es la ruta más corta que existe ([[46 - Movimiento lateral]]).

> [!warning]+ Lo que deja un barrido autenticado
> Cada host vivo del rango registra un **`4624` de tipo 3** desde la misma IP de origen, en segundos. Es el patrón canónico de *lateral movement discovery* y un SIEM decente lo correla sin esfuerzo; `Microsoft Defender for Identity` tiene detección dedicada para el reconocimiento de red y de sesiones. <mark style="background: #FF5582A6;">Si el engagement es sigiloso, saca la lista de equipos por LDAP primero y prueba solo contra los que te interesan</mark>, en vez de barrer el `/23`. Telemetría en [[66 - Detección y evasión en AD]].

# El puente al grafo

Lo que `nxc` no hace es encadenar: te dice qué hay en cada host, no la ruta de tres saltos hasta DA. Eso es BloodHound ([[00 - BloodHound CE - qué es y arquitectura|BloodHound]]). El flujo normal es `nxc` para el inventario rápido y el `(Pwn3d!)`, SharpHound para el grafo, y vuelta a `nxc` para ejecutar lo que el grafo señale.

> [!info]+ Fuentes
> Acciones y su comportamiento citados de la [wiki oficial de NetExec](https://www.netexec.wiki/) (sección *SMB Protocol*), consultada el 2026-12-26.
