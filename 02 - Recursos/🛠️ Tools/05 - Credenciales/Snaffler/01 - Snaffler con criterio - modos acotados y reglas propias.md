---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Post-Explotacion
Descripción: "Los flags que convierten un barrido del dominio entero en una búsqueda dirigida, y cómo sustituir el ruleset por uno propio sin perder el de serie"
Fecha de actualización: 2026-12-26
Nota previa: "[[00 - Snaffler - la cadena de clasificadores y el triaje]]"
Nota siguiente: ""
Area: "[[Snaffler.base|Snaffler]]"
---

El modo por defecto de Snaffler es un barrido del dominio entero, y su README lo compara directamente con SharpHound. <mark style="background: #ADCCFFA6;">Los modos acotados son la diferencia entre una herramienta usable en un engagement real y una que te quema la posición</mark> — y el propio documento lo confirma: «Snaffler's more-targeted options (especially `-i`) are a *lot* less likely to trigger detections».

# Los tres niveles de acotado

```powershell
# 1. Sin descubrimiento de equipos: tú das la lista
.\Snaffler.exe -n srv-files01,srv-app02 -s -o snaffler.log

# 2. Sin descubrimiento de equipos ni de shares: tú das la ruta
.\Snaffler.exe -i \\srv-files01\Departamentos -s -o snaffler.log

# 3. Solo descubrimiento DFS, sin tocar cada máquina
.\Snaffler.exe -f -s -o snaffler.log
```

| Flag | Texto de ayuda | Qué deja de hacer |
| --- | --- | --- |
| `-n` | «Disables computer discovery, takes a comma-separated list of hosts or input file» | No consulta LDAP por equipos |
| `-i` | «Disables computer **and share** discovery, requires a path to a directory» | <mark style="background: #8000E1A6;">No toca nada salvo esa ruta</mark> |
| `-f` | DFS-only share discovery — «this should be quite a bit sneakier than the default» | No habla SMB con cada máquina |
| `-a` | Lista solo *shares* legibles, sin enumerar ficheros | No lee ni un fichero |

El orden de uso correcto en un entorno vigilado es de abajo arriba: **`-a` primero** para saber qué *shares* son legibles sin leer nada, luego `-n` o `-i` sobre los dos o tres que importen. <mark style="background: #FF5582A6;">`-i` es el único modo que no genera descubrimiento de ningún tipo</mark>: apuntas a una ruta concreta y Snaffler solo clasifica lo que hay dentro. Es lo que usas cuando ya sabes dónde mirar, por ejemplo tras un `nxc smb --shares` ([[01 - Enumeración con NetExec]]).

`-f` merece una mención: al descubrir *shares* por **DFS** en vez de preguntando a cada host, el tráfico se parece a la navegación normal de un usuario en lugar de a un barrido. Es el término medio entre el modo por defecto y renunciar al descubrimiento.

# Controlar el volumen de lo que lee

```powershell
.\Snaffler.exe -i \\srv\datos -l 20000000 -r 1000000 -j 200 -x 8 -s
```

| Flag | Texto de ayuda |
| --- | --- |
| `-l` | «Maximum size of files (in bytes) to Snaffle. Defaults to 10000000, which is *about* 10MB» |
| `-r` | «The maximum size file (in bytes) to search inside for interesting strings. Defaults to 500k» |
| `-j` | «How many bytes of context either side of found strings in files to show» |
| `-b` | «Skips the LAIM rules that will find less-interesting stuff, tune it with a number between 0 and 3» |
| `-m` | «Enables and assigns an output dir for snaffler to automatically take a copy of… any found files that it likes» |
| `-x` | Máximo de hilos. «Don't set it below 4» |

> [!warning]+ Tres flags que no hacen lo que su letra sugiere
> Es la causa habitual de que una invocación copiada no haga lo esperado:
> - **`-b` no es un nivel de fuerza bruta**: filtra reglas poco interesantes, 0 a 3. Subirlo reduce resultados y ruido de salida, no de red.
> - **`-l` no es "loot" ni "list"**: es el tamaño máximo de fichero a *copiarse*.
> - **`-m` es el que copia ficheros**, y `-r` el tamaño máximo en el que *buscar dentro*. No son lo mismo: un fichero puede ser candidato a copia y demasiado grande para registrarlo.
>
> Hay además una inconsistencia en el propio README: dice que `-r` por defecto son 500k, mientras su configuración de ejemplo muestra `MaxSizeToGrep = 1000000`. Si el tamaño importa para tu caso, fíjalo explícitamente en vez de confiar en el defecto.

<mark style="background: #FFB86CA6;">Cuidado con `-m` en un engagement</mark>: copiar automáticamente ficheros del cliente a tu disco es exfiltración de datos, y aunque sea para análisis entra de lleno en lo que el contrato permite o no. Úsalo solo si el alcance lo cubre, y trata el directorio resultante como evidencia ([[02 - Evidencias, capturas y redacción|custodia de evidencias]]).

# Reglas propias

```powershell
.\Snaffler.exe -z generate                       # escribe .\default.toml
.\Snaffler.exe -p .\mis-reglas\ -i \\srv\datos -s
```

- **`-z generate`** serializa la configuración actual a `.\default.toml` — el punto de partida para no escribir reglas desde cero.
- **`-p`** — «path to a directory full of .toml formatted rules. Snaffler will load all of these **in place of** the default ruleset». También vale un único `.toml` grande.

> [!danger]+ `-p` **sustituye** el ruleset, no lo amplía
> Es la trampa más cara de la herramienta. Si pasas un directorio con tus tres reglas para buscar el formato de credencial de este cliente, <mark style="background: #FF5582A6;">pierdes las decenas de reglas de serie que encuentran claves privadas, KeePass, ficheros de configuración y credenciales en claro</mark> — y Snaffler no te avisa: simplemente encuentra mucho menos y parece que el dominio está limpio. Para añadir reglas, parte del `-z generate` o de `./Snaffler/SnaffRules/DefaultRules` y añade las tuyas al conjunto completo.

Los campos de una regla son los que aparecen en los ejemplos del README: `EnumerationScope`, `RuleName`, `MatchAction`, `MatchLocation`, `WordListType`, `WordList`, `Triage`, `Description`, `RelayTargets`, `MatchLength`. Los valores documentados:

- **`MatchLocation`**: «ShareName, FilePath, FileName, FileExtension, FileContentAsString, FileContentAsBytes».
- **`WordListType`**: «Exact, Contains, EndsWith, StartsWith, or Regex».
- **`MatchAction`**: «Snaffle (keep), Discard, Relay…, and CheckForKeys».

<mark style="background: #ADCCFFA6;">La potencia real está en encadenar</mark>: «the real power is in Snaffler's ability to chain multiple rules together, and even create branching chains». Una regla de `ShareEnumeration` que descarta `IPC$` y `print$`, otra de `FileEnumeration` que se queda con `.config`, y otra de `ContentsEnumeration` que busca el patrón concreto dentro — así es como se afina para un cliente sin ahogarse en ruido.

> [!warning]+ Cuidado con las regex
> El README lo advierte expresamente: «care should be taken to avoid regexen with a significant performance hit. In large environments these rules may be checked **literally millions of times**». Una regex con *backtracking* catastrófico no solo tarda: mantiene sesiones SMB abiertas más tiempo del necesario, lo que alarga tu ventana de exposición. Prueba las reglas nuevas con `-i` sobre un directorio pequeño antes de soltarlas en un dominio.

> [!info]+ Fuentes
> Todos los textos de ayuda y las citas proceden del [README de SnaffCon/Snaffler](https://github.com/SnaffCon/Snaffler), consultado el 2026-12-26. La inconsistencia entre el defecto de `-r` (500k) y el `MaxSizeToGrep = 1000000` de la configuración de ejemplo está comprobada a esa fecha. El README no documenta la relación entre `-b` y el campo `InterestLevel` de las reglas.
