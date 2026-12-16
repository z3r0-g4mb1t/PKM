---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
  - Tipo/Deteccion
Descripción: "Qué huella deja un ataque de SQLi en logs, WAF y auditoría de BD, cómo lo detecta el Blue Team con reglas Sigma y cómo el atacante reduce esa huella"
Fecha de actualización: 2026-12-10
Nota previa: "[[02 - Evasión de filtros y WAF a fondo]]"
Nota siguiente: "[[04 - Arsenal de herramientas para SQL injection]]"
Area: "[[SQLi Evasión y arsenal.base|SQLi Evasión y arsenal]]"
---
Un operador senior ataca sabiendo exactamente qué rastro deja. La SQLi es, de hecho, **más fácil de detectar que de prevenir**: la explotación —sobre todo a ciegas— genera patrones que ninguna aplicación legítima produce. Esta nota recorre la telemetría desde los dos lados: qué ve el defensor y cómo el atacante reduce su huella sin engañarse pensando que desaparece.

# Las cuatro capas de telemetría

Un ataque de SQLi atraviesa cuatro puntos donde queda registrado, y el defensor correlaciona entre ellos:

```mermaid
flowchart LR
    A[Cliente] --> B[WAF / CDN]
    B --> C[Servidor web<br/>access log]
    C --> D[Aplicación<br/>app log]
    D --> E[(Motor de BD<br/>audit log)]
    E -.DNS/SMB saliente.-> F[NDR / DNS log]
```

## 1. Log del WAF

Cada payload bloqueado deja una entrada con la regla que disparó (`942100`), el valor completo y el veredicto. <mark style="background: #FF5582A6;">Una ráfaga de 403 contra el mismo endpoint es la alerta de SQLi por excelencia</mark>, y lo primero que revisa un SOC. Paradoja del atacante: evadir el WAF genera **más** entradas de log, no menos, hasta que el payload pasa.

## 2. Access log del servidor web

Aunque el payload no se bloquee, queda la petición: URL, parámetros (si van en `GET`), `User-Agent`, origen. Señales:

- **Volumen y uniformidad**: cientos de peticiones al mismo endpoint con micro-variaciones en un parámetro = extracción a ciegas.
- **Caracteres sospechosos** en la query string: `'`, `--`, `UNION`, `%27`, `0x`.
- Un `User-Agent` de herramienta (`sqlmap/1.x`) si no se cambió.

<mark style="background: #FFB86CA6;">El `POST` esconde el cuerpo del access log por defecto</mark> (solo se registra la URL), razón por la que atacar vía `POST`/JSON deja menos rastro *en esa capa* — pero no en el WAF ni en la BD.

## 3. Log de la aplicación

Errores de la app (un stack trace por una excepción SQL), intentos de login fallidos en ráfaga, excepciones de conversión de tipo. Un pico de 500 correlacionado con parámetros raros es un indicador fuerte.

## 4. Auditoría del motor de base de datos

La capa más reveladora y la que el atacante no controla:

- **MSSQL**: `SQL Server Audit` y Extended Events registran `WAITFOR`, `OPENROWSET`, `xp_cmdshell`, cambios de `sp_configure`.
- **PostgreSQL**: `log_statement='all'` o la extensión `pgAudit` capturan cada sentencia.
- **MySQL**: el *audit log* (plugin) o el *general query log*.

<mark style="background: #ADCCFFA6;">Las consultas a `information_schema` con `GROUP_CONCAT`, los `UNION SELECT` masivos y las funciones de sistema (`xp_dirtree`, `COPY FROM PROGRAM`) son firmas limpísimas</mark>: una aplicación legítima casi nunca consulta su propio catálogo en runtime ni invoca primitivas de SO.

# Firmas por técnica

| Técnica | Qué la delata |
| - | - |
| UNION-based | `UNION SELECT` en access log / auditoría; muchas columnas `NULL` |
| Boolean blind | Ráfaga de peticiones al mismo endpoint, respuestas alternando entre dos tamaños |
| Time-based | Peticiones al mismo endpoint con latencia alternando rápido/lento; `WAITFOR`/`pg_sleep` en auditoría |
| Error-based | Pico de errores de conversión (`CAST`/`extractvalue`) en app log |
| OOB (DNS) | Consultas DNS salientes del **servidor de BD** a dominios de alta entropía |
| RCE (xp_cmdshell/COPY) | `sqlservr.exe`/`postgres` originando procesos hijo o tráfico de red |

# Reglas de detección (Sigma)

El Blue Team codifica estas firmas en reglas. Un ejemplo conceptual en formato Sigma para el access log:

```yaml
title: Posible SQL injection en parámetros web
logsource:
  category: webserver
detection:
  selection:
    cs-uri-query|contains:
      - 'UNION SELECT'
      - 'information_schema'
      - 'WAITFOR DELAY'
      - 'pg_sleep'
      - '@@version'
  condition: selection
level: high
```

Y una correlación más valiosa que una firma suelta: <mark style="background: #8000E1A6;">"más de N peticiones al mismo endpoint desde la misma IP en M segundos con respuestas de dos tamaños distintos"</mark> detecta una extracción booleana aunque cada payload individual pase el filtro de firmas.

# Reducir la huella (desde el lado atacante)

El operador senior no cree que puede volverse invisible; cree que puede ser **más lento y más parecido al tráfico legítimo** para no cruzar umbrales. Palancas reales:

- **Minimiza la extracción**: a ciegas, saca solo lo que demuestra el impacto (la versión, un usuario, un hash), no la tabla entera. Mil peticiones son mil líneas de log.
- **Ataca por `POST`/JSON** cuando puedas: el cuerpo no va al access log estándar.
- **Reduce el alfabeto y usa bisección**: menos peticiones por carácter = menos volumen (ver [[05 - Optimización de la extracción]]).
- **Espacia y aleatoriza**: `--delay` con jitter y `--random-agent` en sqlmap; un ritmo humano no dispara el rate limiting ni la correlación por volumen.
- **No reactivar lo ruidoso**: `xp_cmdshell`, `COPY FROM PROGRAM` y las conexiones OOB son las firmas más detectables. Úsalas solo si el objetivo lo justifica, y déjalas como estaban.
- **OOB es un arma de doble filo**: una sola petición DNS evita el volumen del blind, pero un NDR con visibilidad de DNS marca una consulta de alta entropía desde la BD al instante.

> [!warning]+
> <mark style="background: #FF5582A6;">"Reducir la huella" no es "no dejar huella"</mark>. La auditoría de base de datos, si está activada, registra tu consulta completa con independencia de lo que hagas en la capa HTTP. En un engagement con alcance de producción y Blue Team activo, lo honesto es coordinar la ventana de pruebas; intentar pasar desapercibido contra un SOC que audita la BD es, casi siempre, una ilusión. En bug bounty, el volumen excesivo te saca del programa por abuso antes de que lo detecten como ataque.

Esto cierra la perspectiva de detección. La última pieza del sub-tema es el arsenal con el que se ejecuta todo lo anterior y el criterio para elegir cada herramienta: [[04 - Arsenal de herramientas para SQL injection]].

> [!info]+ Fuentes
> - [SigmaHQ — reglas de web/proxy para SQLi](https://github.com/SigmaHQ/sigma/tree/master/rules/web) (formato y lógica de detección)
> - [Microsoft Learn — SQL Server Audit](https://learn.microsoft.com/en-us/sql/relational-databases/security/auditing/sql-server-audit-database-engine) · [pgAudit](https://www.pgaudit.org/) · [MySQL Enterprise Audit](https://dev.mysql.com/doc/refman/8.4/en/audit-log.html)
> - [OWASP — Logging Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Logging_Cheat_Sheet.html)
