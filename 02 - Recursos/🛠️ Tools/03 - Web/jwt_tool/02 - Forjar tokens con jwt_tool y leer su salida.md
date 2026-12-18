---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Authentication
Descripción: "Manipular claims, crackear el secreto y re-firmar con jwt_tool, más los fallos de ejecución que hacen parecer invulnerable a un objetivo que no lo es"
Fecha de actualización: 2026-12-17
Nota previa: "[[01 - Los modos de jwt_tool - análisis, escaneo y explotación]]"
Nota siguiente:
Area: "[[jwt_tool.base|jwt_tool]]"
---

Cuando el escaneo ha marcado un camino, toca construir el token que demuestra el impacto. <mark style="background: #ADCCFFA6;">Aquí `jwt_tool` sustituye a jwt.io y CyberChef, y con ventaja: no hay que pegar un secreto en una web de terceros ni pelearse con el formato de la clave</mark>.

# Manipular y re-firmar

Tres flags gobiernan la edición del token:

| Flag | Qué hace |
| - | - |
| `-T` | Modo *tampering* **interactivo**: lista los claims y pregunta cuál cambiar |
| `-I` | Inyección no interactiva, para scripts |
| `-pc` / `-pv` | *Payload claim* y *payload value*: el claim del cuerpo y su valor nuevo |
| `-hc` / `-hv` | Lo mismo para el **header** (`kid`, `jku`, `alg`) |
| `-S <alg>` | Firma el resultado con el algoritmo indicado |
| `-p` / `-pr` | El secreto HMAC, o la clave privada para algoritmos asimétricos |

```shell-session
# Interactivo: el camino cómodo cuando exploras
$ python3 jwt_tool.py <JWT> -T

# No interactivo: cambiar un claim y firmar con el secreto conocido
$ python3 jwt_tool.py <JWT> -I -pc isAdmin -pv true -S hs256 -p 'rayruben1'

# Varios claims a la vez: se repiten los pares
$ python3 jwt_tool.py <JWT> -I -pc role -pv admin -pc sub -pv 1 -S hs256 -p 'secreto'

# Tocar el header, por ejemplo para un kid inyectado
$ python3 jwt_tool.py <JWT> -I -hc kid -hv "../../../../../dev/null" -S hs256 -p ""
```

<mark style="background: #FFB8EBA6;">`-pv true` escribe el booleano `true`, no la cadena `"true"`</mark>, y eso importa: un backend que compruebe `isAdmin === true` en JavaScript rechaza la cadena. Si necesitas forzar el tipo contrario, el modo interactivo `-T` lo permite explícitamente.

Dos detalles que el `--help` menciona de pasada y que amplían bastante lo que se puede hacer:

- **`-pc`, `-pv`, `-hc`, `-hv` y `-rh` son repetibles** (`action="append"` en el código), de ahí que el ejemplo de arriba con dos pares funcione.
- <mark style="background: #FFB86CA6;">**`-pv` acepta un fichero con valores**</mark>, no solo un valor suelto: *"Value (or file containing values) to inject into tampered payload claim"*. Combinado con `-t`, eso convierte la herramienta en un fuzzer del claim — útil para barrer identificadores de usuario en un `sub` o probar una lista de roles sin montar un bucle externo.

# Crackear el secreto

```shell-session
# Con la lista que trae la herramienta: secretos por defecto de frameworks y tutoriales
$ python3 jwt_tool.py <JWT> -C -d jwt-common.txt

# Con una wordlist grande
$ python3 jwt_tool.py <JWT> -C -d /usr/share/wordlists/rockyou.txt
```

El orden correcto es ese: <mark style="background: #FFB86CA6;">`jwt-common.txt` primero, siempre</mark>. Contiene los secretos que aparecen en la documentación de los frameworks (`secret`, `your-256-bit-secret`, `changeme`), y esos son los que de verdad se encuentran en producción, porque alguien copió el ejemplo y nunca lo cambió. Una pasada de `rockyou` entero tarda mucho más y acierta menos.

Para espacios grandes, `jwt_tool` no es la herramienta: `hashcat -m 16500` aprovecha la GPU y va órdenes de magnitud más rápido. La división sensata es `jwt_tool -C` para la comprobación rápida y `hashcat` cuando haga falta fuerza bruta de verdad.

# Reproducir una petición compleja

Cuando el endpoint necesita varias cabeceras, cookies y un cuerpo concreto, reconstruirlo con `-rh` y `-rc` es tedioso y propenso a error. <mark style="background: #8000E1A6;">`-r` acepta un fichero con la petición HTTP **cruda**</mark>, tal como se copia desde Burp con *Copy to file*:

```shell-session
$ python3 jwt_tool.py -r peticion.txt -M at -cv "htb-stdnt" -rt 5
```

Es el modo que conviene usar siempre que la aplicación sea mínimamente compleja, y evita la clase de fallo más común: que el escaneo falle porque faltaba una cabecera `X-Requested-With` o un `Content-Type`, y concluir que el objetivo no es vulnerable.

Los demás flags de transporte:

| Flag | Para qué |
| - | - |
| `-rh "Cabecera: valor"` | Añade una cabecera; repetible |
| `-rc "k=v; k2=v2"` | Cookies |
| `-pd "a=1&b=2"` | Cuerpo del `POST` |
| `-np` | Salta el proxy de `jwtconf.ini` |
| `-nr` | No sigue redirecciones |
| `-b` | Salida *bare*: solo el token, para encadenar en scripts |

`-b` es el que convierte la herramienta en una pieza de automatización:

```shell-session
$ TOKEN=$(python3 jwt_tool.py "$JWT" -I -pc role -pv admin -S hs256 -p "$SECRET" -b)
$ curl -s -H "Authorization: Bearer $TOKEN" https://target.htb/api/admin
```

# Los seis fallos que hacen parecer invulnerable a un objetivo que no lo es

<mark style="background: #FF5582A6;">Casi todos los "no funciona" de `jwt_tool` son errores de ejecución, no defensas del servidor</mark>. Por frecuencia:

1. **No se puso `-cv`.** El escaneo no distingue el éxito del fallo y todo parece igual. Es el error número uno.
2. **Falta el punto final en `alg:none`.** Un token sin firma sigue siendo `header.payload.` — con el tercer punto. Muchos parsers rechazan por malformado y el resultado se confunde con "no acepta `none`".
3. **El `kid` del JWKS no coincide.** El valor por defecto de `jwks_kid` es el literal `jwt_tool`; si el servidor busca la clave por `kid`, hay que hacerlos coincidir o el ataque de `jku` falla por una razón que no es la allow-list.
4. **El formato del PEM en la confusión de algoritmos.** Un salto de línea final de más o de menos cambia el HMAC y la firma no cuela. Hay que probar con y sin, y X.509 frente a PKCS#1.
5. **`httplistener` vacío.** Las comprobaciones fuera de banda no se ejecutan y la herramienta lo dice en una línea fácil de pasar por alto. Toda una clase de vulnerabilidad queda sin probar.
6. **La sesión murió a mitad del escaneo.** Si los *persistence checks* del playbook fallan, los resultados posteriores no valen nada. Hay que reautenticarse y repetir con `-rt` más bajo.

> [!warning]+ Qué no hace `jwt_tool`
> No valida la lógica de negocio: que el token forje `isAdmin: true` no significa que la aplicación conceda privilegios por ese claim. <mark style="background: #FFB8EBA6;">La herramienta demuestra que puedes firmar lo que quieras; qué consigues con ello se comprueba a mano</mark> contra los endpoints privilegiados.
>
> Tampoco cubre la **revocación**: un JWT perfectamente firmado y no revocable tras el logout o el cambio de contraseña es un hallazgo frecuente que ningún modo de escaneo detecta, porque no es un fallo de firma. Esa prueba está en [[10 - Ataques a tokens de sesión|la nota de sesión]] y se hace con Repeater, no con esto.

> [!info]+ Fuentes
> - [`jwt_tool` (ticarpi)](https://github.com/ticarpi/jwt_tool) · [wiki: Forging a new token](https://github.com/ticarpi/jwt_tool/wiki/Forging-a-new-JWT)
> - Flags y su semántica leídos del `argparse` de `jwt_tool.py` en `master`; el valor por defecto `jwks_kid = jwt_tool` procede de la función que construye `jwtconf.ini`.
