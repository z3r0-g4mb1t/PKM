---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Fuzzing
Descripción: "Dos técnicas que se confunden y resuelven problemas opuestos: una pregunta al DNS y la otra lo ignora para encontrar lo que el DNS nunca publicó"
Fecha de actualización: 2026-12-15
Nota previa: "[[19 - Fuzzing de parámetros y valores]]"
Nota siguiente: "[[21 - Filtrado de la salida de fuzzing]]"
Area: "[[Reconocimiento Web.base|Reconocimiento Web]]"
---

Fuzzear el **host** son en realidad dos técnicas con nombres parecidos y propósitos opuestos. Confundirlas es el error más común del recon, porque cada una encuentra exactamente lo que la otra no puede.

| | Fuzzing de **vhost** | Fuzzing de **subdominio** |
| - | - | - |
| Qué varía | La cabecera `Host` de la petición | El nombre que se **resuelve** por DNS |
| A quién pregunta | Solo al servidor web, en una IP fija | Al resolutor DNS |
| Qué encuentra | <mark style="background: #FFB86CA6;">Hosts que **no están en DNS**</mark> | Hosts publicados en DNS |
| Falso positivo típico | El vhost por defecto responde a todo | Comodín DNS (`*.target.com`) |

<mark style="background: #8000E1A6;">El fuzzing de vhost es el que aporta lo que ninguna otra fuente da</mark>: un `staging.target.com` que nunca se publicó en DNS pero que el Apache de producción sigue sirviendo por su `ServerName` es invisible para los [[07 - Certificate Transparency logs|CT logs]], para `subfinder` y para cualquier fuente pasiva. Solo aparece preguntándole al servidor directamente.

# Vhost: el problema de la línea base

El servidor web devuelve su **vhost por defecto** ante cualquier `Host` que no reconozca. Sin filtrar, el resultado son miles de `200`:

```shell-session
# Línea base: ¿qué responde a un Host que seguro no existe?
$ curl -s -o /dev/null -w "%{http_code} %{size_download}\n" \
    -H "Host: zzz-no-existe-zzz.target.com" http://203.0.113.10/
200 10918

# Ahora sí, filtrando esa respuesta
$ ffuf -u http://203.0.113.10/ -H "Host: FUZZ.target.com" \
       -w /usr/share/seclists/Discovery/DNS/subdomains-top1million-20000.txt \
       -fs 10918
```

> [!warning]+ Cuando el tamaño de la respuesta por defecto varía
> Si el vhost por defecto es una página con *timestamp*, token CSRF o un ID de petición, `-fs` no sirve: cada respuesta mide distinto. Tres salidas, por orden de preferencia:
> 1. **`-fr`** sobre una cadena fija del cuerpo (`-fr 'Welcome to nginx'`).
> 2. **`-ac -acs advanced`**, la autocalibración de `ffuf`. <mark style="background: #FFB8EBA6;">Funciona también sobre la cabecera `Host`</mark>, no solo sobre rutas.
> 3. **`-fw`**, filtrar por número de palabras: un ID numérico cambia el tamaño pero no el recuento de palabras.
>
> Y un cuarto caso que confunde: si el vhost por defecto **redirige** (`301` a `www`), el filtro no va sobre el tamaño sino sobre el destino del `Location`.

Un detalle que ahorra una pasada entera: prueba los dos niveles. `FUZZ.target.com` encuentra subdominios, pero <mark style="background: #FF5582A6;">el `Host` que sirve el panel interno a veces no es un subdominio sino un nombre plano</mark> (`intranet`, `jira`, `grafana`, `localhost`, la IP misma, o un `.internal`/`.local`). Merece una segunda ejecución con `-H "Host: FUZZ"` sin sufijo.

```shell-session
$ ffuf -u http://203.0.113.10/ -H "Host: FUZZ" -w nombres-internos.txt -fs 10918
```

Con `gobuster` el equivalente es el modo `vhost`, y el flag que hay que recordar es `--append-domain`, que construye el `Host` completo concatenando el dominio base a cada palabra:

```shell-session
$ gobuster vhost -u http://target.com:81 -w common.txt --append-domain
```

# Subdominio: el problema del comodín

El modo DNS resuelve cada candidato, así que solo aparece lo que tiene registro. El fallo aquí es el contrario: <mark style="background: #FF5582A6;">un comodín `*.target.com` hace que **todo** resuelva</mark>, y una lista de 20.000 palabras produce 20.000 "hallazgos".

La comprobación va **antes** que el escaneo, y es un comando:

```shell-session
$ dig +short zzz-no-existe-zzz.target.com
203.0.113.50        # ← hay comodín
```

Si hay comodín, quedan tres caminos: anotar la IP del comodín y descartar todo lo que resuelva a ella; usar una herramienta que lo detecte sola (`puredns` filtra comodines por diseño, con resolutores propios); o abandonar la fuerza bruta DNS y apoyarse en fuentes pasivas y en el fuzzing de vhost.

```shell-session
$ gobuster dns --domain target.com -w subdomains-top1million-20000.txt
```

> [!warning]+ El flag del dominio en `gobuster dns`
> El dominio se pasa con `--domain` (abreviado `-d`), pero `gobuster` tiene también un flag global `--delay` que en algunas *builds* 3.x reclamaba el corto `-d` y provocaba un choque. <mark style="background: #FFB8EBA6;">Usa siempre el largo `--domain`</mark> y confirma con `gobuster dns --help` en la versión que tengas. (El `--do` que circula por algunos apuntes no existe.)

# Cuándo usar cuál

```text
¿Tienes la IP del servidor y quieres lo que no está publicado?   → vhost
¿Quieres el inventario de nombres publicados del dominio?        → subdominio (y mejor pasivo)
¿Un CDN delante y todo resuelve a la misma IP?                   → vhost contra el ORIGEN, no contra el CDN
¿Comodín DNS detectado?                                          → olvida la fuerza bruta DNS, ve a vhost
```

La tercera línea es la que más rinde y la que casi nadie hace: <mark style="background: #FFB86CA6;">fuzzear vhosts contra la IP de origen real</mark> —la que se obtiene por los métodos de [[28 - Origen real tras WAF, CDN y balanceadores|descubrimiento de origen]]— destapa los entornos internos que el CDN nunca expone. Contra la IP del CDN el mismo escaneo no devuelve nada útil, porque el CDN responde por configuración y no por `ServerName`.

El orden sensato en un objetivo real: primero las fuentes pasivas de [[05 - Enumeración de subdominios|enumeración de subdominios]] (gratis, sin tocar al objetivo), luego la [[06 - Fuerza bruta de subdominios|fuerza bruta DNS]] si no hay comodín, y por último el fuzzing de vhost contra cada IP que hayas descubierto. Las tres fuentes se solapan poco, y esa es la razón de usar las tres.

> [!info]+ Fuentes
> - [ffuf — README](https://github.com/ffuf/ffuf) (filtros y autocalibración aplicables a cabeceras) · [gobuster](https://github.com/OJ/gobuster) (modos `vhost` y `dns`)
> - [RFC 9110 §7.2 — Host and :authority](https://www.rfc-editor.org/rfc/rfc9110#field.host) (por qué el servidor elige el sitio por esta cabecera)
> - El concepto base de vhost, en [[08 - Virtual Hosts]]

Todas las técnicas de este bloque generan ruido. Lo que decide si sirve de algo es el filtrado: [[21 - Filtrado de la salida de fuzzing]].
