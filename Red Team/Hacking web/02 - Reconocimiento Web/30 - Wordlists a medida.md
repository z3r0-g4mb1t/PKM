---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Fuzzing
Descripción: "Contra un objetivo muy trillado, la ventaja no está en la herramienta sino en una wordlist construida a partir del propio target: su contenido, su historial y su stack"
Fecha de actualización: 2026-12-03
Nota previa: "[[29 - Recon de JavaScript]]"
Nota siguiente: "[[31 - Bypass de 403 y 401]]"
Area: "[[Reconocimiento Web.base|Reconocimiento Web]]"
---
---

[[16 - Herramientas de fuzzing|Ya quedó dicho]] que la `wordlist` es media herramienta. Aquí va la otra mitad de esa idea, a nivel senior: <mark style="background: #ADCCFFA6;">contra un objetivo que cientos de cazadores ya han barrido con `common.txt` y `directory-list-2.3`, la ventaja no está en fuzzear más rápido, sino en una `wordlist` construida **a partir del propio objetivo**</mark> —su contenido, su historial y su stack—. Lo que todos encuentran ya está reportado; lo que paga es lo que solo tu lista contiene.

# Por qué una lista a medida gana

Una `wordlist` genérica apuesta a que el objetivo usa nombres comunes (`admin`, `backup`, `test`). Funciona para lo evidente, pero <mark style="background: #FFB86CA6;">los endpoints jugosos suelen tener nombres propios del dominio de negocio</mark> (`/api/reconciliation`, `/legacy_invoice_export`, `/partnerPortal`) que ninguna lista genérica contiene. Esos nombres **ya están escritos** en algún sitio del propio objetivo: en su HTML, su JS, sus URLs históricas y su documentación. Extraerlos y convertirlos en diccionario es el truco.

# Fuentes para construirla

## 1 · Del contenido del propio sitio (`cewl`)

`cewl` rastrea el sitio y genera una lista con las palabras que aparecen en él —nombres de producto, términos internos, rutas mencionadas en texto—:

```shell-session
$ cewl -d 2 -m 5 -w cewl-words.txt https://target.com
```

- `-d 2`: profundidad de crawling. `-m 5`: longitud mínima de palabra.

## 2 · Del historial de URLs (Wayback / `gau`)

Las [[13 - Web Archives|URLs históricas]] son la mina más rentable: cada ruta y cada nombre de parámetro que el objetivo expuso alguna vez. Se trocean en palabras con `unfurl` (de TomNomNom):

```shell-session
$ waybackurls target.com | unfurl paths | sed 's#/#\n#g' | sort -u | grep -v '^$' > wayback-dirs.txt
$ waybackurls target.com | unfurl keys  | sort -u > wayback-params.txt
```

<mark style="background: #8000E1A6;">De un volcado de Wayback sacas, a la vez, una lista de directorios **y** una de parámetros, ambas específicas del objetivo</mark>.

## 3 · Del JavaScript ([[29 - Recon de JavaScript]])

Las rutas y parámetros que `jsluice` extrae del JS son, por definición, endpoints que el backend atiende. Alimentan directamente la `wordlist` de rutas y la de nombres de parámetro.

## 4 · Del stack (listas por tecnología + extensiones)

Tras el [[09 - Fingerprinting web|fingerprinting]], afina la lista al stack:

- **Rutas por tecnología**: `SecLists/Discovery/Web-Content/CMS/`, listas de `IIS`, `Tomcat`, `Spring-Boot.txt`, etc.
- **Extensiones a medida** (`-e` de `ffuf`): `.php` para PHP, `.aspx`/`.asmx` para .NET, `.jsp` para Java; y siempre las de backup sobre los ficheros que ya conoces (`.bak`, `.old`, `.zip`, `~`, `.swp`).

## 5 · Listas de calidad mantenidas

Para el barrido base, usa listas **generadas de datos reales**, no las ingenuas:

- <mark style="background: #ADCCFFA6;">**Assetnote Wordlists** (`wordlists.assetnote.io`)</mark>: generadas automáticamente de datos de escaneo de todo internet y de `Common Crawl`, actualizadas cada mes. Son el estándar senior para content discovery y subdominios.
- `raft-*-directories.txt` / `raft-*-files.txt` de `SecLists`: excelente relación señal/ruido para la primera pasada.
- Parámetros: `burp-parameter-names.txt` (SecLists) y la lista que trae `arjun`.

# Mutación de lo ya descubierto

Cuando encuentras `/api/v1/users`, prueba **variaciones sistemáticas**: `/api/v2/users`, `/api/v1/user`, `/api/v1/users/export`, `/api/internal/users`. Es el mismo bucle *descubrir → permutar → probar* del [[06 - Fuerza bruta de subdominios|brute-force de subdominios]], aplicado a rutas. Para valores (no rutas), `qsreplace` intercambia el valor de cada parámetro de una lista de URLs por tu payload de prueba.

> [!important]+ Calidad sobre tamaño
> <mark style="background: #FF5582A6;">Una `wordlist` de 2.000 palabras del propio objetivo supera a una genérica de 220.000</mark> en resultados **y** en ruido: menos peticiones, menos riesgo de baneo, más aciertos relevantes. El orden pro: (1) barrido rápido con una lista `raft`/assetnote para el terreno común, (2) pasada dirigida con tu lista a medida para lo específico. Combínalas con `sort -u`; dedúplica el conjunto final.

> [!warning]+ No la ensucies ni la dejes crecer sin control
> Pasar una lista enorme sin autocalibrar ([[21 - Filtrado de la salida de fuzzing|`ffuf -ac`]]) contra un objetivo con `soft-404` inunda la salida. Y una lista a medida mal filtrada (con fragmentos de URL, parámetros pegados, cadenas vacías) genera peticiones basura: limpia siempre con `grep -v`, `sort -u` y, para URLs, `uro` (colapsa URLs casi idénticas).

> [!info]+ Fuentes
> - [Assetnote Wordlists](https://wordlists.assetnote.io/) · [SecLists](https://github.com/danielmiessler/SecLists)
> - [unfurl](https://github.com/tomnomnom/unfurl) · [qsreplace](https://github.com/tomnomnom/qsreplace) · [uro](https://github.com/s0md3v/uro) · [cewl](https://github.com/digininja/CeWL)

Con la lista afinada encontrarás rutas que devuelven `403`/`401` en lugar de `200`. Que una ruta exista pero esté prohibida no es el final del camino: [[31 - Bypass de 403 y 401]].
