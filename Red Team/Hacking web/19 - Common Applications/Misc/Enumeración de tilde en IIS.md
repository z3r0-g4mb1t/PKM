---
tags:
  - Web/Red-Team
  - IIS
  - Pentesting/Enumeracion
Descripción: "Cómo se generan los nombres 8.3, qué se puede y qué no se puede recuperar con ellos, y por qué el oráculo es diferencial y no un código fijo"
Fecha de actualización: 2026-12-14
Nota previa: "[[01 - Ataques a ColdFusion]]"
Nota siguiente: "[[Attacking LDAP]]"
Area: "[[Common Applications.base|Common Applications]]"
---

<mark style="background: #ADCCFFA6;">Windows genera nombres cortos **8.3** (`NOMBRE~1.EXT`) para compatibilidad</mark>. Ciertas versiones de IIS permiten sondear esos nombres cortos con el carácter tilde `~`, revelando ficheros y directorios **aunque el listado esté desactivado**.

# La técnica: narrowing carácter a carácter

Se prueba cada carácter tras el `~` y se observa el código de respuesta (200 = existe un nombre corto que empieza así):

```http
/~s   → 200   (algo empieza por "s")
/~se  → 200
/~sec → 200
...   → hasta secret~1
```

Los ficheros se distinguen con el número: `somefile.txt` → `somefi~1.txt`, y un segundo `somefile1.txt` → `somefi~2.txt`.

# Enumeración

```shell-session
$ nmap -p- -sV -sC --open 10.129.224.91
80/tcp  open  http  Microsoft IIS httpd 7.5
```

En lugar de probar a mano, **IIS-ShortName-Scanner** (Java) lo automatiza:

```shell-session
$ java -jar iis_shortname_scanner.jar 0 5 http://10.129.204.231/
|_ Result: Vulnerable!
|_ Identified directories: ASPNET~1, UPLOAD~1
|_ Identified files: CSASPX~1.CS, TRANSF~1.ASP
```

# Del nombre corto al completo

El scanner da los **6 primeros caracteres** (`TRANSF~1.ASP`); falta el resto. Se genera una wordlist filtrando por ese prefijo y se fuerza con gobuster:

```shell-session
$ egrep -r ^transf /usr/share/wordlists/* | sed 's/^[^:]*://' > /tmp/list.txt
$ gobuster dir -u http://10.129.204.231/ -w /tmp/list.txt -x .aspx,.asp
/transfer.aspx (Status: 200)
```

<mark style="background: #FF5582A6;">Se descubre `transfer.aspx`</mark> — un fichero que no aparecía por ningún lado. Su valor real: encontrar `.config`, `.bak`, backups y páginas ocultas.

> [!info]+ Alcance y defensa
> Afecta a IIS con la creación de nombres 8.3 activa (por defecto en Windows antiguos; la box **Bounty** de HTB lo ilustra con IIS 7.5). Sigue apareciendo en 2026 en servidores legacy. Otras herramientas: `sns.py`, `nuclei -tags iis`. Defensa: `fsutil 8dot3name set 1` (los ficheros ya creados conservan su nombre corto).

# Por qué existe el nombre corto

Conviene entender el mecanismo, porque determina qué se puede y qué no se puede recuperar. <mark style="background: #ADCCFFA6;">NTFS genera un nombre 8.3 por cada fichero cuyo nombre no quepa en el formato DOS</mark>: ocho caracteres, un punto, tres de extensión. La regla es tomar los **seis primeros caracteres** del nombre, añadir `~` y un número de desambiguación, y truncar la extensión a tres.

| Nombre real | Nombre corto |
| - | - |
| `transfer.aspx` | `TRANSF~1.ASP` |
| `transferencias.aspx` | `TRANSF~2.ASP` |
| `web.config` | `web.config` — <mark style="background: #FFB8EBA6;">cabe en 8.3, no genera nombre corto</mark> |
| `backup_2024.zip` | `BACKUP~1.ZIP` |
| `Administrador` (directorio) | `ADMINI~1` |

De ahí salen las dos limitaciones que hay que tener claras:

1. <mark style="background: #8000E1A6;">Solo se obtienen los **seis primeros caracteres** y los **tres primeros de la extensión**</mark>. `TRANSF~1.ASP` puede ser `transfer.aspx`, `transferencia.asp` o `transformar.aspx`: el nombre corto no lo dice.
2. Los ficheros con nombre que ya cabe en 8.3 **no tienen nombre corto**, así que son invisibles para esta técnica. `web.config` no se encuentra por aquí — se encuentra porque se conoce.

La extensión truncada tiene además una propiedad explotable que se pasa por alto: <mark style="background: #FF5582A6;">`.ASP` como nombre corto corresponde a `.asp`, `.aspx`, `.aspnet` o cualquier extensión que empiece por esas tres letras</mark>. Lo mismo con `.HTM` (`.htm`, `.html`) y `.CON` (`.config`). Eso amplía el espacio de candidatos y es lo que hay que reflejar en la lista de fuerza bruta.

# La señal: no es "400 significa que existe"

> [!warning]+
> El material que describe esta técnica afirma que un código **400 indica que el nombre existe** y un **404 que no**. <mark style="background: #FF5582A6;">Las fuentes se contradicen en la dirección</mark>: hay documentación de proveedores que dice exactamente lo contrario, y los propios ejemplos de alguna de ellas invierten su propio texto.
>
> La razón de fondo es que la dirección **depende de la versión de IIS, del gestor configurado para la extensión y de las páginas de error personalizadas**. No hay una regla universal, y memorizar una lleva a interpretar los resultados al revés.
>
> El método correcto, y el que implementan las herramientas, es **diferencial**:
>
> 1. Pedir un nombre que con certeza no existe (`/ZZZZZZ~1.ZZZ`) y anotar la respuesta: esa es la **línea base**.
> 2. Pedir el candidato y comparar. <mark style="background: #ADCCFFA6;">Cualquier desviación de la línea base —código, longitud o cuerpo— es la señal</mark>.
> 3. Confirmar la dirección con un nombre que sí se sepa que existe.
>
> Es la misma lógica de oráculo que en [[01 - Introducción a Blind SQL Injection|una inyección ciega]]: no importa qué respuesta significa "sí", importa que haya dos respuestas distinguibles y saber cuál es cuál.

# Arsenal

| Herramienta | Qué hace | Nota |
| - | - | - |
| [`shortscan`](https://github.com/bitquark/shortscan) | <mark style="background: #ADCCFFA6;">La actual: en Go, rápida, y además **intenta adivinar el nombre completo**</mark> con su propio diccionario | La opción por defecto en 2026 |
| `IIS-ShortName-Scanner` (Java) | El PoC original, de 2012 | Funciona, pero lento y requiere Java |
| `nmap --script http-iis-short-name-brute` | Integrada en el escaneo | Menos completa |
| Metasploit `auxiliary/scanner/http/iis_shortname_scanner` | Dentro del flujo de Metasploit | Equivalente al PoC |
| `gobuster` / `ffuf` con lista filtrada | Del nombre corto al completo | El paso que ninguna automatiza del todo |

```shell-session
$ shortscan http://10.129.224.91/
$ shortscan http://10.129.224.91/ --patience 1 --concurrency 20

# Del prefijo al nombre completo: filtrar un diccionario grande por el prefijo
$ grep -ihE '^transf' /usr/share/seclists/Discovery/Web-Content/raft-large-files.txt > /tmp/cand.txt
$ ffuf -u http://10.129.224.91/FUZZ -w /tmp/cand.txt -e .asp,.aspx,.ashx,.asmx -mc 200,301,302,403
```

> [!important]+
> `shortscan` es la mejora real sobre el PoC y merece explicarse: además de enumerar los nombres cortos, <mark style="background: #8000E1A6;">cruza cada prefijo contra un diccionario propio de nombres de fichero y sugiere el nombre completo probable</mark>, que es precisamente el paso manual que consumía el tiempo. Y acepta `--patience` para ajustar cuántas variantes prueba, lo que importa cuando el servidor responde de forma inconsistente.
>
> Lo que **ninguna** herramienta resuelve es el caso de un nombre que no está en ningún diccionario: `TRANSF~1.ASP` de un fichero llamado `transferencias_internas_v2.aspx` no se adivina. Ahí el prefijo sirve como pista de contexto —hay algo relacionado con transferencias— y el resto es inferencia sobre el dominio de la aplicación.

# Telemetría y defensa

Cada sonda es una petición HTTP, así que la enumeración completa deja **cientos o miles de entradas** en el log de IIS, todas desde la misma IP, todas con un `~` en la ruta y todas con el mismo código. <mark style="background: #FF5582A6;">Es de los patrones más fáciles de detectar que existen</mark>: un filtro por `~` en la URI en el log de IIS o en el WAF lo caza sin falsos positivos, porque ninguna aplicación legítima pide rutas con tilde.

> [!important]+ Para el informe
> 1. **Desactivar la creación de nombres 8.3**: `fsutil 8dot3name set 1`. Y el matiz que siempre falta y que invalida la recomendación a medias: <mark style="background: #FFB8EBA6;">no elimina los nombres cortos **ya existentes**</mark>. Hay que quitarlos con `fsutil 8dot3name strip` sobre el directorio, o mover y recrear el contenido.
> 2. **Bloquear las peticiones con `~` en la ruta** mediante reglas de filtrado de IIS o el WAF. Es la mitigación inmediata y no rompe nada.
> 3. **Páginas de error uniformes**, que eliminan la diferencia observable en la que se apoya el oráculo.
> 4. **Actualizar IIS**: las versiones modernas incluyen mitigaciones, aunque la generación de nombres 8.3 es del sistema de ficheros, no del servidor web.
>
> La 1 sin la segunda mitad es la causa de que esta técnica siga funcionando en servidores que "ya lo desactivaron".

Siguiente en las *Misc Applications*, la inyección contra directorios: [[Attacking LDAP]].

> [!info]+ Fuentes
> - [Microsoft — IIS Short Name Enumeration](https://techcommunity.microsoft.com/blog/iis-support-blog/iis-short-name-enumeration/3951320), la referencia oficial sobre el comportamiento y las mitigaciones · [`fsutil 8dot3name`](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/fsutil-8dot3name) para `set` y `strip`.
> - La contradicción sobre el código de respuesta está documentada entre [Detectify](https://support.detectify.com/support/solutions/articles/48001048944-microsoft-iis-tilde-vulnerability) e [Invicti](https://www.invicti.com/web-application-vulnerabilities/microsoft-iis-tilde-directory-enumeration), cuyos textos y ejemplos no coinciden; de ahí el método diferencial.
> - [shortscan](https://github.com/bitquark/shortscan) · [`http-iis-short-name-brute` de Nmap](https://nmap.org/nsedoc/scripts/http-iis-short-name-brute.html) · [módulo de Metasploit](https://www.rapid7.com/db/modules/auxiliary/scanner/http/iis_shortname_scanner/).
> - Consultado 2026-12-14.
