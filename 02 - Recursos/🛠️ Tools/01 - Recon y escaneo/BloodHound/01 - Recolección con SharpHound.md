---
tags:
  - Active-Directory
  - Pentesting/Enumeracion
Descripción: "Los métodos de colección de SharpHound, cuáles tocan los hosts miembro y los flags de acotado y ritmo con los que una colección deja de ser un barrido"
Fecha de actualización: 2026-12-26
Nota previa: "[[00 - BloodHound CE - qué es y arquitectura]]"
Nota siguiente: "[[02 - Las aristas de BloodHound y qué técnica es cada una]]"
Area: "[[BloodHound.base|BloodHound]]"
---

La colección es la mitad ruidosa de BloodHound: consulta LDAP a lo ancho y, según el método, **toca los hosts miembro** para mapear sesiones y grupos locales. <mark style="background: #FFB86CA6;">Qué recoges decide cuánto rastro dejas</mark>, así que el método se elige por objetivo, nunca `All` por costumbre.

# La división que importa: DC o endpoints

Todo lo demás se deriva de esta línea. La documentación es literal sobre `DCOnly`: «collects data ONLY from the domain controller, will not touch other domain-joined Windows systems».

| Método | Qué recoge | ¿Toca hosts? |
| --- | --- | --- |
| `DCOnly` | ACL, grupos, trusts, GPO, delegaciones, OU, ADCS, propiedades | **No** |
| `GPOLocalGroup` | Admins locales **deducidos de las GPO** | **No** — «doesn't actually touch domain-joined systems» |
| `Default` | Lo de `DCOnly` **más** grupos locales y sesiones | Sí |
| `ComputerOnly` | Solo lo de los endpoints: sesiones, grupos locales, *user rights* | Sí |
| `Session` | «Just does user session collection» | Sí |
| `LoggedOn` | Sesiones «using the **privileged** collection method» | Sí |
| `LocalGroup` | Equivalente a `LocalAdmin` + `RDP` + `DCOM` + `PSRemote` | Sí |
| `All` | «Performs all collection methods» | Sí |

Dos matices que casi todo el material pasa por alto:

- <mark style="background: #ADCCFFA6;">`Session` y `LoggedOn` **no son sinónimos**</mark>. `Session` usa la vía no privilegiada; `LoggedOn` usa el método privilegiado, que da datos más completos pero requiere administración sobre el host y genera un acceso distinto. Pedir `LoggedOn` sin ser admin es gastar ruido para nada.
- **`GPOLocalGroup` es el truco infravalorado**: deduce quién es admin local de cada equipo leyendo las GPO que lo configuran, <mark style="background: #FF5582A6;">sin conectarse a un solo endpoint</mark>. No es tan completo como `LocalAdmin` —se pierde lo configurado a mano— pero da la mayor parte del grafo `AdminTo` al coste de `DCOnly`.

Si omites `-c`, se usa **`Default`**, que *sí* toca los hosts: «SharpHound will use the default collection method if you specify "Default" or don't use the CollectionMethods option». <mark style="background: #FFB8EBA6;">Lanzar `SharpHound.exe` a secas no es la opción conservadora</mark>.

# Acotar: el flag que convierte un barrido en una consulta

```powershell
.\SharpHound.exe -c DCOnly
.\SharpHound.exe -c DCOnly,GPOLocalGroup --ExcludeDCs
.\SharpHound.exe -c All --DistinguishedName "OU=Servers,DC=inlanefreight,DC=local"
.\SharpHound.exe -c Session --ComputerFile .\objetivos.txt
.\SharpHound.exe -c All --LDAPFilter "(objectCategory=computer)"
```

| Flag | Qué hace |
| --- | --- |
| `--DistinguishedName` | DN base desde el que buscar. «Equivalent to the old `--OU` and `--SearchBase` option» |
| `--ComputerFile` | Lista de equipos concretos, uno por línea — en vez de todo el dominio |
| `--LDAPFilter` (`-f`) | Limita la colección a los principales que casen con un filtro LDAP |
| `--ExcludeDCs` | «Instruct SharpHound to not touch domain controllers» |
| `--DomainController` | Apunta a un DC concreto por IP o nombre |
| `--SearchForest` (`-s`) | Amplía a todos los dominios del bosque |

<mark style="background: #8000E1A6;">`--ComputerFile` sobre los 5 hosts que señaló el grafo es la diferencia entre 5 autenticaciones y 800</mark>. Es el flag que convierte la colección de sesiones en algo ejecutable en un engagement sigiloso, y el que casi nadie usa porque los write-ups siempre enseñan `-c All`.

# Ritmo y repetición

```powershell
.\SharpHound.exe -c Session --Throttle 1500 --Jitter 30
.\SharpHound.exe -c Session --Loop --LoopDuration 08:00:00 --LoopInterval 00:30:00
```

- **`--Throttle`** «adds a delay after each request to a computer. Value is in **milliseconds** (Default: 0)». Por defecto **no hay pausa**: una colección normal golpea los hosts tan rápido como puede.
- **`--Jitter`** «adds a **percentage** jitter to throttle (Default: 0)».
- **`--Loop`** repite la colección basada en equipos — según los docs, solo los métodos `LocalGroup`, `LoggedOn` y `Session`. Por defecto «SharpHound will loop for **2 hours**»; `--LoopDuration` y `--LoopInterval` se dan en `HH:MM:SS`.

<mark style="background: #FFB86CA6;">El bucle no es para recoger más, es para recoger **en otro momento**</mark>: las sesiones son un dato temporal, y un DA que no está logueado a las 9:00 puede estarlo a las 15:00. Un `--Loop` de 8 horas con intervalos de 30 minutos encuentra sesiones que una foto única no ve, y además reparte el ruido en vez de concentrarlo en un pico.

# `--Stealth`, con el matiz que los docs dejan abierto

```powershell
.\SharpHound.exe -c Session --Stealth
```

«Perform "stealth" data collection. This switch modifies your data collection method», y «stealth mode removes `AzureRegistry` along with other computer-based collection methods».

> [!warning]+ La documentación **no** dice qué métodos quita exactamente
> Solo nombra `AzureRegistry` y «otros métodos basados en equipos». <mark style="background: #FF5582A6;">Eso significa que `--Stealth` no es una garantía verificable de que no se tocará ningún host</mark>, y tratarlo como tal es el tipo de suposición que se paga cara. Si el requisito es *no tocar endpoints*, el flag correcto no es `--Stealth`: es `-c DCOnly` —cuyo comportamiento sí está documentado de forma taxativa— combinado con `--ExcludeDCs` si tampoco quieres tocar los DC desde ese host.

# Salida y custodia

```powershell
.\SharpHound.exe -c DCOnly --OutputDirectory C:\Windows\Temp --ZipFileName ilf --RandomFileNames
.\SharpHound.exe -c DCOnly --ZipPassword 'Engagement2026'
```

`--RandomFileNames` aleatoriza los nombres de salida (evasión de detecciones escritas contra el nombre de fichero). `--ZipPassword` cifra el zip, «by default the zip file is not encrypted» — relevante porque <mark style="background: #FFB8EBA6;">ese zip contiene el mapa completo de privilegios del cliente</mark> y en muchos marcos cuenta como evidencia a custodiar ([[02 - Evidencias, capturas y redacción|custodia de evidencias]]). `--NoZip` deja los JSON sueltos.

# Desde Linux, y desde un C2

```shell-session
$ bloodhound-ce-python -c DCOnly -d inlanefreight.local -u forend -p Klmcargo2 -ns 172.16.5.5 --zip
$ nxc ldap 172.16.5.5 -u forend -p Klmcargo2 --bloodhound -c All --dns-server 172.16.5.5
```

Empareja el colector con la plataforma: para **CE** es `bloodhound-ce-python`, **no** el `bloodhound-python` legacy ([[00 - BloodHound CE - qué es y arquitectura]]). Desde un Beacon, en memoria: `execute-assembly SharpHound.exe -c DCOnly` ([[07 - Operar AD desde un C2]]).

> [!warning]+ Lo que ve el defensor
> Una colección es un barrido LDAP enorme —y, salvo `DCOnly`, conexiones a todos los hosts—, que es el patrón de reconocimiento que `Microsoft Defender for Identity` marca de serie; el DC puede registrar `1644` para las consultas caras. La alternativa de menor atribución es recoger por **ADWS** con `SOAPy`, que no ejecuta un ensamblado .NET en el host, aunque <mark style="background: #FF5582A6;">ADWS evita la atribución, no la detección</mark>. OPSEC a fondo en [[19 - Detección y evasión de la enumeración LDAP]] y [[69 - Recon y enumeración sigilosa]].

> [!info]+ Fuentes
> Métodos de colección y flags citados de [SharpHound](https://bloodhound.specterops.io/collect-data/ce-collection/sharphound) y [SharpHound flags](https://bloodhound.specterops.io/collect-data/ce-collection/sharphound-flags), consultado el 2026-12-26. Los flags `--EncryptZip`, `--RandomizeFileNames` y `--SearchBase` que circulan en material de terceros **no** existen con esa grafía: son `--ZipPassword`, `--RandomFileNames` y `--DistinguishedName`.
