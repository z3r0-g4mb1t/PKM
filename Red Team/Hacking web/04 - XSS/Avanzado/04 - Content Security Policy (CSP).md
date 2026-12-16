---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - XSS
  - CSP
Descripción: "Cómo lee un atacante una CSP: qué directiva gobierna qué, los fallbacks que no existen y los valores que la debilitan sin que nadie lo note"
Fecha de actualización: 2026-12-11
Nota previa: "[[03 - Pivote a aplicaciones internas]]"
Nota siguiente: "[[05 - Bypass de CSP]]"
Area: "[[XSS Avanzado.base|XSS Avanzado]]"
---
<mark style="background: #ADCCFFA6;">Una `Content Security Policy` es una medida de *defense-in-depth* que reduce la explotabilidad de un XSS limitando de dónde puede cargarse y ejecutarse código</mark>. No previene la inyección: aunque el atacante inyecte un `<script>`, el navegador se niega a ejecutarlo si la política no lo autoriza.

Para el atacante, una CSP es un documento que hay que **leer**, no un muro. Cada política dice exactamente qué le falta.

# Cómo funciona

Una CSP es una lista de directivas, cada una con sus valores:

```http
Content-Security-Policy: script-src 'self' https://cdn.htb
```

Carga JavaScript solo del propio origen y de `cdn.htb`. <mark style="background: #FFB86CA6;">Al no incluir `unsafe-inline`, bloquea además todo script inline</mark>, lo que neutraliza los tres payloads canónicos:

```html
<script>alert(1)</script>
<img src=x onerror=alert(1)>
<a href="javascript:alert(1)">click</a>
```

## Directivas, y qué significa cada una para el atacante

| Directiva | Controla | Lectura ofensiva |
| - | - | - |
| `script-src` | Carga y ejecución de JS | La principal. Determina si ejecutas |
| `script-src-elem` | Solo etiquetas `<script>` | Si está y `script-src-attr` no, los `on*` siguen vivos |
| `script-src-attr` | Solo manejadores `on*` | `'none'` aquí mata `onerror`/`onload` |
| `connect-src` | Destinos de `fetch`/XHR/beacon | <mark style="background: #FFB8EBA6;">Decide si puedes **exfiltrar**</mark> |
| `img-src` | Imágenes | Canal de exfiltración alternativo |
| `object-src` | `<object>`/`<embed>` | Si falta: `data:text/html` como vector |
| `base-uri` | La etiqueta `<base>` | Si falta: secuestro de rutas relativas |
| `form-action` | Destino de formularios | Si falta: [[10 - Phishing\|phishing]] con envío externo |
| `frame-ancestors` | Quién te enmarca | Anti-clickjacking; no afecta al XSS |
| `default-src` | Fallback de las directivas de *fetch* | <mark style="background: #FF5582A6;">Y solo de esas — ver abajo</mark> |
| `sandbox` | Aplica restricciones de iframe al documento | Puede romper tu payload (sin `allow-same-origin`, no hay sesión) |
| `require-trusted-types-for` + `trusted-types` | Obliga a que los sinks DOM acepten solo objetos verificados | Cierra el DOM XSS por sink |

> [!warning]+ El fallback que la gente da por hecho y no existe
> `default-src` es el fallback **únicamente de las directivas de fetch** (`script-src`, `img-src`, `style-src`, `connect-src`, `font-src`, `media-src`, `object-src`, `frame-src`, `worker-src`…). <mark style="background: #FF5582A6;">**No** cubre `base-uri`, `form-action`, `frame-ancestors`, `sandbox` ni `report-to`</mark>. Es decir: una política que parece cerradísima —`default-src 'none'`— deja `<base href>` y el envío de formularios a cualquier destino completamente abiertos, salvo que las declare explícitamente. Es uno de los huecos más rentables y más frecuentes, porque quien escribió la política creyó que `'none'` cubría todo. Fuente: [MDN — `default-src`](https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Content-Security-Policy/default-src).

## Valores, con los que debilitan marcados

| Valor | Significado |
| - | - |
| `'none'` / `'self'` | Ningún origen / el mismo origen |
| `*` o `https:` | <mark style="background: #FF5582A6;">Cualquier origen: la directiva no sirve de nada</mark> |
| `*.dominio.htb` | Todos los subdominios — cada uno es superficie |
| `'unsafe-inline'` | Permite inline: la CSP deja de proteger contra XSS |
| `'unsafe-eval'` | Permite `eval`/`Function` → gadgets de framework |
| `'wasm-unsafe-eval'` | Permite compilar WebAssembly sin habilitar `eval` de JS |
| `'unsafe-hashes'` | <mark style="background: #FFB86CA6;">Permite manejadores `on*` que casen con un hash — reabre la puerta a los atributos de evento</mark> |
| `'sha256-...'` | Un elemento concreto por su hash |
| `'nonce-...'` | Un elemento concreto por su nonce |
| `'strict-dynamic'` | Confía en lo que cargue un script ya autorizado; ignora las allowlists |

# El enfoque moderno: nonce + `strict-dynamic`

El modelo de allowlist por host es frágil: como se ve en [[05 - Bypass de CSP]], basta un gadget JSONP o un upload en un origen permitido. La forma recomendada hoy:

- <mark style="background: #ADCCFFA6;">Un `nonce` es un valor aleatorio distinto **en cada respuesta**, presente en la cabecera y en cada `<script nonce="...">` legítimo</mark>. El atacante no puede predecirlo, así que su `<script>` inyectado no ejecuta.
- `'strict-dynamic'` permite que un script ya confiado cargue otros dinámicamente, e **ignora** las allowlists de host, `'self'` y `https:`. Elimina de un golpe la familia de bypass más grande.

```http
Content-Security-Policy: script-src 'nonce-R4nd0mPorPeticion' 'strict-dynamic'; object-src 'none'; base-uri 'none'; form-action 'self'; require-trusted-types-for 'script'
```

> [!important]+ Trusted Types: soporte en los cuatro motores
> `require-trusted-types-for 'script'` obliga a que `innerHTML`, `outerHTML`, `document.write` y `eval` reciban objetos `TrustedHTML`/`TrustedScript` producidos por una política, no strings del atacante. Fue "solo Chrome/Edge" desde 2020, lo que daba un bypass trivial —abrirlo en Firefox—, y <mark style="background: #FF5582A6;">eso terminó</mark>: MDN marca la API como **Baseline 2026 · Newly available**, *"Since February 2026, this feature works across the latest devices and browser versions"*; según caniuse, Firefox desde la **148** y Safari desde la **26.0**. Si la aplicación la implementa bien, el DOM XSS por sink está cerrado en los cuatro motores y hay que atacar la política en sí. Fuentes: [MDN — Trusted Types](https://developer.mozilla.org/en-US/docs/Web/API/Trusted_Types_API) · [caniuse](https://caniuse.com/trusted-types).

> [!info]+ CSP3 y `unsafe-inline`
> En CSP nivel 3, si hay un `nonce` o un hash en `script-src`, los navegadores **ignoran** `'unsafe-inline'`. No es un agujero: es retrocompatibilidad intencional, para poder desplegar una política de nonces sin romper navegadores antiguos (que caen al `unsafe-inline`). Lo mismo con `'strict-dynamic'`, que hace ignorar además `'self'`, `https:` y las allowlists de host.

# Entrega y monitorización: tres detalles que el atacante mira primero

- **Cabecera vs `<meta http-equiv>`.** La versión `meta` es más limitada: <mark style="background: #FFB8EBA6;">no admite `frame-ancestors`, `sandbox` ni `report-uri`</mark>. Una política entregada por `meta` deja esas protecciones fuera por construcción.
- **`Content-Security-Policy-Report-Only`.** <mark style="background: #FF5582A6;">No bloquea nada; solo reporta</mark>. Encontrarla en la respuesta significa que tu XSS ejecutará igual. Es un hallazgo a favor del atacante, y conviene decirlo en el informe: el equipo cree que tiene CSP y no la tiene.
- **Reporting.** `report-uri` está deprecada en favor de `report-to` más la cabecera `Reporting-Endpoints`. El detalle que importa: <mark style="background: #8000E1A6;">si el nombre de grupo de `report-to` no está declarado en `Reporting-Endpoints`, no se envía nada y no hay fallback</mark>. Y en sentido inverso, una política con reporting activo convierte cada payload que pruebas en un informe estructurado en el SIEM del cliente — [[12 - Detección y telemetría de XSS]].

# Leer una CSP en un minuto

El procedimiento ante cualquier política, en orden de rentabilidad:

1. ¿Hay `'unsafe-inline'` en `script-src` **y** no hay nonce/hash? Has terminado: la CSP no protege.
2. ¿Está en `Report-Only`? Has terminado.
3. ¿Hay `'strict-dynamic'`? Olvídate de la allowlist y busca un gadget que cargue scripts.
4. Si no: cada host de la allowlist es un objetivo (JSONP, upload, redirect abierto, dominio caducado).
5. ¿Falta `base-uri`? ¿Falta `object-src`? ¿Falta `form-action`? Cada ausencia es un vector.
6. ¿Hay `'unsafe-eval'` o `'unsafe-hashes'`? Hay gadget.
7. ¿Es el **mismo nonce** en dos respuestas? Un nonce estático es tan inútil como no tenerlo.
8. ¿`connect-src` restringido? Entonces el problema no es ejecutar, es exfiltrar — mira `img-src` y la navegación.

<mark style="background: #ADCCFFA6;">La CSP se lee por endpoint, no por aplicación</mark>: es normal que la cabecera de `/api/` sea distinta de la de `/`, y que una página legacy no la lleve en absoluto. Esa página es tu objetivo.

Una política de partida sólida —y lo que significa implementarla de verdad:

```http
Content-Security-Policy: default-src 'none'; script-src 'self'; connect-src 'self'; img-src 'self'; style-src 'self'; frame-ancestors 'self'; form-action 'self'; base-uri 'none'
```

Exige eliminar **todo** el JavaScript inline, incluidos los `onclick`, reescritos con `addEventListener`. <mark style="background: #8000E1A6;">Una CSP es tan fuerte como su directiva más débil</mark>, y ese coste de refactorización es la razón por la que tantas políticas reales acaban con `'unsafe-inline'`.

Las técnicas concretas para sortear cada hueco están en [[05 - Bypass de CSP]].

> [!info]+ Fuentes de referencia
> - [W3C — CSP Level 3](https://www.w3.org/TR/CSP3/) · [MDN — Content Security Policy](https://developer.mozilla.org/en-US/docs/Web/HTTP/Guides/CSP)
> - [MDN — `default-src`](https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Content-Security-Policy/default-src) — qué directivas **no** hacen fallback.
> - [Google CSP Evaluator](https://csp-evaluator.withgoogle.com/) · [web.dev — Strict CSP](https://web.dev/articles/strict-csp)
> - [OWASP — CSP Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Content_Security_Policy_Cheat_Sheet.html)
