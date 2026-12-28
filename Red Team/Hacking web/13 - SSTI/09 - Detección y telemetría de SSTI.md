---
tags:
  - Web/Red-Team
  - Pentesting/Post-Explotacion
  - Server-Side/SSTI
  - Tipo/Deteccion
Descripción: "Por qué {{7*7}} es invisible y el gadget es un grito: la excepción del motor como mejor fuente y el salto de capa que delata toda SSTI explotada"
Fecha de actualización: 2026-12-27
Nota previa: "[[08 - Arsenal de herramientas SSTI]]"
Nota siguiente: "[[10 - Playbook de SSTI]]"
Area: "[[SSTI.base|SSTI]]"
---

La telemetría de la SSTI tiene un escalón muy marcado: <mark style="background: #ADCCFFA6;">la fase de detección es casi invisible y la de explotación es de lo más ruidoso que existe</mark>. Entre `{{7*7}}` y `{{cycler.__init__.__globals__.os.popen('id').read()}}` no hay un salto de sofisticación: hay un salto de **capa de detección**, y conviene saber exactamente dónde está.

# Lo que registra cada capa

| Capa | Qué ve | Utilidad |
| - | - | - |
| Log de acceso web | `?name={{7*7}}` si va por GET | Media: está ahí, pero nadie lo mira |
| Log de acceso, por POST | Solo la ruta | <mark style="background: #FF5582A6;">Nula</mark> |
| **Log de errores / APM** | La excepción del motor **con la plantilla que falló** | <mark style="background: #FFB86CA6;">La mejor fuente</mark> |
| Telemetría de procesos (auditd, Falco, EDR) | El `execve` que lanza el gadget | **Decisiva** en la fase de RCE |
| Egress / proxy | La conexión saliente del `payload` OOB | Decisiva |
| Base de datos | <mark style="background: #FFB86CA6;">El `payload` persistido como dato de negocio</mark> | Alta y permanente |
| WAF | Lo que casa con la familia de reglas de SSTI del CRS | Media |

> [!important]+ La excepción del motor es la caja negra del sub-tema
> El polyglot `${{<%[%'"}}%\` está **diseñado** para romper la sintaxis de cualquier motor, así que su resultado esperado es una excepción: `jinja2.exceptions.TemplateSyntaxError`, `Twig\Error\SyntaxError`, `freemarker.core.ParseException`. <mark style="background: #8000E1A6;">Y los frameworks escriben en el log —o mandan al APM— **la plantilla completa** que falló, con tu `payload` dentro</mark>.
>
> Consecuencia para el atacante: **el polyglot es tu petición más ruidosa**, justo la que parece más inocua. Si hay sigilo de por medio, confirma con `{{7*7}}` —que no genera excepción alguna— y guarda el polyglot para cuando necesites el nombre del motor y asumas el coste.

Y el `payload` **persiste**. Un nombre de perfil con `{{7*7}}` queda guardado en la tabla de usuarios; cada vez que alguien renderiza esa plantilla —un email, un informe mensual— el `49` reaparece. <mark style="background: #FFB8EBA6;">Es la razón por la que muchas SSTI se descubren meses después</mark>, cuando un administrador ve un `49` donde debería haber un nombre.

# El salto de capa que lo delata todo

```text
Fase 1 · Detección      {{7*7}} → 49
         Rastro: una cadena rara en un log que nadie lee. Sin excepción, sin proceso, sin red.

Fase 2 · Fuga           {{ config.items() }}
         Rastro: ninguno nuevo. Sigue siendo un render normal que devuelve mucho texto.

Fase 3 · Gadget → RCE   {{ cycler.__init__.__globals__.os.popen('id').read() }}
         Rastro: un execve con padre python/php-fpm/node.
         → Aquí dejas de ser un problema de la aplicación y pasas a ser
           un problema del EDR. Y esa capa SÍ está vigilada.
```

<mark style="background: #FF5582A6;">El instante en que el gadget llama a `popen`, `system` o `child_process`, la SSTI deja de ser una anomalía de texto y se convierte en la misma señal que una [[13 - Telemetría y caza en Linux|command injection]]</mark>: un proceso hijo de un servidor web. Toda la telemetría de esa nota aplica íntegra a partir de ese punto, y ninguna evasión de filtro de plantilla la toca.

# Las detecciones que funcionan

| Detección | Lógica | FP |
| - | - | - |
| **Excepciones del motor de plantillas** | ≥N `TemplateSyntaxError` / `Twig\Error` en M minutos | <mark style="background: #FFB86CA6;">Casi ninguno</mark> |
| **Sintaxis de plantilla en campos de negocio** | El valor contiene `{{`, `${`, `{%`, `<%`, `#{` | Bajos |
| **Dunders de Python en la entrada** | `__class__`, `__globals__`, `__init__`, `__builtins__`, `__import__` | <mark style="background: #FF5582A6;">Cero</mark> |
| Nombres de gadget conocidos | `cycler`, `lipsum`, `joiner`, `namespace`, `_self.env` | Cero |
| `execve` con padre web | Lo de la [[13 - Telemetría y caza en Linux\|nota de CMDi]] | Cero |
| Acceso a `config` o a `SECRET_KEY` | La respuesta contiene `SECRET_KEY` o `SQLALCHEMY` | Cero |
| Salida anómala en un campo | Un campo de nombre devuelve 4 KB de texto | Bajos |

> [!success]+ Si solo escribes dos reglas
> **Una**: alertar ante cualquier excepción del motor de plantillas — una aplicación sana no las lanza nunca, y el polyglot garantiza una. **Dos**: alertar ante `__globals__`, `__class__` o `__import__` en cualquier parámetro de entrada. <mark style="background: #8000E1A6;">Ningún usuario legítimo escribe un doble guion bajo en un formulario</mark>, y la regla se evalúa sobre el valor ya decodificado, así que no se esquiva con encoding.
>
> El matiz honesto: la segunda regla **no** cubre los `payloads` de la [[04 - Evasión de filtros y sandbox en SSTI|nota 04]], que mueven precisamente esos tokens a `request.args` para que no aparezcan en la plantilla. Por eso la primera regla —la excepción— y la telemetría de procesos son las que de verdad aguantan; una blacklist de tokens es la capa que el atacante competente ya sabe rodear.

# El WAF: aquí sí hay reglas, pero con un agujero

A diferencia de XPath y LDAP, el `OWASP Core Rule Set` **sí** tiene cobertura de SSTI dentro de la familia de inyección de plantillas, y nuclei mantiene una categoría DAST `ssti` propia. Los `payloads` canónicos de PayloadsAllTheThings están catalogados.

<mark style="background: #FFB86CA6;">El agujero está en los `payloads` que no contienen nada sospechoso</mark>:

```text
{{7*7}}                                    ← detectado por firma
{{ ()|attr(request.args.a)|attr(...) }}    ← ni un dunder, ni un nombre de función:
                                              los tokens viajan en la query string
{{ request['application']['__globals__'] }} ← notación [] en vez de punto
```

El `payload` por `request.args` no es solo evasión de filtro de aplicación: <mark style="background: #8000E1A6;">es evasión del WAF **y** del SIEM a la vez, porque el token prohibido nunca aparece en el campo que ambos inspeccionan</mark> — aparece en otro parámetro, inofensivo en apariencia. Es el motivo por el que la detección de SSTI madura se construye sobre la excepción y sobre el `execve`, no sobre el contenido del campo.

# Perfil de ruido

| Técnica | Ruido | Por qué |
| - | - | - |
| `{{7*7}}` | <mark style="background: #FFB86CA6;">Mínimo</mark> | Sin excepción, 7 bytes, indistinguible de basura |
| `{{7*'7'}}` | Mínimo | Ídem |
| Polyglot `${{<%[%'"}}%\` | <mark style="background: #FF5582A6;">Alto</mark> | Excepción garantizada + firma de WAF |
| `{{ config.items() }}` | Bajo | Render normal; solo destaca por volumen de salida |
| Gadget con dunders | Alto | Firma de WAF y de SIEM |
| Gadget vía `request.args` | <mark style="background: #FFB86CA6;">Bajo</mark> | Los tokens no están en el campo inspeccionado |
| `popen('id')` | <mark style="background: #FF5582A6;">Máximo</mark> | Salta a la capa de telemetría de procesos |
| Shell inversa | Máximo | Proceso + red + alerta de proxy |

# Criterio operativo

1. **`{{7*7}}` primero, polyglot después y solo si hace falta el nombre del motor.** El coste de las dos peticiones no se parece en nada.
2. **Asume que todo `payload` que metas en un campo persistido se queda ahí.** Restaura el valor original al terminar y declara en el informe los que no pudiste limpiar.
3. **La fase de RCE es la frontera.** Hasta `{{ config.items() }}` eres una anomalía de texto; con `popen` eres un proceso hijo de `php-fpm`. Si el engagement exige sigilo, para antes de esa línea: la fuga de `SECRET_KEY` ya demuestra el impacto, y permite forjar sesiones sin ejecutar un solo comando.
4. **Confirma la versión antes de intentar un escape de sandbox.** `{{ lipsum.__globals__["jinja2"].__version__ }}` cuesta una petición silenciosa; un intento fallido de explotar `CVE-2025-27516` contra un Jinja2 parcheado cuesta una excepción en el log.
5. **En el informe, recomienda la detección por excepción.** Vale más que la lista de `payloads` y el cliente puede implementarla en una tarde.

El procedimiento completo: [[10 - Playbook de SSTI]].

> [!info]+ Fuentes
> [OWASP Core Rule Set](https://coreruleset.org/docs/) · categorías DAST verificadas en [`projectdiscovery/nuclei-templates`](https://github.com/projectdiscovery/nuclei-templates/tree/main/dast/vulnerabilities) el 2026-12-27 · [`CWE-1336` — Improper Neutralization of Special Elements Used in a Template Engine](https://cwe.mitre.org/data/definitions/1336.html) · [Jinja2 — excepciones](https://jinja.palletsprojects.com/en/stable/api/#exceptions).
