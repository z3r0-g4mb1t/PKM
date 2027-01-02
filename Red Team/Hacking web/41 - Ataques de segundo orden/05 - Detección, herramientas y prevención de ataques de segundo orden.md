---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Modern-Exploitation
  - Tipo/Deteccion
Descripción: "Nota de cierre del segundo orden: cómo detectarlo (lo verdaderamente difícil), qué herramientas ayudan, y cómo prevenirlo"
Fecha de actualización: 2026-12-21
Nota previa: "[[04 - Second-Order Command Injection]]"
Nota siguiente: "[[06 - Playbook de ataques de segundo orden]]"
Area: "[[Ataques de segundo orden.base|Ataques de segundo orden]]"
---

Nota de cierre del segundo orden: cómo **detectarlo** (lo verdaderamente difícil), qué **herramientas** ayudan, y cómo **prevenirlo**. Como el fallo separa inyección y trigger, la metodología es distinta de la de las vulnerabilidades de primer orden.

# Detección

## La técnica del canario

<mark style="background: #ADCCFFA6;">El método base: inyecta un **marcador único** en cada campo almacenable y luego busca dónde reaparece</mark>. Usa un canario distinto por campo para saber de dónde vino:

```text
username: canary_usr_9f3a
name:     canary_name_7b1c
bio:      canary_bio_e42d<script>...</script>
```

Después, **navega toda la app** buscando cada canario: perfiles, previews, feeds de actividad, exports (CSV/PDF), notificaciones/emails, paneles de admin, logs visibles, respuestas de error. <mark style="background: #FF5582A6;">Donde reaparezca el canario sin sanear, ahí está el punto de trigger</mark>. Si el payload activo (XSS, SQLi, command injection) se dispara en ese punto, tienes segundo orden.

## Modelar la interacción de funciones

El segundo orden nace de que **una función almacena** y **otra reutiliza** con controles distintos. La detección es un ejercicio de modelado:

- <mark style="background: #FFB86CA6;">**Whitebox**</mark>: busca en el código (1) **estado mutado antes de validar** (`$_SESSION['id']` del [[01 - Second-Order IDOR (whitebox)|IDOR]]), (2) **rutas/consultas/comandos construidos con varias entradas** donde el filtro cubre solo algunas (el [[03 - Second-Order LFI|LFI]]), y (3) **procesos en background** (logging, cron, reports) que consumen datos de perfil sin sanear (la [[04 - Second-Order Command Injection|command injection]]).
- **Blackbox**: cataloga los **efectos secundarios** de cada acción (¿qué se actualiza al hacer X?) y comprueba si algún efecto expone/ejecuta el dato sin revalidar. Presta atención a mensajes de debug que revelen mecanismos ocultos.

# Herramientas

No hay una bala de plata (el segundo orden es intrínsecamente manual), pero ayudan:

| Herramienta | Uso |
| - | - |
| **Burp Scanner** (Pro) | Detección de vulnerabilidades **stored** y **out-of-band**: inyecta en un punto y detecta el disparo en otro |
| **Burp Collaborator** / **interactsh** | Canal OOB para confirmar ejecución diferida (una command injection/SSRF de segundo orden que llama a casa) |
| **Scripts propios** | Enumerar referencias, sembrar canarios y rastrear su reaparición (como el script MD5 del [[02 - Second-Order IDOR (blackbox)\|IDOR blackbox]]) |
| **grep/semgrep** (whitebox) | Buscar patrones de código: `$_SESSION[...] =` antes de `check_`, `system(`, concatenación de rutas |

# Prevención

Los principios que cortan el segundo orden de raíz:

- <mark style="background: #8000E1A6;">**Validar ANTES de mutar estado**</mark>: nunca escribas una variable de sesión/global con input del usuario antes de comprobar el acceso ([[01 - Second-Order IDOR (whitebox)|IDOR whitebox]]).
- **Sanear en el punto de USO, no solo en el de entrada**: el dato puede entrar por un endpoint y usarse en otro; aplica el escape/parametrización donde se **consume** (query, comando, HTML, ruta), no confíes en que "ya se validó al entrar".
- **Cubrir TODAS las entradas** que componen una operación sensible (todas las variables de una ruta, todos los campos que llegan a un log/comando), no solo la obvia.
- **Autorización consistente**: revalida el acceso en **cada** endpoint que sirva el objeto, incluidos previews y efectos secundarios ([[02 - Second-Order IDOR (blackbox)|IDOR blackbox]]).
- **Coherencia de estado**: si una acción cambia una referencia lógica (username → ruta), propaga el cambio o desacopla (usa IDs internos inmutables).

> [!tip]+ Mentalidad
> El primer orden se caza fuzzeando entradas; el segundo orden se caza **entendiendo la app**. Cuando un input "seguro" no hace nada, no lo descartes: pregúntate *dónde más acaba ese dato*. Los mejores hallazgos `High`/`Critical` en programas maduros suelen ser de segundo orden, precisamente porque los escáneres no los ven.

Todo esto puesto en orden de ejecución, con tabla de señales y criterio de abandono: [[06 - Playbook de ataques de segundo orden]].

Cerramos el segundo orden. Último sub-tema del módulo: los [[00 - Introducción a los WebSockets|WebSockets]].

## Referencias

- PortSwigger — [Finding and exploiting blind/stored vulnerabilities](https://portswigger.net/burp/documentation/scanner)
- OWASP — [Code Review Guide](https://owasp.org/www-project-code-review-guide/)
- HTB Academy — *Modern Web Exploitation Techniques* (base, 2023)
