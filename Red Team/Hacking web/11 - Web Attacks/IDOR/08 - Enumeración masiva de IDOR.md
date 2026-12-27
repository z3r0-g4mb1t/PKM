---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - IDOR
Descripción: "Convertir un acceso puntual en impacto demostrable: el oráculo de hit válido, los barridos que no son secuenciales y dónde parar"
Fecha de actualización: 2026-12-11
Nota previa: "[[07 - Identificación de IDORs]]"
Nota siguiente: "[[09 - Bypass de referencias codificadas]]"
Area: "[[IDOR.base|IDOR]]"
---
Un IDOR sobre un objeto es un hallazgo; un IDOR sobre **todos** los objetos es el impacto que se reporta. <mark style="background: #FFB86CA6;">El salto entre los dos es la enumeración</mark>, y el problema real no es lanzar peticiones sino distinguir un acierto de ruido en diez mil respuestas que devuelven `200`.

# El escenario

App *Employee Manager*, sesión con `uid=1`. La vista *Documents* va a `/documents.php?uid=1` y lista ficheros con nombres predecibles:

```html
/documents/Invoice_1_09_2021.pdf
/documents/Report_1_10_2021.pdf
```

El nombre lleva el `uid` y la fecha, así que ya hay un **IDOR de ficheros estáticos** por sí solo. Pero la vía buena es el parámetro: con `?uid=2` la página se ve idéntica y los enlaces son otros.

```html
/documents/Invoice_2_08_2020.pdf
/documents/Report_2_12_2020.pdf
```

> [!warning]+ El error que invalida la prueba
> Asumir que "la página no ha cambiado, luego sigue mostrando lo mío". <mark style="background: #FF5582A6;">Un IDOR silencioso devuelve `200 OK` con datos ajenos y sin ningún mensaje</mark>. Lo que cambia es el contenido, no el envoltorio: compara tamaño de respuesta, enlaces y campos del JSON, nunca el aspecto visual.

# El oráculo: qué cuenta como acierto

Antes del barrido hay que definir la señal, o el resultado es inservible. En orden de fiabilidad:

| Oráculo | Cuándo sirve | Cómo se aplica |
| - | - | - |
| **Diff contra tu línea base** | Casi siempre | Guarda tu propia respuesta y quédate con las que difieren |
| **Un campo extraído** | Cuando la respuesta trae un dato identificativo | *Grep-Extract* del nombre, el correo o la ruta del fichero |
| **Longitud de respuesta** | Respuestas de tamaño variable | `-fs` / `-ms` en `ffuf`, ordenar por longitud en Intruder |
| **Código de estado** | <mark style="background: #FFB8EBA6;">Raramente</mark> | Muchos IDOR responden `200` a todo, incluidos los IDs inexistentes |
| **Tiempo de respuesta** | Cuando el objeto existe pero no se devuelve | Una consulta que encuentra algo tarda más que una que no |

<mark style="background: #8000E1A6;">El oráculo bueno extrae un dato, no cuenta bytes</mark>: te deja con una tabla de "ID → a quién pertenece", que es exactamente lo que va en el informe.

```shell-session
$ curl -s "http://target/documents.php?uid=3" | grep -oP "\/documents.*?\.pdf"
/documents/Invoice_3_06_2020.pdf
/documents/Report_3_01_2020.pdf
```

El regex *non-greedy* aísla las rutas. Con eso, el barrido completo cabe en un bucle:

```bash
#!/bin/bash
url="http://target"
for i in $(seq 1 10); do
    for link in $(curl -s -b "session=$COOKIE" "$url/documents.php?uid=$i" | grep -oP "\/documents.*?\.pdf"); do
        echo "uid=$i -> $link"
    done
done
```

Nota el `echo` en lugar del `wget` del material original: <mark style="background: #FF5582A6;">para el informe necesitas la **prueba de acceso**, no una copia de los datos ajenos</mark>. Descargar miles de documentos privados de usuarios reales es, en la mayoría de programas, una violación del scope que convierte un hallazgo pagado en una expulsión. Lo retomo al final.

# Barridos que no son `1..N`

| Forma del ID | Estrategia |
| - | - |
| Secuencial | `seq 1 10000` directo, con rate limit |
| Secuencial con huecos | Barre el rango completo; los huecos son objetos borrados, no un obstáculo |
| Compuesto (`2024-00123`) | Genera el patrón con `seq` y `printf`, no con una wordlist |
| Timestamp o *snowflake* | Acota por fecha conocida y barre el rango de milisegundos |
| Numérico corto pero no ordinal | Wordlist de IDs **recolectados** de respuestas y JS, no generada |
| `UUID` v4 | <mark style="background: #FFB8EBA6;">No se enumera</mark>: cosecha identificadores ([[07 - Identificación de IDORs\|nota 07]]) |
| `UUID` v1 | Contiene timestamp y MAC: el espacio se reduce muchísimo si conoces la hora de creación |

La última fila merece atención porque se pasa por alto: <mark style="background: #FF5582A6;">un `UUID` v1 no es aleatorio</mark>. Si una aplicación los usa como identificador de objeto y puedes estimar cuándo se creó el objeto, el espacio de búsqueda deja de ser astronómico. Detectarlo es trivial: el dígito que marca la versión es el primero del tercer grupo (`...-1xxx-...`).

# Las herramientas, con los flags que importan

```shell-session
# Barrido con calibración automática y filtro por tamaño
$ ffuf -w <(seq 1 5000) -u "http://target/documents.php?uid=FUZZ" \
    -b "session=$COOKIE" -mc all -ac -fs 1234 -rate 20 -o idor.json -of json

# Extraer el dato que prueba el acceso, no solo contar
$ ffuf -w <(seq 1 5000) -u "http://target/api/user/FUZZ" -b "session=$COOKIE" \
    -mr "\"email\":" -mc 200 -rate 20
```

| Flag | Para qué |
| - | - |
| `-ac` | Calibra contra respuestas falsas: imprescindible si la app responde `200` a todo |
| `-fs N` / `-ms N` | Filtra o exige un tamaño concreto: la línea base contra la que comparas |
| `-mr "regex"` | <mark style="background: #FF5582A6;">Coincide en el **cuerpo**</mark>: el oráculo bueno, no el estado |
| `-rate 20` | Límite de peticiones por segundo. No es opcional en un programa real |
| `-o out.json -of json` | Guarda el resultado: la evidencia del informe |

En **Burp Intruder**, el equivalente del `-mr` es *Grep – Extract*: marcas el fragmento de la respuesta que contiene el dato identificativo y Intruder añade una columna con su valor por cada ID probado. El resultado es directamente la tabla del informe.

Para **endpoints de lote y GraphQL** el barrido es distinto y mucho más eficiente: en vez de N peticiones, una con N identificadores.

```json
{ "ids": [1,2,3,4,5,6,7,8,9,10] }
```

<mark style="background: #8000E1A6;">Eso además esquiva el rate limiting por completo</mark>, porque es una sola petición. En GraphQL, el aliasing logra lo mismo pidiendo el mismo campo muchas veces con alias distintos; está en [[05 - BOLA e IDOR en GraphQL]].

# Dónde parar

> [!danger]+ El límite que distingue un informe de un incidente
> La enumeración masiva de un IDOR sobre datos reales es, técnicamente, una filtración de datos en curso. Las reglas que conviene aplicar:
> - **Para en cuanto tengas la prueba.** Dos o tres objetos ajenos demuestran la vulnerabilidad igual de bien que diez mil, y <mark style="background: #FF5582A6;">el triador no necesita más</mark>.
> - **No descargues ni almacenes datos personales ajenos.** Registra que el acceso fue posible —el ID, el código, un campo recortado— y borra el resto.
> - **Usa cuentas tuyas como víctima** siempre que el programa lo permita: dos cuentas propias prueban el IDOR sin tocar a nadie.
> - **Si demuestras el alcance, hazlo por conteo**, no por contenido: "los IDs 1–5000 responden con datos de usuarios distintos" es una frase, no un volcado.
> - Y con rate limiting: un barrido agresivo puede degradar el servicio, lo que es un problema aparte y peor.

Si las referencias no están en claro sino codificadas o hasheadas, el bypass está en [[09 - Bypass de referencias codificadas]].

> [!info]+ Fuentes de referencia
> - [PortSwigger — IDOR](https://portswigger.net/web-security/access-control/idor)
> - [ffuf wiki](https://github.com/ffuf/ffuf/wiki) — `-ac`, `-mr`, `-rate` y formatos de salida.
> - [RFC 9562 — UUID](https://datatracker.ietf.org/doc/html/rfc9562) — por qué la v1 lleva timestamp y la v4 no.
> - [PortSwigger — Burp Intruder: Grep extract](https://portswigger.net/burp/documentation/desktop/tools/intruder/configure-attack/settings)
> - HTB Academy — *Web Attacks* (módulo base, 2021)
