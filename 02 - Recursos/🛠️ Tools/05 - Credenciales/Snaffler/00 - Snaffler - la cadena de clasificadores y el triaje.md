---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Post-Explotacion
  - Tipo/Introduccion
Descripción: "Snaffler recorre AD → shares → ficheros → contenido con una cadena de clasificadores, y clasifica lo que encuentra en cuatro niveles de los que solo dos están documentados"
Fecha de actualización: 2026-12-26
Nota previa: ""
Nota siguiente: "[[01 - Snaffler con criterio - modos acotados y reglas propias]]"
Area: "[[Snaffler.base|Snaffler]]"
---

<mark style="background: #ADCCFFA6;">Snaffler busca credenciales y datos sensibles por todos los *shares* legibles del dominio, automáticamente</mark>. Su propio README describe lo que hace sin ceremonia: «it gets a list of Windows computers from Active Directory, then spreads out its snaffly appendages to them all to figure out which ones have file shares, and whether you can read them», y después «enumerate all the files in those shares» para decidir cuáles interesan.

Sobre el acrónimo LAIM (*Learned Artifactual Intelligence for Machines*), el README es honesto: «actually it doesn't do any ML stuff… instead, like all good "ML" projects, it just uses a shitload of `if` statements and regexen». <mark style="background: #FFB8EBA6;">Eso no es una pega, es la clave de uso</mark>: si es un conjunto de reglas, las reglas se pueden leer, afinar y sustituir ([[01 - Snaffler con criterio - modos acotados y reglas propias]]).

Y una advertencia del propio documento que conviene tomarse en serio: Snaffler está «explicitly NOT meant to be an "audit" tool». No produce un inventario completo; produce una lista de cosas que probablemente te sirvan.

# La cadena de clasificadores

El diseño es lo que explica todo lo demás: «Snaffler uses a system of "classifiers", each of which examine shares or folders or files or file contents, passing some items downstream to the next classifier, and discarding others».

```mermaid
flowchart LR
    AD[(AD: lista de equipos)] --> S[ShareEnumeration]
    S --> DIR[DirectoryEnumeration]
    DIR --> F[FileEnumeration]
    F --> C[ContentsEnumeration]
    C --> R[Resultado clasificado]
```

Los cuatro ámbitos son los valores literales de `EnumerationScope`: `ShareEnumeration`, `DirectoryEnumeration`, `FileEnumeration`, `ContentsEnumeration`. <mark style="background: #8000E1A6;">Entender que es un embudo es lo que permite intervenir en el punto correcto</mark>: si Snaffler no encuentra lo que buscas, la pregunta no es «¿qué regla me falta?» sino «¿en qué eslabón se descartó?». Un fichero puede morir en `FileEnumeration` por su extensión y no llegar nunca a que se mire su contenido.

Cada regla declara además qué hace con lo que casa (`MatchAction`): «Snaffle (keep), Discard, Relay…, and CheckForKeys». `Discard` es tan importante como `Snaffle` — la mayor parte del trabajo de un ruleset es tirar ruido.

# Los cuatro niveles de triaje

Los valores son **`Black`, `Red`, `Yellow`, `Green`**, y aquí hay que ser preciso sobre qué está documentado y qué no:

| Nivel | Lo que dice el README |
| --- | --- |
| `Black` | «these are all big wins if we find them, so we're giving them the **most severe** rating» |
| `Red` | «the **second most-interesting** level» |
| `Yellow` | <mark style="background: #FF5582A6;">Sin descripción</mark> |
| `Green` | <mark style="background: #FF5582A6;">Sin descripción</mark> |

> [!warning]+ El README no define `Yellow` ni `Green`
> Solo enumera los cuatro valores («valid values are Black, Red, Yellow, Green») y describe los dos primeros. <mark style="background: #FFB86CA6;">No afirma explícitamente que `Yellow` sea más grave que `Green`</mark>, aunque el orden de la lista y la lógica del esquema lo sugieran. Si vas a apoyar una decisión en la diferencia entre esos dos niveles, mira la regla concreta en el ruleset por defecto (`./Snaffler/SnaffRules/DefaultRules`) en vez de fiarte de la intuición.
>
> Un apunte del propio README que explica una rareza al leer reglas: el valor de triaje «is ignored for `Discard` MatchActions» — por eso hay reglas de descarte marcadas como `Green`, que no significa «hallazgo leve» sino nada en absoluto.

En la práctica operativa: <mark style="background: #ADCCFFA6;">lee los `Black` primero y para de leer cuando se acaben</mark>. Un `Black` suele ser una credencial o una clave privada; a partir de `Yellow` la densidad de falsos positivos sube lo bastante como para que revisarlos a mano cueste más que lo que aportan, salvo que los `Black` y `Red` no hayan dado nada.

# Lo mínimo para que haga algo

```powershell
.\Snaffler.exe -s -o snaffler.log
.\Snaffler.exe -d inlanefreight.local -c dc01.inlanefreight.local -s -o snaffler.log
```

- **`-s`** — «enables outputting results to stdout as soon as they're found». Lo quieres: ver hallazgos según caen, no al final.
- **`-o`** — «enables outputting results to a file. You probably want this if you're not using `-s`».
- **`-d`** — «domain to search for computers to search for shares on to search for files in. Easy.»
- **`-c`** — «domain controller to query for the list of domain computers».
- **`-y`** — «TSV-formats the output», cómodo para procesar después.
- **`-t`** — tipo de log: «plain and JSON», por defecto plain.

> [!danger]+ Sobre el ruido, el README no se anda con rodeos
> A la pregunta «¿es OPSEC safe?» responde: «**Pffft, no. It's noisy as fuck.**» Y concreta por qué: «in default mode, Snaffler looks an awful lot like SharpHound, in a lot of ways. It talks a bunch of LDAP to AD, then it goes out and tries to talk SMB to **every** Windows machine in the domain».
>
> <mark style="background: #FF5582A6;">Eso significa que lanzar `Snaffler.exe` sin acotar es el equivalente a un `SharpHound -c All`</mark>, con la misma firma de reconocimiento masivo que detecta `Microsoft Defender for Identity`. Cómo acotarlo —y que el propio README dice que sus modos dirigidos son «a *lot* less likely to trigger detections»— está en [[01 - Snaffler con criterio - modos acotados y reglas propias]].

El contexto de qué se busca en los *shares* y por qué dan tanto resultado está en [[14 - Credenciales en red - tráfico y shares]] y [[19 - Credential hunting en Windows]].

> [!info]+ Fuentes
> Todo lo citado procede del [README de SnaffCon/Snaffler](https://github.com/SnaffCon/Snaffler), consultado el 2026-12-26. Los valores de `EnumerationScope`, `MatchAction` y `Triage` son los literales de los ejemplos TOML del propio README. La ausencia de descripción para `Yellow` y `Green` está comprobada a esa fecha.
