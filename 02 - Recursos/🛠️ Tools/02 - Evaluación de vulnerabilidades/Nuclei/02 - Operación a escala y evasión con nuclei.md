---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Herramientas
  - Tipo/Deteccion
Descripción: "Rate limiting y backoff por host, control de alcance, el servidor y el proxy DAST, formatos de informe y la huella que nuclei deja en el objetivo"
Fecha de actualización: 2026-12-14
Nota previa: "[[01 - Escribir plantillas de nuclei]]"
Nota siguiente:
Area: "[[Nuclei.base|Nuclei]]"
---

nuclei por defecto es **agresivo**: 150 peticiones por segundo, 25 plantillas en paralelo y 25 hosts por plantilla. <mark style="background: #FF5582A6;">Lanzarlo tal cual contra un objetivo de producción es un incidente de disponibilidad esperando a ocurrir</mark>, y contra un programa de bug bounty es la vía rápida a que te bloqueen la cuenta. Esta nota es el control de ese comportamiento.

# Concurrencia y ritmo

| Flag | Por defecto | Qué controla |
| - | - | - |
| `-rate-limit` / `-rl` | **150** | Peticiones por segundo (globales) |
| `-rate-limit-duration` / `-rld` | 1 s | Ventana sobre la que se cuenta el límite |
| `-concurrency` / `-c` | **25** | Plantillas ejecutadas en paralelo |
| `-bulk-size` / `-bs` | **25** | Hosts analizados en paralelo por plantilla |
| `-per-host-rate-limit` | desactivado | <mark style="background: #ADCCFFA6;">Aplica el límite **por host** en lugar de globalmente</mark> (y entonces el global pasa a ilimitado) |
| `-host-backoff` | desactivado | Ralentiza automáticamente un host que empieza a bloquear |
| `-host-backoff-max` | 30 s | Retardo máximo aplicado a ese host |

Las dos últimas son la incorporación que más cambia el uso profesional. `-host-backoff` detecta que un host **ha empezado a bloquear** —códigos 429, 403 repetidos, fallos de conexión— y le baja el ritmo progresivamente hasta 30 segundos entre peticiones, en lugar de seguir machacándolo.

```shell-session
# Perfil cuidadoso: un objetivo de producción
$ nuclei -l hosts.txt -rl 20 -c 10 -bs 10 -host-backoff -timeout 15

# Perfil de recon masivo: muchos hosts, cada uno poco castigado
$ nuclei -l 5000-hosts.txt -per-host-rate-limit -rl 5 -c 50
```

> [!important]+
> <mark style="background: #8000E1A6;">`-per-host-rate-limit` es la opción correcta para barridos amplios y casi nadie la usa</mark>. Con el límite global de 150 r/s repartido entre 3 hosts, cada uno recibe 50 r/s y se cae; con el límite por host a 5 r/s y 5.000 objetivos, ninguno sufre y el rendimiento agregado es mucho mayor. El reparto importa más que el total.

# Alcance: el control que evita el incidente legal

```shell-session
$ nuclei -l objetivos.txt \
    -fuzz-scope '^https?://([a-z0-9-]+\.)*example\.com' \
    -fuzz-out-scope '(logout|signout|delete|unsubscribe|password/reset)' \
    -eh 'cdn.example.com,static.example.com'
```

| Flag | Papel |
| - | - |
| `-fuzz-scope` / `-cs` | Regex de URLs que el fuzzer **puede** seguir |
| `-fuzz-out-scope` / `-cos` | Regex de URLs excluidas |
| `-exclude-hosts` / `-eh` | Hosts fuera del barrido |
| `-etags intrusive` | Excluye plantillas marcadas como intrusivas |

<mark style="background: #FFB86CA6;">En bug bounty, `-fuzz-scope` no es una optimización: es la implementación técnica del alcance del programa</mark>. Un listado de subdominios arrastra CDNs, dominios de analítica y servicios de terceros; fuzzear esos es testear infraestructura ajena sin autorización, con las consecuencias que eso tiene.

Y `-fuzz-out-scope` con un patrón generoso de acciones destructivas es lo que evita que una campaña de fuzzing cierre sesiones, borre recursos o dispare correos a usuarios reales.

# Modo DAST: servidor y proxy

Aquí está el cambio de paradigma de las versiones recientes. Además del modo por lotes, nuclei puede funcionar como **servicio de fuzzing continuo**:

```shell-session
# 1. Servidor DAST: recibe peticiones y las fuzzea en vivo
$ nuclei -dast-server -dast-server-token "$(openssl rand -hex 16)" -dtsa 127.0.0.1:9055

# 2. Proxy interceptor: todo lo que navegues se encola para fuzzing
$ nuclei -dast-proxy -dast-server -dtpa 127.0.0.1:9056 -dast-report
```

| Flag | Por defecto | Qué hace |
| - | - | - |
| `-dast` | — | Habilita las plantillas DAST (reemplaza al obsoleto `-fuzz`) |
| `-dast-server` / `-dts` | — | Arranca el servidor de fuzzing en vivo |
| `-dast-server-address` / `-dtsa` | `localhost:9055` | Dirección del servidor |
| `-dast-server-token` / `-dtst` | — | Token de autenticación (**mínimo 16 caracteres**, validado en el arranque) |
| `-dast-proxy` / `-dtp` | — | Proxy interceptor; encola para fuzzing lo que pasa por él |
| `-dast-proxy-address` / `-dtpa` | `127.0.0.1:9056` | Dirección del proxy |
| `-dast-proxy-auth` / `-dtpau` | — | Basic auth `user:pass`, **obligatorio** si la dirección no es de loopback |
| `-dast-report` / `-dtr` | — | Escribe el informe del escaneo DAST a fichero |

<mark style="background: #ADCCFFA6;">El flujo potente es el proxy</mark>: configuras el navegador para pasar por `127.0.0.1:9056`, navegas la aplicación autenticado como un usuario normal, y cada petición que generas se fuzzea en segundo plano con las plantillas DAST. Es un escaneo guiado por tu propia navegación, con la sesión real y sin configurar autenticación en la herramienta — conceptualmente, el Burp Scanner pasivo-activo de ProjectDiscovery.

> [!danger]+
> El servidor y el proxy **exponen capacidad de ataque**. nuclei obliga a un token de 16 caracteres y a basic auth si el proxy no escucha en loopback, precisamente porque quien llegue a esos puertos puede dirigir fuzzing contra cualquier objetivo desde tu máquina y tu IP. Mantenlos en `127.0.0.1` y, si necesitas acceso remoto, túnel SSH — nunca un bind a `0.0.0.0`.

# Ajuste del fuzzing

| Flag | Por defecto | Efecto |
| - | - | - |
| `-fuzz-aggression` / `-fa` | `low` | `low` / `medium` / `high`: cuántos payloads por punto |
| `-fuzz-param-frequency` | 10 | Tras cuántas respuestas "no interesantes" se abandona un parámetro |
| `-fuzzing-type` / `-ft` | — | Sobrescribe el `type` de la plantilla (`replace`, `prefix`, `postfix`, `infix`) |
| `-fuzzing-mode` / `-fm` | — | Sobrescribe el `mode` (`single`, `multiple`) |
| `-display-fuzz-points` / `-dfp` | — | Muestra los puntos a fuzzear, para depurar |

<mark style="background: #FFB8EBA6;">`-fuzz-param-frequency` es un mecanismo de eficiencia poco conocido</mark>: si un parámetro no reacciona a nada en 10 intentos, nuclei deja de gastarle peticiones. Subirlo mejora la cobertura y multiplica el coste; bajarlo acelera un barrido amplio a costa de perder parámetros que reaccionan tarde.

# Salida e informes

```shell-session
$ nuclei -l hosts.txt -jsonl -o hallazgos.jsonl -sresp -srd ./respuestas
$ nuclei -l hosts.txt -sarif-export informe.sarif -markdown-export ./md -ce hallazgos.csv
$ nuclei -l hosts.txt -redact 'authorization,cookie,x-api-key'
```

| Flag | Formato / efecto |
| - | - |
| `-jsonl` / `-j` | JSON por línea: el formato para procesar después |
| `-sarif-export` / `-se` | SARIF, el estándar que ingieren GitHub Security y los pipelines |
| `-markdown-export` / `-me`, `-csv-export` / `-ce`, `-pdf-export` / `-pe` | Informes legibles |
| `-store-resp` / `-sresp` + `-srd` | <mark style="background: #FFB86CA6;">Guarda las respuestas completas</mark>: la evidencia del hallazgo |
| `-redact` / `-rd` | **Redacta cabeceras sensibles** en la salida |
| `-irr` | Incluye petición y respuesta en el JSON |

> [!important]+
> Dos de estos son obligatorios en trabajo profesional y suelen olvidarse. <mark style="background: #FF5582A6;">`-sresp` es la diferencia entre "nuclei dijo que hay un hallazgo" y poder demostrarlo</mark>: sin la respuesta guardada, un hallazgo que luego no se reproduce (porque parchearon, o porque era un falso positivo) no se puede defender. Y `-redact` evita que el `Authorization: Bearer ...` del cliente acabe en un fichero de informe que se comparte por correo.

# La huella que deja

Lo que el equipo azul ve, y que conviene asumir:

- **`User-Agent`**: por defecto identifica a nuclei. Se cambia con `-H "User-Agent: ..."`, pero <mark style="background: #FFB8EBA6;">en bug bounty muchos programas **exigen** que el agente te identifique</mark>: ahí lo correcto es dejarlo, o poner tu handle.
- **Volumen y forma**: cientos de peticiones a rutas inexistentes en segundos. Es la firma más obvia de un escaneo de plantillas y no hay forma de ocultarla, solo de diluirla (`-rl` bajo, `-per-host-rate-limit`).
- **Rutas sondeadas**: el catálogo público es público. Un WAF puede tener reglas específicas para las rutas que prueba `nuclei-templates`, y eso delata la herramienta exacta.
- **Interacciones OOB**: las plantillas OAST usan el servidor público de interactsh (`oast.fun` y similares) salvo que configures el tuyo con `-iserver`/`-itoken`. <mark style="background: #FF5582A6;">El servidor público recibe los datos que exfiltras</mark>; en un engagement con datos del cliente, el canal OOB tiene que ser propio. `-ni` desactiva OAST por completo cuando no quieres tráfico saliente.

# Generación asistida de plantillas

Las versiones recientes incorporan generación con modelos de lenguaje:

```shell-session
$ nuclei -u https://target -ai "detecta endpoints de GraphQL con introspección habilitada"
$ nuclei -llm-provider openai -llm-model gpt-5.2 -ai "..."
```

> [!warning]+
> Útil como punto de partida, **no** como fuente de verdad: una plantilla generada hay que leerla entera y validarla contra un laboratorio antes de lanzarla, por lo mismo que cualquier plantilla de terceros — puede contener protocolos `code` o `javascript`, y su lógica de matchers suele ser demasiado laxa (falta el control contra la línea base). <mark style="background: #8000E1A6;">Ahorra escribir el YAML, no el criterio</mark>.

Para el criterio de dónde encaja nuclei en el flujo completo de SQLi, [[04 - Arsenal de herramientas para SQL injection]]; para el pipeline de recon del que forma parte, [[00 - La suite ProjectDiscovery y el pipeline de recon]].

> [!info]+ Fuentes
> - Valores por defecto y flags de los grupos `rate-limit`, `fuzzing`, `interactsh` y de salida: `cmd/nuclei/main.go`. Validación del token DAST (mínimo 16 caracteres) y de la autenticación del proxy: `validateDASTOptions()` en `internal/runner/options.go`. Repositorio [projectdiscovery/nuclei](https://github.com/projectdiscovery/nuclei) `v3.11.1`, consultado 2026-12-14.
