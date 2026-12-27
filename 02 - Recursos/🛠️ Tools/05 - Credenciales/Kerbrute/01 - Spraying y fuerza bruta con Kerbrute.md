---
tags:
  - Active-Directory
  - Pentesting/Explotacion
Descripción: "Los tres modos que sí bloquean cuentas, qué eventos deja cada uno y por qué --safe no es una red de seguridad suficiente"
Fecha de actualización: 2026-12-26
Nota previa: "[[00 - Kerbrute - el oráculo de Kerberos y userenum]]"
Nota siguiente: ""
Area: "[[Kerbrute.base|Kerbrute]]"
---

`userenum` no bloquea cuentas. <mark style="background: #FF5582A6;">Los otros tres modos **sí**</mark>, y la propia ayuda de Kerbrute lo advierte en mayúsculas: «failed Kerberos Pre-Auth counts as a failed login and WILL lock out accounts». Distinguirlos es toda la diferencia entre un engagement y un incidente.

# Los tres modos, y cuál usar

| Modo | Qué hace (palabras del README) | ¿Bloquea? |
| --- | --- | --- |
| `passwordspray` | «Test a single password against a list of users» | Sí, 1 intento por cuenta |
| `bruteuser` | «Bruteforce a single user's password from a wordlist» | <mark style="background: #FFB86CA6;">Sí, y rápido</mark> |
| `bruteforce` | «Read username:password combos from a file or stdin and test them» | Depende del fichero |

```shell-session
$ kerbrute passwordspray -d inlanefreight.local --dc 172.16.5.5 validos.txt 'Welcome2026!'
$ kerbrute bruteforce -d inlanefreight.local --dc 172.16.5.5 combos.txt
$ cat combos.txt | kerbrute bruteforce -d inlanefreight.local --dc 172.16.5.5 -
```

<mark style="background: #ADCCFFA6;">`passwordspray` es el único de los tres que se usa en un dominio con política de bloqueo</mark>: una contraseña contra N usuarios gasta **un** intento por cuenta, que es lo que cabe bajo cualquier umbral. La aritmética del bloqueo y la ventana de observación están en [[25 - Enumerar políticas de contraseñas]] y [[27 - Password Spraying interno]].

`bruteuser` tiene su propia advertencia en el README: «Only run this if you are sure there is no lockout policy!». En la práctica eso solo ocurre con cuentas cubiertas por un PSO que relaja el bloqueo —típicamente cuentas de servicio— y es un caso que hay que **comprobar**, no suponer ([[25 - Enumerar políticas de contraseñas]]).

`bruteforce` acepta `-` para leer de stdin, lo que lo hace la pieza correcta cuando ya tienes pares usuario:contraseña de una brecha y solo quieres saber cuáles siguen vivos — sin producto cartesiano y sin más de un intento por cuenta.

# `--safe` no te salva

```shell-session
$ kerbrute passwordspray -d inlanefreight.local --dc 172.16.5.5 validos.txt 'Welcome1' --safe --delay 500
```

«Safe mode. Will abort if any user comes back as locked out», y el README amplía: «if an account comes back as locked out, it will abort all threads to stop locking out any other accounts».

> [!danger]+ Es un freno de emergencia, no un cinturón
> `--safe` reacciona **después** de que una cuenta ya esté bloqueada: aborta para no bloquear más, pero la primera ya está. Y hay un caso peor que no cubre: <mark style="background: #FF5582A6;">si la cuenta que te devuelve el bloqueo estaba bloqueada **de antes**, `--safe` aborta tu spraying por nada</mark> y te deja pensando que has causado un daño que no has causado. Al revés también: una lista con cuentas ya bloqueadas hace inútil el modo.
> 
> Lo que de verdad protege es el orden correcto: leer la política **antes** ([[25 - Enumerar políticas de contraseñas]]), incluidos los PSO que la sobrescriben; depurar la lista para quedarte solo con cuentas habilitadas ([[26 - Construir la lista de usuarios objetivo]]); y una contraseña por ventana de observación. `--safe` va encima de eso, no en su lugar.

Combínalo siempre con `--delay`, recordando que <mark style="background: #FFB8EBA6;">`--delay` fuerza un solo hilo</mark>: un `--delay 500` sobre 1500 usuarios son 12,5 minutos, no 75 segundos.

# Fija un solo DC

```shell-session
$ kerbrute passwordspray -d inlanefreight.local --dc 172.16.5.5 validos.txt 'Welcome1'
```

Parece un detalle de comodidad y es de corrección: `badPwdCount` **no se replica** entre controladores, y el contador autoritativo lo lleva el PDC emulator. Repartir los intentos entre varios DC no multiplica tu margen —el cómputo converge igual— pero sí hace **impredecible** tu cuenta de intentos. Fijar `--dc` es lo que te permite saber cuántos llevas. El detalle está en [[27 - Password Spraying interno]], y cómo localizar el PDC por DNS, en [[09 - Enumeración inicial del dominio]].

# Qué queda escrito

El README es preciso sobre esto, y la diferencia con `userenum` es la que importa:

| Modo | Eventos en el DC |
| --- | --- |
| `userenum` | `4768` |
| `passwordspray` | `4768` **y** `4771` |
| `bruteuser` / `bruteforce` | `4768` **y** `4771` |

<mark style="background: #8000E1A6;">El `4771` es la firma del spraying; el `4768` sin `4771`, la de la enumeración</mark>. Un fallo de contraseña produce `4771` con código `0x18` (*pre-authentication information was invalid*), no `4768` — Microsoft documenta que el `4768` no se genera para ese código. Por eso un SOC caza los dos ataques con reglas distintas, y por eso `userenum` es realmente más silencioso: solo deja la mitad de la firma.

El README añade el porqué de preferir Kerberos a SMB para esto: las ráfagas de pre-auth fallida son «potentially stealthier since pre-authentication failures do not trigger that "traditional" `An account failed to log on` event **4625**». <mark style="background: #FFB86CA6;">Cierto, y con fecha de caducidad</mark>: cualquier SOC con MDI o con reglas sobre `4771` lo ve igual. Telemetría en [[66 - Detección y evasión en AD]].

> [!info]+ Fuentes
> Modos, flags y eventos citados del [README de ropnop/kerbrute](https://github.com/ropnop/kerbrute), consultado el 2026-12-26. Códigos `0x18` y la no generación del `4768` para ese código, verificados en [Event 4768](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/auditing/event-4768) y [Event 4771](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/auditing/event-4771).
