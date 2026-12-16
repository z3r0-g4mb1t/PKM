---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Reporting
  - Tipo/Deteccion
Descripción: "Probar lo que sqlmap afirma con --proof, reconocer los falsos positivos por su causa, y saber exactamente qué huella deja en los logs del objetivo"
Fecha de actualización: 2026-12-14
Nota previa: "[[11 - Módulos non-SQL de SQLMap]]"
Nota siguiente:
Area: "[[SQLMap.base|SQLMap]]"
---

Dos cosas separan a un profesional de alguien que pega la salida de sqlmap en un informe: <mark style="background: #FF5582A6;">saber **demostrar** que la inyección es real y saber **qué ha dejado** en el objetivo</mark>. Un falso positivo reportado quema la credibilidad de todo el informe; una web shell olvidada convierte un pentest en un incidente.

# `--proof`: la demostración reproducible

Es la incorporación más valiosa de la rama 1.10 para trabajo de informe y poca gente la conoce. <mark style="background: #ADCCFFA6;">No repite lo que dijo la detección: ejecuta experimentos con control</mark>, con un valor esperado impredecible, y atribuye cada afirmación a la técnica concreta que la produjo.

```shell-session
$ sqlmap -r req.txt --proof --batch
```

Cómo funciona por dentro (`lib/utils/prove.py`):

- Repite el control diferencial **5 veces** (`PROVE_REPETITIONS`) para demostrar que la diferencia es estable y no una coincidencia.
- Para los canales inferenciales lee solo **12 caracteres** del dato (`INFERENTIAL_DATUM_CHARS`), para no gastar minutos leyendo un banner que ya ha probado que puede leer.
- **Encauza cada experimento por una única técnica**, de modo que la evidencia sea atribuible: sin eso, el informe acreditaría a la técnica que el motor eligiera por ser la más rápida.
- Las ejecuta en orden de coste: UNION → error → inline → boolean → time → stacked.

La salida va a consola y a `output/<host>/proof.txt`, con esta estructura:

```text
Target:     http://host/vuln.php?id=1
Back-end:   MySQL
Verified:   2026-12-14 18:02:11

Parameter:   id (GET)
Techniques:  boolean-based blind, UNION query
Challenge:   boolean-based blind:
               TRUE  (7412=7412):  5/5  [HTTP 200, 4312 bytes]
               FALSE (7412=7413):  0/5  [HTTP 200, 3980 bytes]
Verdict:     38 requests spent on this proof
```

> [!important]+
> El veredicto es honesto, y eso es lo que lo hace útil. Si los canales no responden, sqlmap lo dice con todas las letras: <mark style="background: #8000E1A6;">"the reported injection point reproduces a differential but cannot execute SQL → trátalo como FALSO POSITIVO salvo que un efecto lateral demuestre lo contrario"</mark>. También distingue el caso en que una protección está interfiriendo ("a TRUE condition answers with an HTTP error — that is a block, not a database answer") y recomienda repetir con `--tamper`.
>
> `proof.txt` es, literalmente, el anexo técnico del hallazgo: objetivo, motor, parámetro, técnicas, el experimento con su control y el coste en peticiones. Adjuntarlo vale más que diez capturas de pantalla.

# Los falsos positivos, por su causa

sqlmap marca internamente los puntos dudosos con la nota `false positive or unexploitable`, pero conviene reconocer el origen:

| Causa | Síntoma | Remedio |
| - | - | - |
| **Página inestable** | `target URL content is not stable`; hallazgos que no se reproducen | Anclar el oráculo: `--string`, `--not-string`, `--code`, `--titles`, `--text-only` |
| **Rate limiting blando** | El WAF devuelve 200 con una página de cortesía que sqlmap compara como contenido legítimo | `--delay`, `--threads=1`; comprobar a mano qué devuelve tras N peticiones |
| **Valor reflejado** | `reflective value(s) found` | sqlmap ya lo filtra, pero verifica que el diferencial no venga solo del reflejo |
| **Time-based con jitter** | Positivo solo en time-based, no reproducible | Subir `--time-sec`, `--threads=1`, o usar `--timeless` sobre HTTP/2 |
| **Sesión obsoleta** | Hallazgos que aparecen sin enviar peticiones | <mark style="background: #FFB86CA6;">`--flush-session`</mark> — sqlmap avisa si la sesión tiene más de 7 días (`HASHDB_STALE_DAYS`), pero en modo `--batch` el aviso pasa desapercibido |
| **Error genérico de aplicación** | La heurística dispara por un error que no es del DBMS | `--parse-errors` para ver el mensaje real |

<mark style="background: #FFB8EBA6;">La regla de oro: un hallazgo no está confirmado hasta que lo has reproducido a mano en Repeater con el payload exacto del log</mark>. Es un minuto de trabajo que evita el peor error posible en un informe.

```shell-session
$ sqlmap -r req.txt -v 3 | grep PAYLOAD        # extraer el payload literal
$ curl -s "http://host/vuln.php?id=1%20AND%207412=7412" | wc -c   # TRUE
$ curl -s "http://host/vuln.php?id=1%20AND%207412=7413" | wc -c   # FALSE
```

# La huella que deja sqlmap

Lo que el equipo azul ve, y por tanto lo que tú debes asumir que queda registrado.

## 1. La sonda de WAF: el delator absoluto

Salvo que uses `--skip-waf`, en **cada ejecución** sqlmap envía a un parámetro inexistente el valor declarado en `IPS_WAF_CHECK_PAYLOAD` (`lib/core/settings.py`):

```text
AND 1=1 UNION ALL SELECT 1,NULL,'<script>alert("XSS")</script>',table_name
FROM information_schema.tables WHERE 2>1--/**/; EXEC xp_cmdshell('cat ../../../etc/passwd')#
```

<mark style="background: #FF5582A6;">Una sola petición que combina SQLi, XSS, `xp_cmdshell` y path traversal</mark>. No existe tráfico legítimo que se le parezca: es una firma perfecta, y cualquier SOC con reglas elementales genera alerta crítica al instante. Si la operación requiere discreción, `--skip-waf` no es una optimización, es un requisito.

## 2. El resto de la huella

| Señal | Detalle | Cómo se reduce |
| - | - | - |
| `User-Agent` | `sqlmap/1.10.12.28#dev` por defecto | `--random-agent` (o el bypass automático, que además arregla `Accept`/`Accept-Language`) |
| Sonda heurística | Ristra de `"'().,` contra el parámetro | `--skip-heuristics` |
| Volumen | Cientos o miles de peticiones al mismo endpoint en minutos | `--test-filter`, `--technique`, `--delay`, `--safe-freq` |
| Forma del payload | `AND <n>=<n>` con enteros aleatorios, `SLEEP()`, `CONCAT(CHAR(...))`, delimitadores hex | Inevitable sin tamper a medida |
| Errores del DBMS | Error-based genera cientos de excepciones en el log de la aplicación | `--technique` sin `E` |
| Latencias | Time-based deja respuestas de 5 s exactos, muy visibles en APM | `--timeless`, o evitar `T` |

<mark style="background: #8000E1A6;">La huella dominante no es el payload, es el **patrón**</mark>: un único origen, un único parámetro, cientos de peticiones, tiempo entre peticiones casi constante. Esa forma se detecta sin inspeccionar el contenido, y por eso la defensa moderna la caza aunque todos los payloads vayan ofuscados — es justo el enfoque de [[03 - Detección y telemetría de SQL injection]].

## 3. Artefactos persistentes

Si has usado la [[09 - Explotación del sistema operativo con SQLMap|fase de SO]]:

- Ficheros en el webroot: `tmpu<aleatorio>.<ext>` (stager), `tmpb<aleatorio>.<ext>` (backdoor), `tmpe<aleatorio>.exe`.
- En el DBMS: funciones `sys_exec` / `sys_eval` / `sys_bineval` y la tabla temporal asociada.
- Si has atacado segundo orden: **registros basura** en las tablas de la aplicación (uno por intento).

# Lista de comprobación de cierre

> [!danger]+
> Antes de dar por terminada una sesión contra un objetivo real:
> 1. `--cleanup` ejecutado **y verificado a mano** — recuerda que no borra nada si se perdió la sesión o si no hay stacked queries ([[09 - Explotación del sistema operativo con SQLMap|detalle]]).
> 2. Nombres `tmpu*`/`tmpb*` anotados del log y comprobados con `ls` desde la propia shell.
> 3. Registros creados por pruebas de segundo orden identificados y comunicados al cliente.
> 4. `proof.txt` y el `.conf` (`--save`) guardados como anexo del hallazgo.
> 5. Volúmenes de datos extraídos revisados: <mark style="background: #FFB86CA6;">lo mínimo para demostrar impacto, nunca una base entera</mark>. Si has volcado datos personales, el informe debe decirlo y los ficheros deben destruirse según el contrato.
> 6. Ventana de ataque anotada (fecha, hora, IP de origen), para que el cliente pueda correlacionar sus alertas con tu actividad y distinguirla de un atacante real.

> [!important]+
> La regla que cierra el sub-tema: <mark style="background: #ADCCFFA6;">sqlmap acelera lo que ya entiendes, no sustituye el entendimiento</mark>. El flujo profesional es descubrir con proxy y fuzzing → **confirmar a mano** contexto, motor y canal → automatizar acotado al punto exacto → demostrar con `--proof` → limpiar y documentar. Invertir el orden —sqlmap primero, a ver qué sale— produce ruido, dispara defensas y falla justo en los casos que pagan: API, segundo orden, oráculos raros.

Para el criterio completo de qué herramienta usar en cada fase, [[04 - Arsenal de herramientas para SQL injection]]; para la cara defensiva, [[03 - Detección y telemetría de SQL injection]].

> [!info]+ Fuentes
> - `--proof`: `lib/utils/prove.py` (`PROVE_REPETITIONS = 5`, `INFERENTIAL_DATUM_CHARS = 12`, `proveExploitation()` y la construcción del veredicto). Nota interna de falso positivo: `class NOTE` en `lib/core/enums.py`.
> - Sonda de WAF: `IPS_WAF_CHECK_PAYLOAD` y alfabeto heurístico `HEURISTIC_CHECK_ALPHABET` en `lib/core/settings.py`; caducidad de sesión `HASHDB_STALE_DAYS = 7`. Repositorio [sqlmapproject/sqlmap](https://github.com/sqlmapproject/sqlmap) `1.10.12.28`, consultado 2026-12-14.
