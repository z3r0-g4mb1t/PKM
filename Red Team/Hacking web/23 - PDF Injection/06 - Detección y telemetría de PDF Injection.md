---
tags:
  - Web/Red-Team
  - PDF-Injection
  - Pentesting/Post-Explotacion
  - Tipo/Deteccion
Descripción: "El rastro asimétrico del sub-tema: el payload casi no se ve, pero el worker de renderizado deja la huella más delatora de todo el vault"
Fecha de actualización: 2026-12-27
Nota previa: "[[05 - Prevención de la generación de PDF]]"
Nota siguiente: "[[07 - Playbook de PDF Injection]]"
Area: "[[PDF Injection.base|PDF Injection]]"
---

La telemetría de este sub-tema es la más asimétrica de toda la familia de inyección: <mark style="background: #ADCCFFA6;">el `payload` entra por un campo de formulario que nadie inspecciona, pero su efecto —una petición saliente desde el backend— es de lo más visible que hay en una red corporativa</mark>. Un atacante que solo piensa en la petición HTTP de entrada subestima por completo el rastro que deja.

# Lo que registra cada capa

| Capa | Qué registra | Utilidad |
| - | - | - |
| Log de acceso web | La ruta del POST, **no el cuerpo** | <mark style="background: #FF5582A6;">Nula</mark>: el `payload` va en el cuerpo |
| Base de datos / cola de trabajos | <mark style="background: #FFB86CA6;">El valor del campo, tal cual</mark> | **Alta**: el `<iframe src=...>` queda guardado como el nombre del cliente |
| Log del *worker* de PDF | Errores del parser, *warnings*, timeouts | Alta |
| **Egress / proxy / firewall** | <mark style="background: #FF5582A6;">Toda conexión saliente del contenedor de render</mark> | **La fuente decisiva** |
| DNS interno | La resolución del dominio del Collaborator | Muy alta |
| El PDF generado | El `payload` renderizado, para siempre | Alta |
| APM (Sentry, Datadog) | La excepción del renderizador con el HTML de entrada | Muy alta |

> [!danger]+ La huella que delata: tráfico saliente desde el renderizador
> Un contenedor cuyo único trabajo es convertir HTML en PDF **no tiene ninguna razón legítima para hablar con Internet**. Cuando ese proceso resuelve `c8rj...oast.fun` y abre una conexión, <mark style="background: #FF5582A6;">no es una anomalía estadística: es una imposibilidad lógica</mark>. Cualquier SOC con visibilidad de egress lo caza en el primer intento, y la detección no necesita una firma — basta con la política.
>
> Para el atacante, la lectura es directa: **la SSRF ciega es la técnica más detectable del sub-tema, no la más sigilosa**. Es la intuición que hay que corregir: parece inofensiva porque no se ve nada en la respuesta, pero es la que escribe una línea en el firewall con tu dominio dentro.

Y el valor queda **persistido**: el nombre de cliente `<iframe src="http://169.254.169.254/">` sigue en la tabla `customers` meses después, visible para cualquier administrador y para el siguiente informe que se genere. <mark style="background: #8000E1A6;">A diferencia de una SQLi, aquí el `payload` no es efímero: se guarda como un dato de negocio</mark>, y ese registro es la prueba que acompaña al ticket de incidente.

# Las detecciones que funcionan

| Detección | Lógica | FP |
| - | - | - |
| **Egress desde el renderizador** | Cualquier conexión saliente no permitida desde el contenedor de PDF | <mark style="background: #FFB86CA6;">Cero</mark> |
| **Acceso a metadatos cloud** | `169.254.169.254` o sus codificaciones alternativas, desde cualquier proceso | Cero |
| Etiquetas HTML en campos de negocio | El valor de `nombre`, `dirección` o `concepto` contiene `<`, `>`, `src=`, `href=` | <mark style="background: #FFB86CA6;">Muy bajos</mark> |
| Esquemas peligrosos en la entrada | `file:`, `\\`, `php:`, `gopher:`, `&#102;ile:` | Cero |
| Picos de uso de memoria/CPU del *worker* | *Billion laughs*, oráculo de `@font-face` | Bajos |
| **Acciones en el PDF de salida** | El PDF entregado contiene `/JS`, `/AA`, `/SubmitForm`, `/Launch` | <mark style="background: #FF5582A6;">Cero</mark> — un PDF de facturación no las lleva |
| Timeout del *worker* | DoS del renderizador | Medios |

> [!success]+ La regla de una línea que cierra la clase B
> Validar el PDF **antes de entregarlo** y rechazarlo si contiene una acción. Un generador de facturas no produce `/JS` ni `/SubmitForm` jamás, así que el falso positivo es estructuralmente imposible, y es a la vez detección y mitigación.
> ```shell-session
> $ qpdf --qdf --object-streams=disable out.pdf - | grep -qE '/JS|/AA|/SubmitForm|/Launch'
> ```

# Perfil de ruido de cada técnica

| Técnica | Ruido | Por qué |
| - | - | - |
| `<b>test</b>` | <mark style="background: #FFB86CA6;">Mínimo</mark> | Indistinguible de un dato raro |
| `<img src=COLLABORATOR>` | <mark style="background: #FF5582A6;">Muy alto</mark> | Egress desde el renderizador + DNS + tu dominio en el log |
| `<iframe src=127.0.0.1>` | Alto | Conexión interna anómala |
| `file:///etc/passwd` | Alto | El esquema en el campo, y a menudo un error del parser |
| LFI con `btoa()` | Alto | Un PDF enorme lleno de base64 destaca en cualquier métrica |
| Oráculo de 5.250 `@font-face` | <mark style="background: #FF5582A6;">Muy alto</mark> | Pico de CPU/memoria; puede tumbar el *worker* |
| *Billion laughs* de mPDF | <mark style="background: #FF5582A6;">Incidente</mark> | 482 bytes → ~1 GB: es una DoS, no una prueba |
| Inyección en el formato (clase B) | <mark style="background: #FFB86CA6;">Bajo</mark> | Un `)` en un nombre no alerta a nadie |

> [!danger]+ Dos técnicas que son ataques de disponibilidad
> El *billion laughs* de mPDF y el oráculo de 5.250 `@font-face` de Dompdf **no son pruebas, son denegaciones de servicio**: uno consume ~1 GB de RAM desde 482 bytes, el otro satura el proceso a propósito. <mark style="background: #FF5582A6;">Contra producción, sin autorización explícita y por escrito, no se lanzan</mark>. Si hay que demostrar la clase, hazlo en la réplica local de la [[04 - Arsenal de herramientas para PDF Injection|nota 04]] y reporta el vector con la PoC local.

# Criterio operativo

1. **Asume que la SSRF ciega es tu petición más ruidosa**, no la más discreta. Úsala —es lo que confirma el bug— pero cuenta con que queda registrada, y declárala.
2. **Usa un dominio OOB desechable por engagement.** El dominio queda en el firewall, en el DNS y en la base de datos del cliente de forma permanente, y es lo que atribuye la actividad.
3. **Limpia tus `payloads` persistidos.** Un `<iframe>` en el nombre de un cliente queda ahí para siempre y aparecerá en los informes del cliente. Restaura el valor original cuando termines, y menciónalo en el informe si no puedes.
4. **No lances las técnicas de agotamiento de recursos** contra producción.
5. **Empieza por `<b>`, no por `<img>`.** Confirmar que el HTML se interpreta cuesta una petición silenciosa; gastar la petición ruidosa antes de saber si hay inyección siquiera es desperdiciarla.
6. **En el informe, recomienda `network_mode: none`** antes que la sanitización. Es la medida que cierra la clase entera y la que el cliente puede aplicar esta misma semana.

El procedimiento completo: [[07 - Playbook de PDF Injection]].

> [!info]+ Fuentes
> [OWASP — SSRF Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Server_Side_Request_Forgery_Prevention_Cheat_Sheet.html) · tokens de acción del formato: [ISO 32000-1:2008](https://opensource.adobe.com/dc-acrobat-sdk-docs/pdfstandards/PDF32000_2008.pdf) · vectores de agotamiento de recursos: [Hakai Security — PDF generators (jun-2026)](https://yokai.hakaisecurity.io/) · [`CWE-918` — SSRF](https://cwe.mitre.org/data/definitions/918.html) y [`CWE-80` — Improper Neutralization of Script-Related HTML Tags](https://cwe.mitre.org/data/definitions/80.html).
