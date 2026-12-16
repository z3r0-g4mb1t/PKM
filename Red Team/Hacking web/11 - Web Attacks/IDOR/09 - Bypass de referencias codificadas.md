---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - IDOR
Descripción: "Reconstruir la receta que produce una referencia opaca, y las tres formas en que una referencia correctamente firmada sigue fallando"
Fecha de actualización: 2026-12-11
Nota previa: "[[08 - Enumeración masiva de IDOR]]"
Nota siguiente: "[[10 - IDOR en APIs inseguras]]"
Area: "[[IDOR.base|IDOR]]"
---
Cuando la referencia llega hasheada o codificada, el ataque deja de ser "incrementa el número" y pasa a ser <mark style="background: #ADCCFFA6;">reconstruir la receta que la produce</mark>. Y la receta casi siempre está al alcance, porque alguien tuvo que calcularla —y con frecuencia la calculó en el navegador.

# El escenario

En *Contracts* del *Employee Manager*, descargar un contrato lanza un `POST` a `download.php` con:

```php
contract=cdd96d3cc73d1dbdaffa03cc6cd7339b
```

32 caracteres hex: `MD5`. Un hash es de un solo sentido, así que no se "decodifica": el ataque es **adivinar la preimagen** y comparar. El primer candidato obvio no funciona:

```shell-session
$ echo -n 1 | md5sum
c4ca4238a0b923820dcc509a6f75849b  -
```

No coincide. Si el valor hasheado fuera único e impredecible, esto sería una *Secure* Direct Object Reference y el camino estaría cerrado. El fallo está en otro sitio.

# El fallo: la receta vive en el front-end

El enlace llama a `javascript:downloadContract('1')`:

```javascript
function downloadContract(uid) {
    $.redirect("/download.php", {
        contract: CryptoJS.MD5(btoa(uid)).toString(),
    }, "POST", "_self");
}
```

<mark style="background: #ADCCFFA6;">La receta es `md5(base64(uid))`</mark>. Se reproduce en una línea:

```shell-session
$ echo -n 1 | base64 -w 0 | md5sum
cdd96d3cc73d1dbdaffa03cc6cd7339b  -
```

<mark style="background: #FF5582A6;">Coincide</mark>: la referencia vuelve a ser enumerable.

> [!warning]+ `-n` y `-w 0` no son cosmética
> `echo -n` evita el salto de línea final y `base64 -w 0` evita que `base64` parta la salida en líneas de 76 caracteres. <mark style="background: #FFB8EBA6;">Si hasheas un `\n` de más, el digest cambia por completo</mark> y concluirás que la receta es otra. Es el fallo que más veces hace abandonar un ataque de hashing que sí era viable. En `printf '%s'` no existe el problema.

El barrido completo:

```bash
#!/bin/bash
for i in $(seq 1 10); do
    h=$(printf '%s' "$i" | base64 -w 0 | md5sum | cut -d' ' -f1)
    printf 'uid=%s hash=%s -> %s\n' "$i" "$h" \
      "$(curl -s -o /dev/null -w '%{http_code} %{size_download}' -X POST -d "contract=$h" http://target/download.php)"
done
```

# Reconstruir la receta sin ver el código

Cuando el cálculo es del servidor, se deduce probando recetas contra **tus propios** objetos, cuyos valores de entrada conoces. Es el mismo principio de usar la propia cuenta como oráculo.

| Paso | Qué hacer |
| - | - |
| 1 | Identifica el algoritmo por longitud y charset: 32 hex → MD5 · 40 → SHA-1 · 64 → SHA-256 · 43–44 con `=` → base64 de 32 bytes |
| 2 | Consigue **dos o tres** referencias tuyas con sus valores de entrada conocidos (crea objetos nuevos a propósito) |
| 3 | Prueba el catálogo de recetas contra esos pares conocidos |
| 4 | Con la receta confirmada, calcula la de un objeto ajeno |

Catálogo de recetas, ordenado por frecuencia real:

```text
md5(id)                      sha1(id)                sha256(id)
md5(base64(id))              md5(str(id))            md5(id + "")
md5(tipo + "_" + id)         md5(nombre_fichero)     md5(email)
md5(id + sal_corta)          md5(sal_corta + id)     crc32(id)
base64(id)                   base64(tipo:id)         hex(id)
md5(md5(id))                 sha1(base64(id))        md5(uuid_usuario + id)
```

> [!important]+ CyberChef y la operación *Magic*
> Reconstruir cadenas de transformación a mano es lento. [CyberChef](https://gchq.github.io/CyberChef/) tiene una operación llamada **Magic** que, dada una cadena, prueba automáticamente árboles de decodificación y te dice cuál produce algo con sentido. <mark style="background: #FFB86CA6;">Para encoding anidado (`base64` de `hex` de `URL-encoded`) resuelve en segundos lo que a mano son veinte minutos</mark>.
>
> Con hashes no sirve —no hay nada que decodificar—, pero sí para el otro lado: construir la receta candidata (`To Base64` → `MD5`) y compararla con tu referencia conocida en el mismo panel.

Si los hashes se calculan sobre un valor **de verdad** impredecible y generado en servidor, esta vía se cierra. Y entonces aparece la pregunta interesante.

# Cuando la referencia está bien firmada

<mark style="background: #ADCCFFA6;">La defensa correcta no es hashear el ID: es firmarlo con una clave del servidor</mark> —un `HMAC`— de modo que el cliente no pueda producir una referencia válida para un objeto que no le corresponde. Es lo que hacen las URLs pre-firmadas de S3 y los enlaces de descarga temporales.

Sigue habiendo tres formas de que falle, y las tres son hallazgos reales:

| Fallo | Cómo se detecta | Por qué ocurre |
| - | - | - |
| **La clave está en el cliente** | Buscar en el bundle JS: `secret`, `hmac`, `signWith`, claves en variables de entorno expuestas por el bundler | Un `NEXT_PUBLIC_*` o un `.env` empaquetado por error |
| **La firma no cubre todos los parámetros** | Añadir un parámetro extra sin tocar la firma, y ver si surte efecto | La firma se calculó sobre un subconjunto "lo importante" |
| **Es `hash(secreto‖mensaje)`, no HMAC** | El mensaje firmado es estructurado (`uid=1&role=user`) y el digest es MD5/SHA-1/SHA-2 | <mark style="background: #FF5582A6;">Vulnerable a **length extension**</mark>: se puede añadir al mensaje sin conocer el secreto |

La tercera merece la explicación completa porque es la menos conocida. En las funciones de la familia Merkle–Damgård (MD5, SHA-1, SHA-256), el digest **es el estado interno** al terminar. Si el servidor firma con `md5(secreto || datos)` y te entrega el digest, puedes retomar ese estado y seguir hasheando: <mark style="background: #8000E1A6;">obtienes una firma válida de `datos || relleno || lo_tuyo` sin conocer nunca el secreto</mark>. Herramientas: `hash_extender`, `hashpump`.

El límite práctico: solo puedes **añadir** al final, no cambiar lo que ya hay. Sirve cuando el mensaje firmado es una cadena de parámetros y el parser se queda con el último valor duplicado — entonces añadir `&role=admin` gana. <mark style="background: #FFB8EBA6;">`HMAC` no es vulnerable a esto</mark>, por eso es la construcción correcta; si ves `md5(secret+data)` en una revisión de código, es un hallazgo por sí solo.

# Lecciones

- <mark style="background: #8000E1A6;">Codificar o hashear la referencia no es control de acceso</mark>: dificulta la enumeración y nada más. La comprobación de propiedad sigue haciendo falta.
- **Nunca calcular la referencia en el cliente.** Se genera en servidor al crear el objeto y se almacena. Detalle en [[12 - Detección, evasión y prevención de IDOR|prevención]].
- Este caso concreto es *function disclosure*: lógica sensible expuesta en JavaScript. Es también un vector de [[07 - Identificación de IDORs|reconocimiento]] — minar los `.js` buscando cómo se construyen las referencias paga en cualquier objetivo.

El siguiente nivel es el IDOR que no lee sino que **ejecuta**: [[10 - IDOR en APIs inseguras]].

> [!info]+ Fuentes de referencia
> - [PortSwigger — IDOR](https://portswigger.net/web-security/access-control/idor)
> - [CyberChef](https://gchq.github.io/CyberChef/) (GCHQ) — reconstruir cadenas de encoding; operación *Magic*.
> - [RFC 2104 — HMAC](https://datatracker.ietf.org/doc/html/rfc2104) — por qué la construcción con clave interna y externa evita la extensión de longitud.
> - [hash_extender](https://github.com/iagox86/hash_extender) (Ron Bowes) — explotación práctica de length extension.
> - HTB Academy — *Web Attacks* (módulo base, 2021)
