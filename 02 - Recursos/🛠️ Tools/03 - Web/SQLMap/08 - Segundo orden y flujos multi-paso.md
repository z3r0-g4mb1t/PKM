---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
Descripción: "Inyecciones cuyo efecto aparece en otra petición: --second-url y --second-req, mantenimiento de sesión con --safe-*, y dónde sqlmap deja de poder"
Fecha de actualización: 2026-12-14
Nota previa: "[[07 - Tamper scripts a medida]]"
Nota siguiente: "[[09 - Explotación del sistema operativo con SQLMap]]"
Area: "[[SQLMap.base|SQLMap]]"
---

El modelo por defecto de sqlmap es **una petición, una respuesta, una comparación**. Buena parte de las inyecciones interesantes de un objetivo real rompe ese modelo: el payload se guarda en una petición y se ejecuta en otra, la sesión caduca a mitad de la extracción, o el endpoint exige un token que solo existe durante tres segundos. <mark style="background: #FF5582A6;">Estos son los casos donde sqlmap "no encuentra nada" y la inyección existe</mark>.

# Inyección de segundo orden

En una [[07 - SQL Injection de segundo orden|SQLi de segundo orden]] el payload se almacena (registro, cambio de nombre, comentario, campo de perfil) y se ejecuta después, cuando otra parte de la aplicación lo lee y lo concatena en una consulta. El síntoma clásico: la petición vulnerable responde `200 OK` sin diferencia alguna, porque el efecto no está ahí.

sqlmap lo resuelve diciéndole **dónde mirar**:

```shell-session
$ sqlmap -r registro.txt -p nombre --second-url="http://host/perfil.php" --technique=B
```

El mecanismo es exactamente el que se espera: tras enviar la petición con el payload, sqlmap pide la segunda URL y usa **esa** respuesta para la comparación booleana (`lib/request/connect.py`). El oráculo se desplaza, el resto del motor sigue igual.

Cuando la página de disparo no es un simple `GET` —necesita método, cuerpo o cabeceras propias— se usa el fichero de petición:

```shell-session
$ sqlmap -r registro.txt -p nombre --second-req=perfil.txt --technique=B -v 3
```

| Opción | Cuándo |
| - | - |
| `--second-url` | La página de disparo es un `GET` simple |
| `--second-req` | La página de disparo necesita método, cuerpo o cabeceras propias (petición guardada del proxy) |

<mark style="background: #ADCCFFA6;">Son mutuamente excluyentes</mark>: sqlmap aborta si pasas las dos (`lib/core/option.py`).

> [!warning]+
> Tres cosas que hay que asumir al atacar segundo orden con sqlmap:
> - <mark style="background: #FFB86CA6;">Cada comprobación cuesta **dos** peticiones</mark> (almacenar + disparar). Una extracción booleana de un banner de 30 caracteres pasa de ~240 peticiones a ~480. Acota siempre con `--technique=B` y, si puedes, con `--test-filter`.
> - Muchos formularios de registro **crean un registro por intento**. Una extracción completa deja cientos de usuarios basura en la base de datos del cliente: es un efecto colateral que hay que avisar antes y limpiar después, y en bug bounty puede ser directamente una infracción.
> - Si el almacenamiento está limitado (un campo de 32 caracteres), el payload tiene que caber. Ahí los boundaries cortos y `--prefix`/`--suffix` a mano son obligatorios.

# Mantener viva la sesión: las opciones `--safe-*`

El escenario: la aplicación cierra la sesión tras N peticiones anómalas, o el token expira, o hay un bloqueo de cuenta tras varios fallos. sqlmap puede **intercalar peticiones legítimas** para resetear ese contador:

| Opción | Papel |
| - | - |
| `--safe-url` | URL inocua que se visita periódicamente |
| `--safe-post` | Cuerpo `POST` que acompaña a esa URL |
| `--safe-req` | Petición completa desde fichero (la versión potente) |
| `--safe-freq=N` | Cada cuántas peticiones de ataque se intercala una segura |

```shell-session
$ sqlmap -r req.txt --safe-url="http://host/dashboard" --safe-freq=5 --delay=1
$ sqlmap -r req.txt --safe-req=login.txt --safe-freq=10
```

La implementación es literal: `if kb.queryCounter % conf.safeFreq == 0` → visita la URL segura antes de continuar.

<mark style="background: #8000E1A6;">`--safe-req` es la forma correcta de atacar aplicaciones con sesión frágil</mark>: le das la petición de login completa y sqlmap se reautentica cada N peticiones. Resuelve de un plumazo los casos de "sqlmap funciona 40 peticiones y luego solo devuelve la página de login", que suelen diagnosticarse mal como falsos positivos.

> [!important]+
> Hay un segundo uso, de OPSEC, que no es evidente: intercalar tráfico legítimo **diluye el patrón** en los logs del objetivo. Una ráfaga de 900 peticiones idénticas al mismo endpoint es una firma conductual trivial de detectar ([[03 - Detección y telemetría de SQL injection|telemetría]]); `--safe-freq=3 --delay=2` la convierte en algo bastante más parecido a navegación. No es invisibilidad, pero cambia el perfil.

# Tokens que cambian en cada petición

Resumen operativo del arsenal, que se complementa con lo visto en [[06 - Bypass de protecciones web con SQLMap|evasión]]:

| Problema | Solución |
| - | - |
| Token anti-CSRF en el formulario | `--csrf-token=nombre` (sqlmap lo reextrae de cada respuesta) |
| El token vive en **otra** página | `--csrf-url=http://host/form` + `--csrf-method` + `--csrf-data` |
| La extracción del token falla a veces | `--csrf-retries=3` |
| Cookie de vida corta mantenida por un navegador | `--live-cookies=cookies.txt` |
| Valor que debe ser único en cada petición | `--randomize=nonce` |
| Valor **calculado** (firma, HMAC, timestamp) | `--eval="código Python"` |

```shell-session
$ sqlmap -r req.txt --csrf-token=authenticity_token --csrf-url="http://host/edit" --csrf-retries=3
$ sqlmap -r req.txt --eval="import time,hmac,hashlib; ts=str(int(time.time())); sig=hmac.new(b'k3y', (id+ts).encode(), hashlib.sha256).hexdigest()"
```

<mark style="background: #FFB8EBA6;">`--eval` tiene acceso a los parámetros de la petición como variables Python</mark> y se ejecuta justo antes de enviar, con lo que cubre firma HMAC, contadores y timestamps sin escribir un cliente. Es el escalón previo a `--preprocess` ([[07 - Tamper scripts a medida|tampers y hooks]]), que opera sobre la petición entera.

# Dónde sqlmap deja de poder

Conviene tener claro el límite, porque insistir cuesta horas:

```mermaid
flowchart TD
    A[Inyección confirmada a mano] --> B{¿El efecto es visible<br/>en la misma respuesta?}
    B -- Sí --> C[sqlmap directo]
    B -- No, en otra página --> D["--second-url / --second-req"]
    B -- No, en ningún HTTP<br/>(log, cola, email, informe) --> E[Oráculo propio]
    D --> F{¿La sesión aguanta?}
    F -- No --> G["--safe-req + --safe-freq"]
    F -- Sí --> C
    E --> H[Script con requests:<br/>oráculo + bisección]
```

Los tres casos donde hay que bajar al script propio:

1. **El canal no es HTTP.** El payload se ejecuta cuando un *cron* genera un informe, cuando se procesa una cola, o cuando alguien abre un panel de administración. El oráculo es entonces un efecto observable fuera de banda — ahí lo natural es combinar [[09 - Exfiltración Out-of-Band por DNS|exfiltración OOB]] con una espera, y sqlmap no sabe esperar un evento externo.
2. **El flujo tiene más de dos pasos.** Crear → aprobar → consultar, con identificadores que se encadenan entre peticiones. `--second-req` cubre dos saltos, no tres.
3. **El oráculo no es contenido ni tiempo.** Una diferencia en el número de elementos de un JSON, un cambio en una métrica, un correo que llega o no. Son los [[01 - Oráculos no convencionales|oráculos no convencionales]], y el único camino es escribir `def oracle(q) -> bool` y aplicarle [[05 - Optimización de la extracción|bisección y paralelización]].

> [!important]+
> La frontera no es un fracaso de la herramienta, es una propiedad del objetivo. <mark style="background: #FF5582A6;">Lo que distingue a un operador senior es reconocerla pronto</mark>: media hora peleando con `--second-req` cuando el flujo tiene tres pasos es media hora perdida frente a los veinte minutos que cuesta escribir el oráculo a mano. La regla práctica: si no puedes dibujar el flujo como "petición A → página B", sqlmap no es la herramienta.

Con los privilegios adecuados, la inyección puede salir de la base de datos y llegar al sistema: [[09 - Explotación del sistema operativo con SQLMap]].

> [!info]+ Fuentes
> - Segundo orden: uso de `conf.secondUrl` y `kb.secondReq` en `lib/request/connect.py`; validación de exclusión mutua y parseo del fichero en `lib/core/option.py`. Intercalado seguro: bloque `conf.safeFreq` en `lib/request/connect.py`. Repositorio [sqlmapproject/sqlmap](https://github.com/sqlmapproject/sqlmap) `1.10.12.28`, consultado 2026-12-14.
> - Referencia de opciones: [wiki de uso](https://github.com/sqlmapproject/sqlmap/wiki/Usage).
