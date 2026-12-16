---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - File-Inclusion
  - Evasion
  - Tipo/Deteccion
Descripción: "Qué registra el defensor ante un LFI, por qué el error log de PHP es la señal de más fidelidad y por qué el CRS es binario en vez de acumulativo aquí"
Fecha de actualización: 2026-12-15
Nota previa: "[[12 - Evasión de WAF y restricciones del servidor]]"
Nota siguiente: "[[14 - Prevención de File Inclusion]]"
Area: "[[File Inclusion.base|File Inclusion]]"
---

El *file inclusion* tiene una asimetría de detección que conviene conocer por los dos lados: <mark style="background: #ADCCFFA6;">la señal más fiable no está en el log de acceso ni en el WAF, sino en el **log de errores del intérprete**</mark>, que es justo el que casi nadie recoge en el SIEM.

# Las cuatro huellas

| # | Huella | Dónde vive | Fidelidad |
| - | - | - | - |
| 1 | `../`, `%2e%2e`, `/etc/passwd` en la URL | `access.log`, WAF | Media: también lo generan escáneres y bots |
| 2 | **Inclusión fallida** registrada por el intérprete | `error_log` de PHP, stderr de php-fpm | <mark style="background: #FF5582A6;">**Muy alta**</mark> |
| 3 | Petición saliente del servidor web | Proxy, firewall, DNS | Alta (solo RFI) |
| 4 | Lectura de ficheros fuera del patrón normal | auditd, EDR, FIM | Alta, poco desplegada |

## Por qué el `error_log` es la señal de oro

Cada intento fallido de inclusión escribe una línea con **la ruta exacta que se intentó abrir**, el fichero de la aplicación y el número de línea:

```text
PHP Warning:  include(../../../../etc/passwd): Failed to open stream:
  No such file or directory in /var/www/html/index.php on line 14
PHP Warning:  include(): Failed opening '../../../../etc/passwd' for inclusion
  (include_path='.:/usr/share/php') in /var/www/html/index.php on line 14
```

<mark style="background: #FFB86CA6;">Un solo `200 OK` en el log de acceso puede ser ruido; una ráfaga de 400 líneas de `Failed to open stream` apuntando todas al mismo fichero y la misma línea es un ataque, sin ambigüedad posible</mark>. Y como el mensaje contiene la ruta intentada, el defensor obtiene el payload completo aunque el WAF no registrara nada.

Consecuencias en los dos sentidos:

- **Para el defensor**: recoger `error_log` de PHP (o el stderr de php-fpm) en el SIEM es la medida con mejor relación coste/beneficio de toda esta nota. Alerta sobre *tasa* de `Failed to open stream` por fichero+línea, no sobre apariciones sueltas.
- **Para el atacante**: el fuzzing masivo de rutas es ruidoso aunque devuelva `404` limpios. Lo que baja la huella es [[11 - Detección y fuzzing automatizado|caracterizar la primitiva primero]] y pedir pocas rutas elegidas, no miles al azar.

> [!warning]+ El silencio no es ausencia de registro
> Si `display_errors` está en `Off` —lo normal en producción—, no verás ningún mensaje en la respuesta. Eso **no** significa que no se esté registrando: `log_errors` es independiente y suele estar activo. <mark style="background: #8000E1A6;">La ausencia de errores visibles es exactamente el escenario en el que el atacante cree pasar desapercibido mientras llena el log</mark>.

# El Core Rule Set, con sus IDs reales

Material genérico dice "el WAF lo detecta". Vale más saber qué reglas existen y cuáles están **activas por defecto**.

## Path traversal y LFI — fichero `REQUEST-930-...-LFI.conf`

| ID | Qué detecta | Paranoia | ¿Activa por defecto? |
| - | - | :-: | :-: |
| `930100` | `/../` y variantes **codificadas** (percent-encoding, `0x2f`, `0x5c`) en URI, argumentos, cabeceras, ficheros y XML | PL1 | ✅ |
| `930110` | `../` y **`..;/`** ya decodificados (`multiMatch`) | PL1 | ✅ |
| `930120` | Nombres de ficheros del SO (`lfi-os-files.data`) en cookies, nombres de argumentos y argumentos | PL1 | ✅ |
| `930130` | Ficheros restringidos: código fuente, metadatos, credenciales, historial de VCS (`restricted-files.data`) | PL1 | ✅ |
| `930140` | Artefactos de asistentes de IA (`ai-critical-artifacts.data`) | PL1 | ✅ |
| `930121` | La misma lista de ficheros del SO, pero en **`Referer` y `User-Agent`** | PL2 | ❌ |

La regla `930110` lleva en el fichero un comentario que documenta el vector de [[04 - Traversal en la capa de servidor - Apache, Nginx, IIS y proxies|la capa de servidor]]: *"Semicolon added to prevent path traversal via reverse proxy mapping '/..;/' (Tomcat)"*.

## RFI — fichero `REQUEST-931-...-RFI.conf`

| ID | Qué detecta | Paranoia |
| - | - | :-: |
| `931100` | Un argumento con URL `file`/`ftp(s)`/`http(s)`/`ssh` cuyo host es una **dirección IP** | PL1 |
| `931110` | Llamadas `include(` o nombres de parámetro históricamente vulnerables (p. ej. `mosConfig_absolute_path`) con una URL como valor | PL1 |
| `931120` | Argumento que empieza por un esquema y **termina en `?`** (el truco de anular la extensión añadida) | PL1 |
| `931130` | Referencia **fuera de dominio**: el host de la URL no coincide con la cabecera `Host` | PL2 |
| `931131` | Lo mismo aplicado a `REQUEST_FILENAME`, en fase 1 | PL2 |

## El detalle que cambia la estrategia de evasión

<mark style="background: #ADCCFFA6;">Las reglas del CRS puntúan en lugar de bloquear: cada coincidencia suma a un marcador y el bloqueo ocurre al superar un umbral</mark>. Los valores, del propio `crs-setup.conf.example`:

| Severidad | Puntos |
| - | - |
| `CRITICAL` | **5** |
| `ERROR` | 4 |
| `WARNING` | 3 |
| `NOTICE` | 2 |

Umbral de entrada por defecto: **5**. Umbral de salida: 4. Y **todas** las reglas de los ficheros 930 y 931 son `CRITICAL`. La conclusión la escribe el propio fichero de configuración:

> *"If you keep the blocking thresholds at the defaults, the CRS will work similarly to previous CRS versions: a single critical rule match will cause the request to be blocked and logged."*

<mark style="background: #FF5582A6;">Es decir, aquí el modelo acumulativo no te da margen: una sola regla que case bloquea con `403`</mark>. No sirve de nada construir un payload que "puntúe poco" — hay que construir uno que case **cero** reglas. Eso reordena por completo el trabajo de [[12 - Evasión de WAF y restricciones del servidor|evasión]]: el objetivo no es diluir, es no aparecer.

Y el segundo dato operativo: el nivel de paranoia por defecto es **1** (*"A paranoia level of 1 is default"*, y *"At PL1 you should face FPs rarely"*). Por tanto `930121`, `931130` y `931131` están **desactivadas** en una instalación estándar. En la práctica: <mark style="background: #FFB8EBA6;">en configuración por defecto, los nombres de ficheros del SO **no se inspeccionan en `Referer` ni en `User-Agent`**</mark>, lo que explica por qué el [[09 - Log Poisoning y envenenamiento de sesiones|log poisoning]] vía `User-Agent` pasa el WAF con tanta frecuencia.

# El hueco de cobertura que hay que señalar

En el repositorio de SigmaHQ, el directorio `rules/web/webserver_generic` contiene reglas para *path traversal* (`web_path_traversal_exploitation_attempt.yml`), web shells (`web_webshell_regeorg.yml`, `web_win_webshells_in_access_logs.yml`), SQLi, XSS, SSTI, JNDI y enumeración de código fuente. <mark style="background: #FF5582A6;">No hay ninguna regla de *file inclusion*</mark>: ni LFI ni RFI.

Es un hallazgo reportable en un ejercicio de *purple team*, y además una oportunidad: la regla se escribe en diez líneas y cubre la huella de más fidelidad, que es la que nadie vigila.

```yaml
title: Fallos repetidos de inclusión de ficheros en PHP
status: experimental
logsource:
    product: php
    service: error_log
detection:
    selection:
        message|contains:
            - 'Failed to open stream'
            - 'Failed opening'
            - 'failed to open stream'
    filter_missing_optional:
        message|contains: '/vendor/'     # autoloaders que tantean rutas
    condition: selection and not filter_missing_optional
    timeframe: 5m
    count: '> 20'
falsepositives:
    - Autoloaders y plugins que comprueban la existencia de ficheros por ensayo y error
    - Despliegues incompletos tras una actualización
level: high
```

El filtro de `/vendor/` no es cosmético: Composer y varios autoloaders tantean rutas de forma legítima, y sin ese filtro la regla se ahoga en falsos positivos. <mark style="background: #8000E1A6;">Toda regla sobre esta señal necesita un umbral temporal</mark>, porque un fallo aislado es operación normal y veinte en cinco minutos no lo son.

# Qué hace el atacante para no disparar nada

Ordenado por lo que más reduce la huella:

1. **No fuzzear a ciegas.** Caracterizar la primitiva con cinco peticiones y luego pedir rutas elegidas. Cada ruta fallida es una línea en el `error_log`.
2. **Evitar las cadenas de las listas del CRS.** `lfi-os-files.data` y `restricted-files.data` son ficheros públicos: se leen antes de elegir el payload. Un objetivo equivalente que no esté en la lista pasa.
3. **Usar la ruta que no parece traversal.** La [[03 - File Inclusion fuera de PHP - Java, Node, Python y .NET|ruta absoluta sin `../`]] no casa `930100` ni `930110`, porque esas reglas buscan secuencias de puntos.
4. **No tocar RFI si no hace falta.** La petición saliente del servidor web es una huella de red, y la red suele estar mejor instrumentada que el disco.
5. **Si hay poisoning, meterlo donde el PL1 no mira**: `User-Agent` y `Referer` solo se inspeccionan contra la lista de ficheros del SO a partir de PL2.

> [!danger]+ Alcance
> Esto se documenta para medir cobertura y escribir mejores reglas. Aplicar evasión fuera de un encargo autorizado por escrito no es pentesting, y en un *purple team* lo correcto es <mark style="background: #FF5582A6;">anunciar la variante y medir si salta</mark>, no ganar sin que el defensor se entere.

# Para el defensor

```text
1. Recoge el error_log de PHP / stderr de php-fpm en el SIEM   ← la medida de mayor impacto
2. Alerta por TASA de "Failed to open stream" por fichero+línea, no por evento suelto
3. Revisa el paranoia level del CRS: en PL1, Referer y User-Agent no se inspeccionan
4. Escribe la regla de File Inclusion que SigmaHQ no trae
5. Restringe la salida de red del servidor web → mata el RFI y su canal OOB
6. open_basedir / disable_functions NO son el control: lo es la allowlist en código (nota 14)
7. Correlaciona: inclusión fallida + acceso posterior exitoso al mismo recurso
```

> [!info]+ Fuentes
> - [OWASP CRS — `REQUEST-930-APPLICATION-ATTACK-LFI.conf`](https://github.com/coreruleset/coreruleset/blob/main/rules/REQUEST-930-APPLICATION-ATTACK-LFI.conf) y [`REQUEST-931-APPLICATION-ATTACK-RFI.conf`](https://github.com/coreruleset/coreruleset/blob/main/rules/REQUEST-931-APPLICATION-ATTACK-RFI.conf) (IDs, `msg`, niveles de paranoia) · [`crs-setup.conf.example`](https://github.com/coreruleset/coreruleset/blob/main/crs-setup.conf.example) (puntuación por severidad, umbrales por defecto, nivel de paranoia por defecto)
> - [SigmaHQ — `rules/web/webserver_generic`](https://github.com/SigmaHQ/sigma/tree/master/rules/web/webserver_generic) (listado verificado: no hay regla de file inclusion)
> - [MITRE ATT&CK T1083 — File and Directory Discovery](https://attack.mitre.org/techniques/T1083/) · [T1190 — Exploit Public-Facing Application](https://attack.mitre.org/techniques/T1190/)

El lado del que construye, y por qué `open_basedir` no es la respuesta: [[14 - Prevención de File Inclusion]].
