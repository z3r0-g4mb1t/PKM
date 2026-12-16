---
tags:
  - Web/Red-Team
  - Command-Injection
  - Introduccion
  - Tipo/Introduccion
Descripción: "Ejecución de comandos del SO desde una entrada web: los sinks por lenguaje, la distinción crítica entre invocar una shell o no, y dónde sobrevive la clase en 2026"
Fecha de actualización: 2026-12-11
Nota previa:
Nota siguiente: "[[01 - Detección de Command Injection]]"
Area: "[[Command Injection.base|Command Injection]]"
---
Una `command injection` es, junto a la deserialización insegura, la vulnerabilidad web de mayor impacto inmediato: <mark style="background: #ADCCFFA6;">permite ejecutar comandos del sistema operativo directamente en el servidor back-end</mark>. No se trata de leer un fichero ajeno o robar una sesión —<mark style="background: #FF5582A6;">se trata de obtener una shell</mark>. En la práctica equivale a `Remote Code Execution`: <mark style="background: #FFB86CA6;">el control del servidor y el pivote a la red interna</mark>.

El patrón es siempre el mismo: una <mark style="background: #FF5582A6;">aplicación toma entrada del usuario y la usa para construir un comando que pasa a una shell del sistema</mark> (`/bin/sh`, `bash`, `cmd.exe`, `PowerShell`). Si esa entrada no se sanea, se rompen los límites del comando previsto.

> [!example]+ Caso real — Polyvore/Yahoo ImageMagick (ImageTragick) · 2.000 $
> Tras las CVE de ImageMagick de abril de 2016 (su *delegate* invoca la shell según el **contenido** del fichero, no la extensión), Ben Sadeghipour creó un fichero MVG disfrazado de `.jpg` que ejecutaba `id` entre backticks y hacía `curl` de la salida a su listener. Subirlo como "imagen" a Polyvore hizo que ImageMagick lo procesara → **RCE**. **Lección**: las <mark style="background: #FFB86CA6;">CVE públicas de librerías son la vía rápida en sitios sin parchear</mark> — reproduce el exploit en tu propio servidor antes de dispararlo contra el objetivo.

# Las tres clases que se confunden

Antes de nada, distinguir tres cosas que se mezclan en los informes y que tienen remediaciones distintas:

| Clase | Qué inyectas | Ejemplo de sink |
| - | - | - |
| **OS command injection** | Comandos del sistema, vía metacaracteres de shell | `system("ping " . $ip)` |
| **Code injection** | Código del lenguaje de la aplicación | `eval($entrada)`, `exec()` de Python |
| <mark style="background: #FFB8EBA6;">**Argument injection**</mark> | **No** un comando nuevo: opciones extra del binario que ya se ejecuta | `exec(['curl', $url])` con `$url = "-o/tmp/x"` |

<mark style="background: #FF5582A6;">La tercera es la que más se pasa por alto y la que sobrevive a la defensa estándar</mark>: pasar los argumentos como array elimina la shell y por tanto los metacaracteres, pero no impide que tu dato se interprete como una **opción** del programa. Tiene su propia nota: [[11 - Argument injection]].

# La causa raíz: funciones que invocan una shell

<mark style="background: #ADCCFFA6;">Todos los lenguajes ofrecen funciones para ejecutar comandos del SO</mark>, y su uso es legítimo (lanzar `ImageMagick`, convertir un PDF, llamar a `git`). El problema nace al concatenar entrada de usuario en el argumento. Los *sinks* que hay que buscar en una auditoría de código:

| Lenguaje | Sinks peligrosos | ¿Shell intermedia? |
| - | - | - |
| **PHP** | `system`, `exec`, `shell_exec`, `passthru`, `popen`, `proc_open`, `` `backticks` `` | Sí, siempre |
| **Node.js** | `child_process.exec`, `execSync` | **Sí** |
| | `child_process.spawn`/`execFile` con `shell: true` | Sí (por la opción) |
| **Python** | `os.system`, `os.popen`, `subprocess.*` con `shell=True` | Sí |
| **Java** | `Runtime.getRuntime().exec()`, `ProcessBuilder` | <mark style="background: #FFB8EBA6;">**No** — ver el matiz abajo</mark> |
| **Ruby** | `system`, `exec`, `` `backticks` ``, `%x[]`, `open("\|...")` | Sí |
| **Go** | `exec.Command("sh", "-c", ...)` | Sí (explícita) |
| **Perl** | `system`, `exec`, `` `backticks` ``, `open` con pipe | Depende de la forma de llamada |

<mark style="background: #ADCCFFA6;">El denominador común peligroso es invocar una shell intermedia</mark> (`sh -c`, `shell: true`). Cuando el lenguaje ejecuta el binario directamente con los argumentos en un array —`execve` sin shell—, los metacaracteres pierden su poder.

> [!warning]+ El matiz de Java, que invierte la intuición
> `Runtime.exec(String)` **no** lanza una shell: parte la cadena por espacios con un `StringTokenizer` y ejecuta el primer token como programa con el resto como argumentos. Consecuencias que sorprenden en las dos direcciones:
> - <mark style="background: #FF5582A6;">Inyectar `; whoami` **no funciona**</mark>: el `;` llega a `ping` como un argumento más, no lo interpreta nadie. Mucha gente concluye "no es vulnerable" aquí y se equivoca.
> - Pero el **troceo por espacios sí funciona**: con `ping -c 1 <entrada>`, una entrada de `127.0.0.1 -f` añade una opción, y en el caso general puedes inyectar **argumentos arbitrarios** — es [[11 - Argument injection|argument injection]], no command injection.
> - Y si la aplicación llama explícitamente a la shell —`Runtime.exec(new String[]{"/bin/sh","-c", cmd})`, que es un patrón habitual precisamente para poder usar pipes y redirecciones— vuelve a ser command injection de libro.
>
> Al auditar Java hay que leer **cómo** se construye la llamada, no solo que exista un `exec`.

## El mismo fallo en dos lenguajes

```php
<?php
if (isset($_GET['filename'])) {
    system("touch /tmp/" . $_GET['filename'] . ".pdf");   // filename=x;whoami
}
?>
```

```javascript
app.get("/createfile", function (req, res) {
  child_process.exec(`touch /tmp/${req.query.filename}.txt`);   // exec → /bin/sh -c
});
```

<mark style="background: #FFB8EBA6;">El lenguaje cambia, la técnica de explotación no</mark>: los dos se explotan con los mismos [[02 - Operadores de inyección de comandos|operadores]]. Y esto no es exclusivo de aplicaciones web: cualquier binario o *thick client* que pase entrada sin sanear a una función de ejecución es igual de vulnerable.

# Dónde sobrevive la clase en 2026

Las inyecciones son el riesgo nº 5 del OWASP Top 10 ([`A05:2025-Injection`](https://owasp.org/Top10/2025/A05_2025-Injection/)), tras encabezar la lista en 2017 y ser la nº 3 en 2021. <mark style="background: #FFB8EBA6;">El descenso no significa que sean raras: significa que los frameworks las mitigan por defecto</mark>, así que cuando aparecen están en el código que se salió del framework. Eso es un mapa de donde buscar:

| Superficie | Por qué |
| - | - |
| **Appliances de red y seguridad** | CGIs y binarios propietarios; el caso [CVE-2024-3400](https://nvd.nist.gov/vuln/detail/CVE-2024-3400) de PAN-OS |
| **Dispositivos IoT y routers** | Shell omnipresente, a menudo como `root` |
| **Procesadores de ficheros** | `ImageMagick`, `ffmpeg`, `ExifTool` (CVE-2021-22205 de GitLab), convertidores de PDF |
| **Paneles de DevOps** | Wrappers de `git`, `docker`, `kubectl`, `ansible` |
| **Scripts de administración** | Backups, tareas programadas, "ejecutar comando" |
| <mark style="background: #FF5582A6;">**Agentes y asistentes LLM**</mark> | Traducen lenguaje natural a comandos: la vulnerabilidad es el diseño |

> [!info]+ Variante moderna — comandos generados por un LLM
> Un asistente que traduce peticiones en lenguaje natural a comandos del sistema tiene esta vulnerabilidad **por diseño** si no valida la salida del modelo. Los agentes de programación con acceso a terminal la tienen de serie, con el agravante de que el prompt puede llegar en un `README` o en un *issue* del repositorio. Ver [[03 - Inyección de comandos a través del LLM]].

# Directa, ciega y de segundo orden

| Tipo | Qué ves | Frecuencia real |
| - | - | - |
| **Directa** | La salida del comando en la respuesta | La menos común fuera del lab |
| **Ciega** | Nada: hay que usar tiempo o un canal OOB | <mark style="background: #FF5582A6;">La habitual</mark> |
| **De segundo orden** | La entrada se guarda y el comando se ejecuta más tarde, en otro flujo | La más difícil y la peor auditada |

La tercera merece atención: un nombre de fichero guardado hoy que mañana entra en un script de backup o en una tarea de `cron` es una inyección con el *trigger* separado del *source*, y ningún escáner la encuentra. El método para las tres está en [[01 - Detección de Command Injection]].

# Por qué importa, y qué se consigue

Ejecución arbitraria con los privilegios del proceso web —a menudo `www-data`, pero no es raro `root` en appliances e IoT—. Desde ahí: <mark style="background: #FFB86CA6;">enumerar el sistema, establecer una [[03 - Reverse shells|reverse shell]], escalar privilegios y pivotar a la red interna</mark>. En bug bounty es una de las recompensas más altas del programa.

> [!important]+ El reto profesional no es explotarla, es encontrarla
> Explotar una inyección en un lab limpio es trivial. El trabajo real es encontrarla <mark style="background: #8000E1A6;">cuando es ciega, cuando hay un WAF, cuando la entrada llega por un camino indirecto y cuando la defensa es parcial</mark>. Por eso este sub-tema dedica una nota a la [[01 - Detección de Command Injection|detección]], una a los [[02 - Operadores de inyección de comandos|operadores]] y **seis** al bloque de evasión de filtros, que es donde está el trabajo de verdad.

Empezamos por detectarla: [[01 - Detección de Command Injection]].

> [!info]+ Casos reales de referencia
> - **CVE-2024-3400** (Palo Alto PAN-OS GlobalProtect): inyección no autenticada explotada como `0-day` para desplegar backdoors en firewalls perimetrales.
> - **CVE-2021-22205** (GitLab vía ExifTool): RCE no autenticado subiendo una imagen manipulada; masivamente explotada por botnets.
> - **Shellshock (CVE-2014-6271)**: inyección en `bash` vía variables de entorno en CGIs; el caso histórico que popularizó la clase.
>
> El patrón común: un parámetro que alimenta una llamada a la shell en un componente *legacy* o de terceros.

> [!info]+ Fuentes de referencia
> - [OWASP Top 10:2025 — A05 Injection](https://owasp.org/Top10/2025/A05_2025-Injection/)
> - [PortSwigger — OS command injection](https://portswigger.net/web-security/os-command-injection)
> - [Javadoc — `Runtime.exec(String)`](https://docs.oracle.com/en/java/javase/21/docs/api/java.base/java/lang/Runtime.html#exec(java.lang.String)) — el troceo por espacios, sin shell.
