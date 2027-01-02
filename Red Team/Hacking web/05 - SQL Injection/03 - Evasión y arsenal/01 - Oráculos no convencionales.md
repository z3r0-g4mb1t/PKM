---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
Descripción: "Todo canal observable sirve de oráculo binario: error condicional, longitud, código HTTP, redirección, caché y tiempo, con cómo validar y medir la señal"
Fecha de actualización: 2026-12-10
Nota previa: "[[00 - Inyección en identificadores y cláusulas no parametrizables]]"
Nota siguiente: "[[02 - Evasión de filtros y WAF a fondo]]"
Area: "[[SQLi Evasión y arsenal.base|SQLi Evasión y arsenal]]"
---
El [[01 - Introducción a Blind SQL Injection|oráculo]] es la abstracción central de la SQLi a ciegas: una función que responde `True`/`False` a una condición SQL. HTB lo construye sobre dos canales (contenido y tiempo). <mark style="background: #ADCCFFA6;">En la práctica, **cualquier cosa observable y controlable** de la respuesta sirve de oráculo</mark>, y conocer el catálogo completo es lo que permite explotar inyecciones que parecen mudas. Esta nota es ese catálogo, ordenado de la señal más limpia a la más ruidosa.

# El principio: un bit por diferencia

Un oráculo solo necesita **dos estados distinguibles y controlables por una condición SQL**. No importa qué sean los estados; importa que:

1. La condición verdadera produzca el estado A y la falsa el estado B, de forma **consistente**.
2. La diferencia **no** la produzca otra cosa (un token que rota, un anuncio, la hora).

<mark style="background: #8000E1A6;">Fallar el punto 2 es la causa número uno de datos extraídos corruptos</mark>: un canal que parece distinguir pero que varía por su cuenta devuelve un valor plausible y falso. De ahí que cada canal lleve asociada una forma de validarlo antes de confiar.

# Catálogo de canales

## 1. Contenido (boolean clásico)

Un texto, un campo del JSON, el número de filas. El más limpio cuando existe. Discriminante preferido: una **cadena literal** presente en un caso y ausente en el otro, no la longitud. Validación: dos condiciones de resultado conocido (`1=1` vs `1=0`).

## 2. Error condicional

El canal que HTB omite y el que más veces salva un engagement, porque funciona cuando la respuesta es **byte a byte idéntica** salvo por el código de estado o la presencia de un 500.

```sql
-- MSSQL / PostgreSQL: división por cero si la condición es verdadera
' AND 1=(SELECT CASE WHEN (<cond>) THEN 1/0 ELSE 1 END)--
-- MySQL: subconsulta que devuelve dos filas (error) si es verdadera
' AND (SELECT IF((<cond>), (SELECT 1 UNION SELECT 2), 1))--
```

<mark style="background: #FFB86CA6;">Es rápido (como boolean) y viable donde boolean por contenido no distingue nada</mark>. El detalle de por qué y cuándo usarlo está en [[06 - SQL Injection basada en errores|error-based]].

## 3. Diferencia de longitud

La respuesta mide distinto según la condición, aunque el texto "parezca" igual. <mark style="background: #FF5582A6;">El canal más traicionero</mark>: un token CSRF, un timestamp, un ID de sesión o un banner publicitario cambian la longitud por su cuenta. Validación obligatoria: envía la **misma** petición tres veces sin payload y comprueba que la longitud es estable. Si no lo es, descarta este canal.

## 4. Código de estado HTTP

`200` vs `500`, o `200` vs `404`. Robusto, salvo que un WAF también devuelva `403`/`500` y contamine la señal. <mark style="background: #FFB8EBA6;">Ventaja: si hay más de dos códigos distinguibles, transmite más de un bit por petición</mark> (`log₂3 ≈ 1,58`).

## 5. Redirección

La app redirige (`302`) en un caso y no en otro, o a destinos distintos. Se lee con `allow_redirects=False` en `requests`. Habitual en flujos de login: credenciales válidas → `302 /dashboard`, inválidas → `200` con el formulario.

## 6. Caché / tiempo de primera vs segunda petición

Si la consulta cachea su resultado, la **segunda** petición idéntica es más rápida; forzar o no el cacheo según la condición es un oráculo temporal indirecto, menos ruidoso que `SLEEP`. Raro, pero aparece en APIs con capa de caché.

## 7. Tiempo (time-based)

El último recurso: lento, frágil, no paralelizable con seguridad. Reservado para cuando no hay **ninguna** otra diferencia. Todo el detalle —umbral, calibración, trade-off del `DELAY`— en [[07 - Diseño del oráculo temporal]].

## 8. Out-of-band (no es oráculo)

Cuando puedes forzar una conexión saliente, no interrogas bit a bit: envías el dato entero en una petición. Es siempre la mejor opción si está disponible → [[09 - Exfiltración Out-of-Band por DNS]].

# Tabla de decisión

| Canal | Velocidad | Fiabilidad | Bits/petición | Validación mínima |
| - | - | - | - | - |
| Contenido (cadena) | Alta | Alta | 1 | `1=1` vs `1=0` |
| Error condicional | Alta | Alta | 1 | 500 estable en caso verdadero |
| Longitud | Alta | **Baja** | 1 | 3 medidas sin payload estables |
| Código HTTP | Alta | Media-alta | 1–1,58 | el WAF no contamina el código |
| Redirección | Alta | Alta | 1 | `allow_redirects=False` |
| Tiempo | Baja | Baja | 1 | línea base + escalado proporcional |
| OOB | Alta | Alta | todo | callback recibido con nonce |

# El orden de pruebas en un engagement real

```mermaid
flowchart TD
    A[Inyección confirmada,<br/>sin salida directa] --> B{¿Cambia algún<br/>texto/JSON?}
    B -- Sí --> C[Contenido: el más limpio]
    B -- No --> D{¿Cambia el<br/>código HTTP?}
    D -- Sí --> E[Error condicional]
    D -- No --> F{¿Conexión<br/>saliente posible?}
    F -- Sí --> G[OOB: un disparo]
    F -- No --> H[Tiempo: último recurso]
```

<mark style="background: #8000E1A6;">Probar en este orden ahorra horas</mark>: cada escalón hacia abajo es más lento y más ruidoso. El error que cuesta caro es saltar directo al time-based —el canal de los tutoriales— sin comprobar antes si el código de estado o una cadena ya distinguían los dos casos.

> [!warning]+
> Sea cual sea el canal, el oráculo debe distinguir **tres** resultados, no dos: `True`, `False` y `Unknown` (petición fallida, 429, timeout). Colapsar `Unknown` en `False` corrompe la extracción en silencio — el contrato del oráculo está en [[03 - Diseño del oráculo booleano]].

Este orden de pruebas, integrado en el procedimiento completo de una ciega, está en [[15 - Playbook de Blind SQL Injection]].

Con el oráculo construido sobre el canal adecuado, el otro gran obstáculo es el filtro o el WAF que se interpone entre tu payload y el motor: [[02 - Evasión de filtros y WAF a fondo]].

> [!info]+ Fuentes
> - [PortSwigger — Blind SQL injection](https://portswigger.net/web-security/sql-injection/blind) (canales: condicional, error condicional, tiempo, OOB)
> - [OWASP WSTG — Blind SQL Injection](https://owasp.org/www-project-web-security-testing-guide/latest/4-Web_Application_Security_Testing/07-Input_Validation_Testing/05-Testing_for_SQL_Injection) (inferencia por diferencias observables)
