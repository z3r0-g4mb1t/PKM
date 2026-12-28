---
tags:
  - Web/Red-Team
  - LDAP
  - Pentesting/Post-Explotacion
  - Tipo/Deteccion
Descripción: "Qué queda registrado de una inyección LDAP en el DS, en AD y en el SIEM, y por qué el comodín que facilita la explotación es justo lo que te delata"
Fecha de actualización: 2026-12-27
Nota previa: "[[06 - Prevención de LDAP Injection]]"
Nota siguiente: "[[08 - Playbook de LDAP Injection]]"
Area: "[[LDAP Injection.base|LDAP Injection]]"
---

El material de referencia trata la LDAP injection como si ocurriera en el vacío. No ocurre: <mark style="background: #ADCCFFA6;">cada filtro que inyectas viaja a un Directory Server que es, por diseño, una pieza de infraestructura monitorizada</mark> — y en un dominio Windows, auditada por el equipo de identidad. Esta nota es lo que el defensor ve, y lo que de ello se deduce para operar.

La tesis en una frase: <mark style="background: #FF5582A6;">el comodín que hace trivial la explotación es exactamente lo que dispara la telemetría</mark>, porque los umbrales de registro de un directorio están calibrados sobre el **número de entradas visitadas**.

# Capa 1 · La aplicación

Lo primero que se registra no es LDAP, es HTTP. Lo que queda:

| Fuente | Qué contiene | Qué delata |
| - | - | - |
| Log de acceso del servidor web | URL, query string, código, `User-Agent` | Un `%28%7C%28%26` en la query es ilegible para un humano pero trivial para una regex |
| Log de autenticación de la app | Usuario intentado, resultado, timestamp | <mark style="background: #FFB86CA6;">Un usuario literal `*` o `admin)(|(&` en el campo "username" es una firma perfecta</mark> |
| Excepciones del framework | `InvalidSearchFilterException`, `filterError` | Un pico de excepciones del mismo tipo desde una IP |
| APM / error tracking (Sentry, Datadog) | La traza con el filtro construido | <mark style="background: #FF5582A6;">A menudo incluye la cadena de filtro completa</mark>, que el log de acceso no tiene |

> [!warning]+ El log de autenticación es el canal más olvidado
> En un pentest se piensa en el WAF y se olvida que **cada intento fallido queda con el nombre de usuario tal cual se envió**. Un operador que revise la tabla de intentos fallidos ve una columna con `*`, `admin*`, `a*`, `b*`, `c*`… <mark style="background: #8000E1A6;">No hace falta un SIEM para detectar eso: hace falta ordenar por fecha y mirar</mark>. Y a diferencia de un WAF, ese log no se puede evadir con encoding: la app guarda el valor ya decodificado.

# Capa 2 · El Directory Server

## OpenLDAP (`slapd`)

El nivel de registro se controla con la directiva `loglevel`, que es **aditiva** y manda a syslog (`LOG_LOCAL4`):

| Valor | Keyword | Qué registra (texto del manual) |
| - | - | - |
| 32 (`0x20`) | `filter` | *"search filter processing"* |
| **256** (`0x100`) | **`stats`** | *"connections, LDAP operations, results **(recommended)**"* |
| 512 (`0x200`) | `stats2` | *"stats log entries sent"* |
| 8 | `conns` | *"connection management"* |
| 16 | `BER` | *"print out packets sent and received"* |

<mark style="background: #ADCCFFA6;">El dato que importa: `loglevel stats` está activo **por defecto**</mark>. La frase está en el *Administrator's Guide* §6.2.1.5, no en el `man` —*"Basic stats logging is configured by default"*—, y es la única de las dos fuentes que lo afirma: `slapd.conf(5)` se limita a marcar ese nivel como *"(recommended)"*. Consecuencia: un `slapd` recién instalado ya registra conexiones, operaciones y resultados de cada búsqueda, sin que nadie lo active.

<mark style="background: #FFB8EBA6;">El contrapunto está en el mismo manual</mark>: *"if loglevel is set to 0, no logging occurs"*. Un administrador que haya puesto `loglevel 0` apaga el registro entero del directorio — no solo baja el detalle.

> [!important]+ Lo que la documentación **no** afirma, y conviene no inventarse
> El nivel `filter` se describe como *"search filter processing"*, no como "registra el texto del filtro", y la página no muestra una línea de log de ejemplo. <mark style="background: #FFB8EBA6;">Afirmar que `slapd` escribe el filtro literal a syslog por defecto sería ir más allá de la fuente</mark>. Lo verificable es: el nivel `stats` está activo por defecto y registra operaciones y resultados — suficiente para que un barrido de miles de búsquedas sea visible como volumen aunque el filtro no se transcriba. Si necesitas saberlo con certeza en un engagement concreto, la respuesta está en el syslog del objetivo, no en una nota.

## Active Directory — aquí sí, el filtro literal

AD tiene un mecanismo de diagnóstico que, cuando está activo, <mark style="background: #FF5582A6;">escribe la cadena de filtro completa junto a la IP del cliente</mark>: el **Event ID 1644** en el log *Directory Service*.

```powershell
# Habilitarlo (lado defensor). No requiere reinicio.
Set-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\NTDS\Diagnostics" `
    -Name "15 Field Engineering" -Value 5
```

| Clave de registro | Tipo | Valor por defecto |
| - | - | - |
| `HKLM\SYSTEM\CurrentControlSet\Services\NTDS\Diagnostics\Field Engineering` | — | **0** (desactivado) |
| `…\NTDS\Parameters\Expensive Search Results Threshold` | DWORD | **10.000** entradas visitadas |
| `…\NTDS\Parameters\Inefficient Search Results Threshold` | DWORD | **1.000** entradas visitadas |
| `…\NTDS\Parameters\Search Time Threshold (msecs)` | DWORD | **30.000** ms |

Y los campos que registra el evento, según Microsoft — *"The event contains:"*:

> Client IP and port · **Starting Node** · **Filter** · **Search scope** · Attribute selection · Server controls · **Visited entries** · Returned entries

Las versiones mejoradas añaden *Used indexes*, *Search time* y *Attributes Preventing Optimization*.

> [!danger]+ La consecuencia operativa, que es la razón de ser de esta nota
> Con `Field Engineering = 5`, cada búsqueda que supere el umbral deja en el log del controlador de dominio <mark style="background: #FF5582A6;">tu IP, tu puerto y **el filtro exacto que inyectaste**</mark>. Y los umbrales se miden en **entradas visitadas**:
> - Un `(uid=admin*)` visita pocas entradas → **por debajo** de los 1.000/10.000 → no se registra por esa vía.
> - Un `(uid=*)` o un `(objectClass=*)` inyectado visita **todo el dominio** → expensive por definición → se registra, con el filtro, si el diagnóstico está activo.
>
> <mark style="background: #8000E1A6;">Dicho de otro modo: el `payload` más cómodo es el más ruidoso, y el más quirúrgico es el más silencioso</mark>. Si el objetivo es demostrar el bug, `admin*` basta y es casi invisible; el volcado total se reserva para cuando el informe lo exija y el cliente lo haya autorizado.
>
> Contrapartida honesta para el pentester: `Field Engineering` **no está activo por defecto** y Microsoft lo plantea como herramienta de troubleshooting puntual. En la mayoría de dominios estará a 0 — pero no cuentes con ello en un cliente con un equipo de identidad competente, ni en uno que haya tenido una incidencia de rendimiento LDAP (que es justo cuando se enciende y se olvida encendido).

## Lo que se registra pase lo que pase

Aunque el diagnóstico esté apagado, quedan rastros que ninguna configuración desactiva:

| Evento / señal | Qué lo genera |
| - | - |
| **4625** (Windows: logon fallido) | Cada bind fallido que la app traduzca a un intento de logon |
| **4740** (cuenta bloqueada) | <mark style="background: #FF5582A6;">La fuerza bruta de usuarios reales</mark>. Es un incidente, no un hallazgo |
| **4771 / 4768** (Kerberos pre-auth fallida) | Si la app autentica contra AD vía Kerberos |
| Contadores de rendimiento de NTDS | Un pico de `LDAP Searches/sec` desde un único cliente |
| Conexiones LDAP | Volumen anómalo desde la IP del servidor de aplicaciones |

# Capa 3 · WAF y SIEM

<mark style="background: #ADCCFFA6;">Los WAF comerciales no modelan sintaxis LDAP</mark>. El `OWASP Core Rule Set` tiene familias para SQLi (`942*`), XSS (`941*`) y RCE (`932*`), pero no un equivalente de inyección de filtro — lo que bloquea es colateral, por puntuación de anomalía acumulada de reglas genéricas sobre paréntesis y comodines. Consecuencia doble: pasas con facilidad, pero **si te bloquean no sabrás por qué**, porque la regla que casó no describe tu ataque.

En el SIEM, las detecciones que de verdad se escriben contra esto son conductuales, no de firma:

| Detección | Lógica | Por qué funciona |
| - | - | - |
| Usuario con metacaracteres | El campo *username* contiene `*`, `(`, `)`, `\|`, `&` o `\` | <mark style="background: #FFB86CA6;">Casi no hay falsos positivos</mark>: ningún nombre legítimo los lleva |
| Enumeración por prefijo | ≥N intentos desde una IP con usuarios de 1-3 caracteres, incrementales | Es la firma exacta de la extracción carácter a carácter |
| Un cliente, muchos usuarios | Una IP intentando >N usuarios distintos en <M minutos | *Password spraying* y enumeración comparten esta firma |
| Búsqueda cara repentina | Event 1644 con *Visited entries* anómalo desde un cliente que nunca hace eso | El volcado del directorio |
| Fallos con `filterError` | Pico de la misma excepción desde una IP | Sondeo de metacaracteres |

> [!important]+ Si escribes la regla (lado defensor)
> La detección de mayor rendimiento y menor coste es la primera: **alertar cuando el campo de usuario de un login contiene un metacarácter de filtro LDAP**. Se implementa en una línea, no necesita el log del DS y detecta tanto el sondeo como la explotación. <mark style="background: #8000E1A6;">Y es la que un atacante no puede evadir con encoding</mark>, porque se evalúa sobre el valor ya decodificado que la aplicación va a usar.

# Qué hacer con esto como atacante

No es una lista de evasión mágica —no la hay para un directorio—, es criterio:

1. **Un usuario de prueba, no cuentas reales.** Si confirmaste el bug con `test)(|(objectClass=*`, no hace falta repetirlo contra `admin`: evitas el 4740 y el incidente.
2. **Prefiere el `payload` quirúrgico.** `admin*` en lugar de `*`; una rama (`ou=services`) en lugar de la raíz. Menos entradas visitadas = por debajo del umbral.
3. **Cuenta las peticiones.** Una extracción ciega son miles. Con búsqueda binaria por rangos son cientos. Es la misma optimización de la [[03 - Exfiltración de datos y explotación ciega|nota 03]], ahora con un segundo motivo: ruido.
4. **No fuerza-brutees usuarios cuando puedas preguntar una vez.** `(uid=*)` con resultados visibles sustituye a 500 peticiones de `(uid=a*)`, `(uid=b*)`… pero es la búsqueda cara. Elige según qué telemetría te preocupe más: volumen o coste.
5. **Asume que el filtro queda escrito.** Si en el informe hay un `payload`, en el log del cliente también. Decláralo en el apartado de actividad del pentest: ahorra una investigación de incidente a su SOC y da credibilidad al informe.

> [!warning]+ La trampa de la ventana de tiempo
> Una extracción ciega de un atributo de 20 caracteres son horas a ritmo prudente. <mark style="background: #FFB8EBA6;">Una sesión de tres horas contra un login corporativo es visible aunque cada petición individual sea limpia</mark>: lo que destaca no es el `payload`, es la curva. Si el engagement lo permite, trocea en ventanas y cambia de IP de salida entre ellas; si no, declara la ventana por adelantado al punto de contacto.

El procedimiento completo, de principio a fin, está en [[08 - Playbook de LDAP Injection]].

> [!info]+ Fuentes
> `loglevel`, sus keywords y su valor por defecto: [OpenLDAP Admin Guide §6.2.1.5](https://www.openldap.org/doc/admin26/slapdconfig.html) (*"Basic stats logging is configured by default"*) y [`slapd.conf(5)`](https://www.openldap.org/software/man.cgi?query=slapd.conf) (texto literal de cada nivel), ambas verificadas el 2026-12-27 · Event 1644, claves de registro y umbrales: [Microsoft — Use Event1644Reader.ps1 to analyze LDAP query performance](https://learn.microsoft.com/en-us/troubleshoot/windows-server/active-directory/event1644reader-analyze-ldap-query-performance) · campos del evento: [Microsoft — Directory Services component updates, «1644 Event improvements»](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/manage/component-updates/directory-services-component-updates) · [OWASP Core Rule Set](https://coreruleset.org/). Verificado el 2026-12-27.
