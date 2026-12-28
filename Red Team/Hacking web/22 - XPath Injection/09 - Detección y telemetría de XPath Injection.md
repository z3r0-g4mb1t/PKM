---
tags:
  - Web/Red-Team
  - XPath
  - Pentesting/Post-Explotacion
  - Tipo/Deteccion
Descripción: "Qué deja escrito una XPath injection en logs y SIEM, por qué el WAF no la ve y cuál es la detección que de verdad la caza"
Fecha de actualización: 2026-12-27
Nota previa: "[[08 - Prevención de XPath Injection]]"
Nota siguiente: "[[10 - Playbook de XPath Injection]]"
Area: "[[XPath Injection.base|XPath Injection]]"
---

La XPath injection tiene una propiedad incómoda para el defensor y cómoda para el atacante: <mark style="background: #ADCCFFA6;">no hay un servidor intermedio que la registre</mark>. En SQLi hay un DBMS con su *slow query log*; en LDAP hay un directorio con su Event 1644. En XPath, la consulta se evalúa **dentro del proceso de la aplicación**, contra un fichero o un árbol en memoria. No existe un "XPath server" que logear.

<mark style="background: #FF5582A6;">Esa ausencia de telemetría nativa es la razón de que sea un bug que sobrevive años sin detectarse</mark>, y también la razón de que la detección eficaz tenga que vivir en la aplicación.

# Lo que hay, capa por capa

| Capa | Qué registra | Utilidad real |
| - | - | - |
| Log de acceso del servidor web | URL con la query string | <mark style="background: #FFB86CA6;">Alta</mark>: el `payload` va ahí, visible, si la inyección es por GET |
| Log de acceso, por POST | Solo la ruta, **no el cuerpo** | <mark style="background: #FF5582A6;">Nula</mark>: un login vulnerable por POST no deja rastro del `payload` |
| Log de errores de la app | La excepción del parser **y a menudo la expresión completa** | Muy alta — ver abajo |
| APM / error tracking (Sentry, Datadog, New Relic) | Traza, variables locales, la consulta construida | <mark style="background: #FFB86CA6;">La mejor fuente que existe</mark> |
| WAF | Lo que casa con alguna regla | Baja: no hay familia de XPath en el CRS |
| Fichero XML subyacente | Nada: la lectura no se audita | Nula |

> [!important]+ El log de errores es la caja negra del sub-tema
> Cada `'` de sondeo genera una excepción —`DOMXPath::query(): Invalid predicate`, `XPathEvalException`, `net.sf.saxon.trans.XPathException`— y <mark style="background: #8000E1A6;">la mayoría de frameworks escriben en ese log **la expresión XPath completa** que falló, con el `payload` dentro</mark>. Para el defensor es la mina: un `grep` de `Invalid predicate` en el log de errores recupera el historial entero del ataque, incluido el de un POST que el log de acceso no capturó.
>
> Para el atacante, la consecuencia es simétrica: los sondeos basados en error son **los más ruidosos** de todo el repertorio, aunque parezcan inofensivos. Un `' / '' / ' or '` son tres líneas en el log de errores con tu IP.

# La detección que de verdad funciona

No es de firma, es de contenido de campo. Las que un SOC competente escribe:

| Detección | Lógica | Falsos positivos |
| - | - | - |
| **Pico de excepciones del parser XML** | ≥N errores `XPath*Exception` / `Invalid predicate` en M minutos | <mark style="background: #FFB86CA6;">Casi ninguno</mark>: una app sana no lanza esos errores |
| Metacaracteres en campo de login | El `username` contiene `'`, `"`, `[`, `]`, `\|` | Bajos; un apóstrofo legítimo (`O'Brien`) es el único ruido |
| **Funciones XPath en la entrada** | La entrada contiene `count(`, `substring(`, `name(`, `string-length(`, `position(`, `php:function` | <mark style="background: #FF5582A6;">Cero</mark>: nadie escribe eso en un formulario |
| Enumeración por índices | Múltiples peticiones con `/*[` y un índice incremental | Cero |
| Volumen anómalo en un endpoint de búsqueda | Miles de peticiones con variación mínima en un parámetro | Medios: confundible con scraping |

> [!success]+ Si escribes una sola regla, que sea la tercera
> <mark style="background: #8000E1A6;">Alertar cuando un parámetro de entrada contiene el nombre de una función de la biblioteca central de XPath</mark> (`substring`, `string-length`, `count`, `name`, `position`, `contains`, `translate`, `local-name`) es la detección de mejor relación señal-ruido del sub-tema. Ningún usuario legítimo envía `count(/*)` en un campo de búsqueda. Y a diferencia de una regla sobre comillas, no se evade con encoding, porque se evalúa sobre el valor ya decodificado.
>
> La versión para PHP, que además cubre el camino a RCE: alertar ante `php:function` o `php:functionString` en **cualquier** entrada.

# Lo que el WAF no va a ver

<mark style="background: #ADCCFFA6;">El `OWASP Core Rule Set` no tiene familia de reglas de XPath injection</mark>: tiene `942*` para SQLi, `941*` para XSS, `932*` para RCE y `933*` para PHP. Un `payload` de XPath solo se bloquea si acumula puntuación de anomalía por reglas de **otra** familia. Esto produce dos efectos que conviene entender desde los dos lados:

- **Falso negativo del defensor**: `' or count(/*)>0 or '` no casa con ninguna regla de SQLi (no hay `union`, ni `--`, ni `1=1`), así que pasa limpio. El WAF da una falsa sensación de cobertura.
- **Falso positivo del atacante**: `' or '1'='1` **sí** casa con reglas de SQLi y se bloquea — y el pentester concluye "hay protección contra XPath", cuando lo que hay es protección contra SQLi que lo pilla de rebote. <mark style="background: #FFB8EBA6;">Reescribir el mismo ataque con sintaxis puramente XPath lo cuela</mark> ([[06 - Evasión de filtros y WAF en XPath|evasión]]).

Y el caso que invierte la intuición: **`php:function('system','id')` sí se bloquea**, pero no por ser XPath — por contener `system` y disparar las reglas `932*` de RCE. El vector de mayor impacto es, paradójicamente, el único que el WAF cubre de serie.

# Perfil de ruido de cada técnica

Para elegir con criterio durante un engagement:

| Técnica | Ruido | Por qué |
| - | - | - |
| Sondeo con `'` (error-based) | <mark style="background: #FF5582A6;">Alto</mark> | Una excepción por petición en el log de errores |
| Diferencial booleano (`' or '1'='1`) | Medio | Sin excepción, pero puede disparar reglas de SQLi del WAF |
| `' or count(/*)>0 or '` | <mark style="background: #FFB86CA6;">Bajo</mark> | Sin error, sin firma de WAF, 20 bytes |
| Volcado `\| //text()` | Medio-alto | Una respuesta anormalmente grande destaca en métricas |
| Extracción ciega | <mark style="background: #FF5582A6;">Alto por volumen</mark> | Miles de peticiones casi idénticas: la curva delata |
| Time-based cuadrático | <mark style="background: #FF5582A6;">Muy alto</mark> | Consume CPU del servidor; puede dispararse como incidente de **disponibilidad** |
| `php:function` | Alto | Lo cubren las reglas de RCE del WAF |

> [!danger]+ El `payload` temporal puede escalar a incidente de disponibilidad
> `count((//.)[count((//.))])` está diseñado para consumir CPU. Contra un documento XML grande y con suficientes peticiones concurrentes, <mark style="background: #FF5582A6;">no estás midiendo un oráculo: estás haciendo una denegación de servicio</mark>. Es la técnica del sub-tema con más probabilidad de generar una llamada del cliente, y la única que puede causar daño real. Úsala en serie, nunca en paralelo, y solo cuando los demás oráculos hayan fallado.

# Criterio operativo

1. **Empieza por el oráculo silencioso.** `' or count(/*)>0 or '` confirma la inyección sin generar una excepción y sin parecerse a nada que el WAF conozca. Guarda el sondeo con `'` para cuando necesites identificar el motor — y asume que esa petición queda escrita.
2. **Si el objetivo tiene APM, asume que todo queda grabado.** Sentry y similares capturan la expresión construida, no solo el error.
3. **Declara la ventana de la extracción ciega.** Miles de peticiones contra un endpoint de búsqueda es exactamente el patrón que un SOC investiga; avisar por adelantado ahorra una escalada.
4. **No uses el time-based en un objetivo en producción** salvo autorización explícita.
5. **En el informe, incluye la detección.** Recomendar *"alertar ante nombres de función XPath en la entrada"* vale más para el cliente que la lista de `payloads`, y no cuesta nada escribirlo.

El procedimiento completo está en [[10 - Playbook de XPath Injection]].

> [!info]+ Fuentes
> Familias de reglas del CRS: [OWASP Core Rule Set](https://coreruleset.org/docs/) · firmas de excepción por motor: [plantilla `xpath-error-based.yaml` de nuclei](https://github.com/projectdiscovery/nuclei-templates/blob/main/dast/vulnerabilities/injection/xpath-error-based.yaml) · biblioteca central de funciones (base de la regla de detección): [XPath 1.0 §4 (W3C)](https://www.w3.org/TR/1999/REC-xpath-19991116/#corelib) · [`CWE-643` — Improper Neutralization of Data within XPath Expressions](https://cwe.mitre.org/data/definitions/643.html).
