---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Enumeracion
Descripción: "El orden en que se pregunta al dominio una vez tienes credenciales de un usuario cualquiera, qué da cada herramienta y cuánto ruido cuesta cada respuesta"
Fecha de actualización: 2026-12-26
Nota previa: "[[10 - Enumeración de controles de seguridad]]"
Nota siguiente: "[[12 - Living Off the Land]]"
Area: "[[AD Enumeración.base|Enumeración]]"
---

Con credenciales de dominio en la mano —aunque sean de un usuario sin privilegios— la enumeración cambia de marcha. El error típico aquí no es de herramienta: es de **orden**. Se lanza `SharpHound -c All` lo primero, se enciende el SOC, y luego se descubre que la respuesta estaba en una consulta de cinco segundos. <mark style="background: #ADCCFFA6;">La secuencia correcta va de lo barato y silencioso a lo caro y ruidoso</mark>, y cada paso condiciona si el siguiente hace falta.

# El orden de las preguntas

| # | Pregunta | Con qué | Coste en ruido |
| --- | --- | --- | --- |
| 1 | ¿Quién soy y qué llevo? | `whoami /all`, `nxc ldap ... --users` | Nulo |
| 2 | ¿Cómo es el dominio? | política de contraseñas, trusts, OU | Bajo |
| 3 | ¿Hay *quick wins* a la vista? | descripciones, `PASSWD_NOTREQD`, SPN, pre-auth | Bajo |
| 4 | ¿Dónde soy admin local? | `nxc smb <rango>` con las credenciales | Medio |
| 5 | ¿Qué hay en los *shares*? | `--shares`, luego *spidering* | Medio-alto |
| 6 | ¿Cuál es la ruta a DA? | BloodHound | Alto |

Los pasos 2 y 3 son los que más engagements resuelven y los que más gente se salta por ir directo al grafo. Todas las invocaciones de `nxc` que siguen, con sus trampas, están desarrolladas en [[00 - NetExec - qué es y la gramática de una invocación|NetExec]].

# Paso 1-3: lo barato

```shell-session
$ nxc smb 172.16.5.5 -u forend -p Klmcargo2 --pass-pol
$ nxc ldap 172.16.5.5 -u forend -p Klmcargo2 --users
$ nxc ldap 172.16.5.5 -u forend -p Klmcargo2 --asreproast asrep.txt
$ nxc ldap 172.16.5.5 -u forend -p Klmcargo2 --kerberoasting kerb.txt
```

`--pass-pol` sale antes que nada porque **condiciona todo lo demás**: la longitud mínima, el umbral de bloqueo y la ventana de observación deciden si un spraying es viable ([[25 - Enumerar políticas de contraseñas]]). <mark style="background: #FFB8EBA6;">`--users` de `nxc ldap` devuelve además el campo `description` y la fecha del último cambio de contraseña</mark>, y la descripción es el sitio donde, con una frecuencia que no deja de sorprender, hay una contraseña escrita.

`--asreproast` y `--kerberoasting` en el paso 3 no son "atacar todavía": son **inventario**. Te dicen cuántas cuentas son roasteables y con qué `etype` responde el dominio, que es la información que decide si gastar GPU merece la pena ([[28 - Kerberoasting]], [[29 - AS-REP Roasting]]).

# Paso 4: dónde eres admin local

```shell-session
$ nxc smb 172.16.5.0/23 -u forend -p Klmcargo2
$ nxc smb 172.16.5.0/23 -u forend -p Klmcargo2 --loggedon-users
```

Un `(Pwn3d!)` en la salida del primero significa admin local en ese host. <mark style="background: #FF5582A6;">`--loggedon-users` es oro para el movimiento lateral</mark>: revela en qué equipo tiene sesión abierta un administrador, que es exactamente donde hay credenciales privilegiadas en memoria ([[46 - Movimiento lateral]]). Desde Windows es el equivalente de `Find-LocalAdminAccess` de PowerView.

> [!warning]+ Este paso toca **todos** los hosts
> Barrer un `/23` autenticado genera un `4624` tipo 3 en cada máquina viva, desde la misma IP de origen, en segundos. <mark style="background: #FFB86CA6;">Es el patrón canónico de *lateral movement discovery*</mark> y un SIEM decente lo correla sin esfuerzo. Si el engagement tiene componente sigiloso, saca primero la lista de hosts por LDAP y prueba solo contra los que te interesen.

# Paso 5: los *shares*

```shell-session
$ nxc smb 172.16.5.0/23 -u forend -p Klmcargo2 --shares
```

Lo que buscas no es la lista: es qué *shares* no estándar existen y dónde tienes `READ` sin deberlo tener. El contenido —GPP con `cpassword`, scripts con credenciales *hardcodeadas* en SYSVOL, ficheros de configuración— es *credential hunting*, y está desarrollado en [[14 - Credenciales en red - tráfico y shares]] y [[19 - Credential hunting en Windows]]. [[00 - Snaffler - la cadena de clasificadores y el triaje|`Snaffler`]] automatiza la caza por todos los *shares* legibles con reglas de clasificación — pero su propio README avisa de que en modo por defecto «looks an awful lot like SharpHound»: acótalo antes de lanzarlo.

# Paso 6: el grafo

```powershell
.\SharpHound.exe -c DCOnly
.\SharpHound.exe -c All
```

```shell-session
$ bloodhound-ce-python -u forend -p Klmcargo2 -d inlanefreight.local -ns 172.16.5.5 -c DCOnly
```

<mark style="background: #ADCCFFA6;">`BloodHound` modela AD como un grafo y calcula la ruta más corta desde donde estás hasta Domain Admin</mark>, incluidas las aristas invisibles a mano: ACL abusables, delegaciones, pertenencias anidadas, sesiones. La diferencia entre los dos métodos de recolección decide tu perfil de ruido:

- **`DCOnly`** pregunta **solo al DC**, por LDAP. Trae el directorio entero: objetos, pertenencias, ACL, delegaciones, GPO, trusts. No toca ni un host miembro. Es lo que necesitas para rutas basadas en ACL ([[30 - Primer de abuso de ACLs]]).
- **`All`** añade lo que solo se sabe preguntando a cada máquina: **sesiones activas** (`Session`) y **admins locales** (`LocalAdmin`). Eso completa las aristas `HasSession` y `AdminTo`… a cambio de conectarse a todos los equipos del dominio.

<mark style="background: #8000E1A6;">La regla práctica: empieza por `DCOnly`, mira si la ruta ya aparece, y solo escala a `All` si necesitas sesiones</mark>. Muchas rutas a DA son puramente de ACL y no requieren tocar un solo host. La metodología completa —aristas, Cypher, recolección sigilosa— está en la herramienta: [[02 - Las aristas de BloodHound y qué técnica es cada una|BloodHound]].

> [!info]+ BloodHound CE, y el ingestor correcto
> Desde 2023 la versión viva es **BloodHound Community Edition**. Ojo con el ingestor de Linux: `bloodhound-python` (paquete `bloodhound`) es **solo legacy 4.2/4.3**; para CE hace falta `bloodhound-ce-python` (`pip install bloodhound-ce`) o `rusthound-ce`. `SharpHound` sirve para ambos. Mezclar ingestor legacy con backend CE es el fallo de arranque más común.

# Windows: firmado frente a expresivo

Si operas desde un Windows unido al dominio hay una disyuntiva real:

```powershell
# Modulo ActiveDirectory: firmado por Microsoft, no levanta AV, menos expresivo
Get-ADUser -LDAPFilter "(servicePrincipalName=*)" -Properties servicePrincipalName
Get-ADGroupMember -Identity "Domain Admins" -Recursive

# PowerView: mas expresivo, pero es un script conocido y AMSI lo marca
Get-DomainUser -SPN | select samaccountname
Find-LocalAdminAccess
```

<mark style="background: #FFB8EBA6;">El módulo `ActiveDirectory` requiere RSAT y no siempre está</mark>; PowerView no requiere nada pero hay que cargarlo, y su firma es de las más conocidas que existen. El término medio cuando no puedes cargar nada es `[adsisearcher]` ([[12 - Living Off the Land]]), que no es ni un módulo ni un script. Estado y funciones de cada una: [[00 - PowerView - qué es y su estado hoy|PowerView]].

> [!warning]+ Lo que ve el defensor
> La enumeración autenticada por LDAP no deja `4625` ni nada que parezca un ataque: deja **volumen**. `Microsoft Defender for Identity` tiene detecciones dedicadas para el reconocimiento LDAP masivo y para la enumeración de usuarios y grupos, y el DC puede registrar `1644` para consultas caras si está habilitado. <mark style="background: #FF5582A6;">Lo que te delata no es la consulta, es pedir todos los atributos de todos los objetos de golpe</mark> — pide pocos atributos, pagina, y reparte en el tiempo. Detalle en [[19 - Detección y evasión de la enumeración LDAP]] y [[66 - Detección y evasión en AD]].
