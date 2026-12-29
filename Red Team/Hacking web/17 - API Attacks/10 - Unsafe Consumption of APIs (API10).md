---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - API
Descripción: "La cadena de suministro aplicada a las APIs: webhooks sin firmar, verificación de firma rota de cinco maneras e inyección de segundo orden desde un tercero"
Fecha de actualización: 2026-12-29
Nota previa: "[[09 - Improper Inventory Management (API9)]]"
Nota siguiente: "[[11 - Autorización a escala - la matriz rol x endpoint]]"
Area: "[[API Attacks.base|API Attacks]]"
---

`Unsafe Consumption of APIs` ocurre cuando <mark style="background: #ADCCFFA6;">una API **confía ciegamente** en los datos que recibe de otra API</mark>, relajando la validación "porque viene de una fuente reputada". Es la **cadena de suministro** aplicada a las APIs. OWASP mapea la categoría a `CWE-20` (validación de entrada), `CWE-200` y `CWE-319`; `CWE-1357: Reliance on Insufficiently Trustworthy Component` capta bien la idea pero **no es el CWE oficial** de API10:2023.

El cambio de perspectiva es este: hasta aquí la API era el servidor y el atacante el cliente. <mark style="background: #8000E1A6;">Aquí la API es el **cliente**</mark>, y el atacante controla —o influye en— el servidor al que llama.

# Los riesgos de la comunicación API↔API

| Riesgo | Qué implica |
| - | - |
| **Transmisión insegura** | Canales sin cifrar → interceptación (`CWE-319`) |
| <mark style="background: #FFB86CA6;">**Validación inadecuada**</mark> | No sanear lo que devuelve el tercero antes de procesarlo o reenviarlo |
| **Autenticación débil** | Auth pobre entre servicios → acceso no autorizado |
| **Sin rate-limiting** | Un servicio satura a otro → `DoS` en cascada |
| **Monitorización insuficiente** | El flujo API↔API no suele estar en ningún panel |

# El vector principal: el webhook

Un endpoint de webhook es, por definición, <mark style="background: #FF5582A6;">una ruta de escritura sin autenticación de usuario</mark>, alcanzable desde internet y conectada directamente a la lógica de negocio: confirma pagos, activa suscripciones, despliega código. Lo único que lo separa de un atacante es la verificación de la firma.

## Cómo se firma bien

El patrón de la industria —el de Stripe es el canónico— es un HMAC sobre el cuerpo **crudo** más un *timestamp*:

```http
POST /webhooks/stripe HTTP/1.1
Stripe-Signature: t=1798765432,v1=5257a869e7ecebeda32affa62cdca3fa51cad7e77a0e56ff536d0ce8e108d8bd
Content-Type: application/json

{"id":"evt_1...","type":"payment_intent.succeeded",...}
```

El valor firmado es `t` + `.` + el cuerpo exacto, con **HMAC-SHA256** y el secreto del endpoint (`whsec_…`). El receptor recalcula y compara con `v1`, y rechaza si el `t` queda fuera de la ventana de tolerancia (cinco minutos por defecto en Stripe).

## Las cinco formas de romperlo

Cada una es un hallazgo distinto, y las cinco se ven en producción:

| Fallo | Consecuencia | Cómo se detecta |
| - | - | - |
| **No se verifica nada** | Cualquiera falsifica eventos: pagos confirmados, planes activados | Manda un evento válido con firma basura. Si responde `200` y surte efecto, está |
| **Se verifica sobre el cuerpo ya parseado** | El framework reserializa el JSON y el HMAC se calcula sobre bytes distintos → el equipo "arregla" el fallo desactivando la verificación | Revisa si el middleware de JSON corre antes del handler |
| **Sin ventana de tiempo** | <mark style="background: #FFB86CA6;">Replay</mark>: capturas un evento legítimo de 5 € y lo reenvías mil veces | Reenvía un evento antiguo capturado |
| **Comparación no constante** | Fuga por canal temporal del HMAC esperado | Difícil de explotar en red, fácil de recomendar |
| **El secreto está en el repo o en el bundle** | Se firman eventos válidos | Búsqueda de `whsec_`, `shhsec`, `WEBHOOK_SECRET` |

> [!danger]+ El orden de los middlewares
> El segundo fallo merece atención porque es el que más veces he visto acabar en "desactivamos la firma temporalmente". En Express, `app.use(express.json())` colocado **antes** de la ruta del webhook consume el cuerpo y deja al handler un objeto, no bytes. El HMAC sobre `JSON.stringify(obj)` no coincide nunca, porque el orden de claves y el espaciado no se conservan. La solución es `express.raw({type:'application/json'})` solo en esa ruta — no quitar la verificación.

# El resto de los vectores

- <mark style="background: #FFB86CA6;">**SSRF a través de la integración**</mark>: si la API llama a una URL de tercero que **tú** configuras (webhook saliente, "importar desde el proveedor X", `jwks_uri` de un IdP, metadata SAML), controlas el servidor al que habla. Se solapa con [[07 - Server-Side Request Forgery (API7)|SSRF]], y en SaaS suele ser configurable desde el panel del propio tenant.
- **Redirecciones no validadas**: la API sigue un `3xx` del tercero hacia un destino interno → SSRF de segundo salto. Un servidor que tú controlas responde `302 Location: http://169.254.169.254/...`.
- **Inyección de segundo orden**: el tercero devuelve un campo que acaba en una consulta, un comando o una plantilla sin sanear → [[00 - Introducción a SQL Injection|SQLi]], [[00 - Introducción a Command Injection|command injection]] o [[00 - Motores de plantillas e introducción a SSTI|SSTI]]. El dato "de confianza" salta todos los filtros de entrada porque nunca pasó por ellos.
- **Deserialización de la respuesta** con un deserializador inseguro → RCE ([[01 - Deserialización insegura - de dato a ejecución de código]]).
- **Confianza en la identidad federada**: aceptar un token cuyo `iss` y `jwks_uri` los elige el cliente permite firmar tus propios tokens ([[16 - Ataques a OpenID Connect y OAuth moderno]]).
- **Límites del tercero como DoS propio**: si el proveedor corta por cuota y la API no degrada con elegancia, agotar esa cuota tumba la funcionalidad. Vale como hallazgo de disponibilidad.

> [!warning]+ El eslabón que no controlas… hasta que sí
> La suposición peligrosa es *"la API de mi proveedor es segura"*. El atacante rara vez ataca al proveedor: **manipula el punto donde tú lo consumes** — el webhook, el callback, la URL configurable, el redirect que sigues. Trata toda entrada externa, venga de un usuario o de otra API, como no confiable.

# El sentido inverso: qué mandas tú

La otra mitad de la categoría, y la que aparece en auditorías de privacidad más que en pentests: **qué datos salen de tu API hacia terceros**. Qué revisar:

- Secretos y tokens en la **query string** de las llamadas salientes (quedan en los logs del tercero).
- **Sobre-compartición**: mandar el objeto de usuario completo a un servicio de analítica que solo necesita un identificador.
- **Terceros en el navegador** que reciben la respuesta de la API por estar en el mismo origen (etiquetas de marketing, SDK de soporte).
- Ausencia de **verificación de certificado** en el cliente HTTP (`verify=False`, `InsecureSkipVerify: true` en el código).

# El caso que lo explica entero: Proxmox VE (CVE-2024-21545)

Los vectores de arriba tratan la respuesta consumida como **datos**. Hay una variante peor: que el framework la interprete como **instrucción**. Proxmox VE es el ejemplo didáctico.

Su router de API, tras llamar al handler del endpoint, inspecciona el valor devuelto en busca de una clave `download` (o `data->download`) y, si la encuentra, llama a `send_file_start` sobre esa ruta — lee el fichero y lo manda al cliente. Es una feature legítima para los endpoints que sirven ficheros. <mark style="background: #FF5582A6;">El problema es que el router no puede distinguir la respuesta *propia* del handler de datos que el handler se limitó a reenviar desde un componente externo</mark>.

Y hay endpoints que reenvían sin tocar:

| Endpoint | Qué reenvía | Permiso necesario | Quién lo ejecuta |
| - | - | - | - |
| `agent/exec` | El `return` del agente invitado de QEMU, sin modificar | `VM.Monitor` + root en la VM | `pvedaemon`, **como root** |
| `/cluster/acme/meta` | La clave `meta` del JSON de una URL `directory` que tú das | `Sys.Audit` | `pveproxy`, como `www-data` |

Por la primera vía basta con parchear el `qemu-ga` de la propia VM para que devuelva el objeto que el router espera:

```json
{"return":{"download":{"path":"/etc/shadow","content-type":"text/plain"}}}
```

```shell-session
$ curl -sk -XPOST -H 'CSRFPreventionToken: ...' -b PVEAuthCookie=... \
    'https://proxmox.lab:8006/api2/json/nodes/proxmox/qemu/102/agent/exec?command=NOTFOUND/etc/shadow'
```

El truco de ingeniería que merece robarse: los autores usaron el **mensaje de error** como canal, buscando `Failed to execute child process "NOTFOUND` y tomando el texto posterior como ruta. <mark style="background: #8000E1A6;">Así se cambia el fichero objetivo cambiando el nombre del comando, sin recompilar el agente</mark>.

> [!important]+ Por qué una lectura de ficheros acaba en root
> No se para en `/etc/shadow`. Con `/etc/pve/pve-www.key` y `/etc/pve/priv/authkey.key` se **forjan** el token de sesión (`PVE:root@pam:<timestamp hex>::<firma>`) y el token CSRF, lo que da una sesión de `root@pam` —con permisos totales— y desde ahí un shell por la API de consola del nodo. La investigación es explícita en que esos ficheros *"require root access on the host to be read"*: la lectura privilegiada es justo lo que los pone al alcance.
>
> La diferencia entre las dos vías es el usuario que ejecuta el handler, y por eso la segunda **no** escala: como `www-data`, la variante de ACME *"can only really be used to steal log data or VM configuration files"* — no llega ni a `/etc/shadow` ni a las claves. <mark style="background: #FFB8EBA6;">Mismo bug, dos impactos muy distintos según el contexto de ejecución</mark>: al triar este tipo de hallazgo, determinar quién corre el handler es lo primero.

Sobre los privilegios de partida, conviene leer la letra pequeña antes de clasificarlo: `VM.Monitor` *"on its own implies root access to any VMs to which the permission is applied"*, así que el requisito real no son dos privilegios sino uno. El PoC parte de un usuario `lowpriv@pve` con `VM.Monitor` sobre `/vms/102`.

La corrección es exactamente la que generaliza a cualquier API con este patrón: Proxmox **marcó explícitamente qué endpoints pueden disparar descargas**, de modo que el resto ya no puede controlar arbitrariamente los datos de respuesta. Es una lista blanca de handlers autorizados a emitir campos de control — la misma idea que la validación estructural con `.strict()` de otros ecosistemas, aplicada a la salida en vez de a la entrada.

> [!warning]+ Qué no publica la fuente
> Ni CVSS, ni rango de versiones afectadas (solo que se identificó en **8.2.2**), ni número de versión corregida: únicamente que Proxmox lo arregló el **23-sep-2024** en su ciclo normal. Proxmox Mail Gateway estaba afectado y se corrigió igual. Tampoco da indicadores de detección. Para un informe hay que acotar versiones contra el advisory oficial.

# Prevención

- **Verificar la firma** de todo webhook, sobre el **cuerpo crudo**, con comparación en tiempo constante, ventana de tiempo corta y control de duplicados por identificador de evento.
- **TLS con verificación de certificado** en todas las llamadas salientes, y `mTLS` o tokens con *scope* mínimo entre servicios internos.
- **Validar la respuesta del tercero** con un esquema estricto antes de procesarla, igual que la entrada del usuario.
- **No seguir redirecciones** hacia destinos arbitrarios; allowlist de dominios en las URL configurables.
- **Degradar con elegancia** ante fallos o cuotas del proveedor, con *timeouts* y *circuit breakers*.
- **Lista blanca de qué handlers pueden emitir campos de control** en la respuesta (rutas de descarga, redirecciones, nombres de plantilla). Es la corrección de Proxmox y la que cierra la variante en que el framework lee la respuesta como instrucción, no como dato.
- **Inventariar los flujos de datos** (la otra cara de [[09 - Improper Inventory Management (API9)|API9]]) y registrar el tráfico API↔API con la misma telemetría que el de entrada.

Con esto se cierra el OWASP API Top 10. Lo que sigue es lo transversal: la [[11 - Autorización a escala - la matriz rol x endpoint|matriz de autorización]], el [[12 - API gateways, BFF y el perímetro de la API|perímetro]], [[13 - gRPC - fundamentos, transporte y enumeración|gRPC]], la [[15 - Detección y evasión en APIs|detección]] y el [[16 - Arsenal de herramientas para pentesting de APIs|arsenal]].

## Fuentes

- OWASP — [API10:2023 Unsafe Consumption of APIs](https://owasp.org/API-Security/editions/2023/en/0xaa-unsafe-consumption-of-apis/)
- Snyk Labs — [Proxmox VE CVE-2024-21545: Tricking the API into giving you the keys](https://labs.snyk.io/resources/proxmox-ve-cve-2024-21545-tricking-the-api/) (Rory McNamara, 16-oct-2024) — el caso de passthrough no validado: las dos vías (`agent/exec` y `/cluster/acme/meta`), el uso del mensaje de error como canal, la forja de tokens con `pve-www.key` y `authkey.key`, y los permisos de partida. **No publica CVSS, rango afectado ni versión corregida**
- MITRE — [CWE-20](https://cwe.mitre.org/data/definitions/20.html) · [CWE-319](https://cwe.mitre.org/data/definitions/319.html) · [CWE-1357](https://cwe.mitre.org/data/definitions/1357.html)
- Esquema de firma verificado contra [Stripe — Webhooks](https://docs.stripe.com/webhooks) el 2026-12-23: cabecera `Stripe-Signature` con elementos `t=` y `v1=`, HMAC-SHA256 sobre `t` + `.` + cuerpo crudo, tolerancia por defecto de cinco minutos
- OWASP — [Input Validation Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Input_Validation_Cheat_Sheet.html)
- HTB Academy — *API Attacks* (borrador de partida, 2024)
