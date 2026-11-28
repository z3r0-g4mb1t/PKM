---
tags:
  - Active-Directory
  - Pentesting/Enumeracion
Descripción: "Recolectar datos para BloodHound con SharpHound (Windows) y bloodhound-ce-python/nxc (Linux): métodos de colección, OPSEC y colección sigilosa"
Fecha de actualización: 2026-11-23
Nota previa: "[[00 - BloodHound CE - qué es y arquitectura]]"
Nota siguiente: "[[02 - Análisis, aristas y Cypher]]"
Area: "[[BloodHound.base|BloodHound]]"
---
---

La colección es la mitad ruidosa de BloodHound: consulta LDAP a lo ancho y, según el método, **toca los hosts** para mapear sesiones. <mark style="background: #FFB86CA6;">Qué recoges decide cuánto rastro dejas</mark>, así que elige el método por objetivo, no `All` por defecto.

# Métodos de colección (`-c` / `--collectionmethods`)

| Método | Qué recoge | Toca hosts | Ruido |
| --- | --- | --- | --- |
| `DCOnly` | ACLs, grupos, trusts, GPOs, delegaciones, plantillas ADCS | **No** (solo el DC vía LDAP) | bajo |
| `Session` / `LoggedOn` | sesiones de usuario en los hosts | **Sí** (SMB/RPC a cada host) | alto |
| `LocalAdmin` / `RDP` / `DCOM` | pertenencias a grupos locales | Sí | alto |
| `All` | todo lo anterior | Sí | muy alto |

<mark style="background: #ADCCFFA6;">`DCOnly` saca todo el grafo de ACLs/delegación/ADCS/trusts sin tocar un solo host miembro</mark> — es lo primero y lo más seguro. `Session`/`LoggedOn` es lo que revela **dónde está logueado un Domain Admin** (el dato que buscas para el movimiento lateral), pero exige hablar con cada host y es lo que dispara las alarmas.

# Desde Windows — SharpHound

```powershell
.\SharpHound.exe -c DCOnly
.\SharpHound.exe -c All --domain inlanefreight.local --zipfilename ilf
```

Desde un **Beacon** de C2, en memoria: `execute-assembly SharpHound.exe -c DCOnly` (ver [[05 - Operar AD desde un C2]]).

# Desde Linux — sin .NET

```shell-session
$ bloodhound-ce-python -c All -d inlanefreight.local -u forend -p Klmcargo2 -ns 172.16.5.5 --zip
$ nxc ldap 172.16.5.5 -u forend -p Klmcargo2 --bloodhound -c All --dns-server 172.16.5.5
```

Emparéjalo con la plataforma: para **CE** usa `bloodhound-ce-python` (no el `bloodhound-python` legacy).

# OPSEC de la colección

> [!warning]+ MDI observa el LDAP masivo
> Una colección `All` es un barrido LDAP enorme + conexiones a todos los hosts — <mark style="background: #FF5582A6;">patrón de reconocimiento que `Microsoft Defender for Identity` marca</mark> (evento `1644`, *«LDAP con list de atributos»*). Reduce la huella:
> - `-c DCOnly` para el grafo de rutas sin tocar hosts.
> - `--stealth` (solo métodos sigilosos) y `--throttle` / `--jitter` para espaciar las consultas.
> - `--loop` para recoger **sesiones** a lo largo del tiempo en vez de un pico único.
>
> La OPSEC de enumeración a fondo (SD_FLAGS, atributos por nombre, ritmo) está en [[17 - Detección y evasión de la enumeración LDAP]] y [[67 - Recon y enumeración sigilosa]].

El resultado es un `.zip` de JSON que se arrastra a la UI de CE para el [[02 - Análisis, aristas y Cypher|análisis]].
