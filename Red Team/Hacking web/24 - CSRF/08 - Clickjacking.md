---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - CSRF
Descripción: "El ataque hermano del CSRF que funciona justo donde el token lo detiene, más el DoubleClickjacking de 2025, que prescinde del iframe y de toda defensa de enmarcado"
Fecha de actualización: 2026-12-17
Nota previa: "[[07 - Variantes de CSRF - login CSRF, method override y CSPT2CSRF]]"
Nota siguiente: "[[09 - Fetch Metadata y el diseño anti-CSRF de 2026]]"
Area: "[[CSRF.base|CSRF]]"
---

El `clickjacking` (o *UI redress*) es el ataque hermano del [[01 - Fundamentos y defensas de CSRF|CSRF]]: también consigue que la víctima ejecute una acción no intencionada en una aplicación donde está autenticada, pero por otra vía. <mark style="background: #ADCCFFA6;">Superpone la web víctima en un `iframe` invisible sobre un señuelo atractivo, de modo que la víctima cree pulsar el señuelo cuando en realidad clica en la aplicación real</mark>. Su relevancia hoy: <mark style="background: #FFB86CA6;">funciona justo donde el CSRF clásico ya no —cuando hay token anti-CSRF—</mark>, porque el clic ocurre sobre la página auténtica cargada en el iframe, con su token legítimo presente.

# Cómo funciona

El atacante aloja una página con dos capas: un señuelo visible ("Has ganado un premio, pulsa aquí") y, encima, un `iframe` de la aplicación víctima con `opacity: 0`, posicionado para que su botón sensible quede justo bajo el cursor del señuelo:

```html
<style>
  iframe { position: absolute; top: 0; left: 0; width: 100%; height: 100%;
           opacity: 0; z-index: 2; }
  #decoy { position: absolute; z-index: 1; }
</style>
<div id="decoy">¡Pulsa para reclamar tu premio!</div>
<iframe src="https://vulnerablesite.htb/account/delete"></iframe>
```

La víctima ve el señuelo, pulsa, y el clic aterriza en el botón real del iframe. <mark style="background: #8000E1A6;">Como la petición la dispara una interacción real dentro de la página auténtica, el token CSRF viaja correctamente</mark> y la aplicación la acepta. Por eso el clickjacking sortea la defensa que detiene al CSRF.

# Dos condiciones imprescindibles

1. **La página debe ser enmarcable**: si responde con `X-Frame-Options` o `CSP frame-ancestors` restrictivos, el navegador no la carga en el iframe y el ataque muere.
2. <mark style="background: #FF5582A6;">**La cookie debe enviarse dentro del iframe**</mark>: aquí entra el [[05 - Bypass de SameSite y defensas de cabecera|SameSite]]. Un `iframe` cross-site es un subrecurso, así que `SameSite=Lax` (el default moderno) o `Strict` **bloquean** la cookie y la víctima aparece deslogueada en el iframe —sin sesión, no hay acción sensible—. El clickjacking explotable exige hoy, en la práctica, `SameSite=None`. Es el mismo factor que limita el CSRF moderno.

# Variantes

- **Multi-paso / drag-and-drop**: encadenar varios clics o arrastres para flujos que requieren más de una acción, o para rellenar y enviar formularios (robo de datos arrastrando texto a un campo controlado).
- **Bait-and-switch**: mover el iframe en el último momento para que el clic caiga donde interesa.
- **Combinación con prefilled forms**: si la app acepta parámetros en `GET` que prerellenan un formulario, el iframe puede apuntar a una URL que deja la acción a un solo clic.

# DoubleClickjacking: el ataque que no usa iframe

En enero de 2025 **Paulos Yibelo** publicó una variante que invalida las dos condiciones de la sección anterior. <mark style="background: #FF5582A6;">No hay iframe, no hay petición cross-site, y por tanto `X-Frame-Options`, `CSP frame-ancestors` y `SameSite` no la frenan</mark> — porque ninguna de las tres gobierna lo que hace: una ventana que cambia de contenido entre los dos clics de un doble clic.

## El flujo

1. La página del atacante muestra un señuelo que **pide un doble clic**: lo natural es un falso CAPTCHA ("haz doble clic para verificar que eres humano") o un botón de "reproducir vídeo".
2. Ese señuelo vive en una **ventana emergente** que el atacante abrió con `window.open()`.
3. Al detectarse el **primer clic** (en `mousedown`, antes de que termine el gesto), el atacante hace dos cosas a la vez: **cierra o reencamina la ventana emergente** y **navega la ventana padre** —que estaba detrás— a la página sensible del objetivo: la pantalla de autorización de OAuth, la confirmación de borrado de cuenta, la firma de una transacción.
4. El **segundo clic** del gesto aterriza en la ventana padre, que ahora muestra el botón real. La víctima autoriza sin haber visto nunca lo que autorizaba.

<mark style="background: #ADCCFFA6;">La primitiva es la ventana de tiempo entre el `mousedown` del primer clic y el `mouseup` del segundo</mark>: unos 200–500 ms en los que el atacante controla qué hay bajo el cursor. Un solo clic no bastaría porque el intercambio de contexto necesita que el usuario siga comprometido con el gesto.

```html
<!-- PoC ilustrativo propio: el post original no está accesible y no incluyo código suyo -->
<button onmousedown="go()">Doble clic para verificar que eres humano</button>
<script>
function go() {
  // La ventana padre pasa a mostrar la pantalla de autorización real
  window.opener.location = 'https://target.htb/oauth/authorize?client_id=ATACANTE&scope=read:all';
  // Y el señuelo desaparece antes de que el usuario termine el doble clic
  window.close();
}
</script>
```

## Por qué ninguna defensa clásica aplica

| Defensa | Por qué no sirve |
| - | - |
| `X-Frame-Options` / `frame-ancestors` | <mark style="background: #8000E1A6;">Solo gobiernan el **enmarcado**</mark>. Aquí no hay iframe: la página sensible se carga como documento top-level en una ventana normal |
| `SameSite=Lax`/`Strict` | No se falsifica ninguna petición cross-site. La víctima **navega** al objetivo y pulsa en él; la petición es de primera parte en todos los sentidos |
| Token anti-CSRF | La página real lo genera y lo envía ella misma, igual que en el clickjacking clásico |
| Frame busting | No hay frame que romper |

## Qué puede conseguir

Las fuentes que cubrieron la publicación coinciden en el vector de más impacto: <mark style="background: #FFB86CA6;">la pantalla de **autorización de OAuth**</mark>, porque un clic concede a la aplicación del atacante el *scope* que este haya pedido en la URL — es una [[08 - Robo de tokens de acceso OAuth|toma de control por consentimiento]] con un gesto. Los mismos informes extienden el patrón a prompts de **extensiones de navegador** y de **monederos cripto**, donde una confirmación equivale a una transacción firmada.

> [!warning]+ Qué está verificado y qué no
> El artículo original de Yibelo **no está accesible** a fecha de 2026-12-17: `paulosyibelo.com` devuelve un 301 a `evil.blog` y esa ruta responde `404`. Lo de arriba se apoya en la cobertura de **fuentes secundarias reputadas** que lo leyeron en su momento (The Hacker News, Bitdefender, Security Affairs, Infosecurity Magazine), que concuerdan en el flujo, en las defensas sorteadas y en el vector OAuth. <mark style="background: #FFB8EBA6;">No hay CVE asignado</mark>: es una clase de ataque, no un fallo de un producto. Y la afirmación "afecta a casi todos los sitios importantes" procede de las demos del autor, no de un inventario — trátala como tal.

## Mitigación

La propuesta del autor, según esas fuentes, es **del lado cliente**: <mark style="background: #FF5582A6;">mantener los botones críticos deshabilitados hasta detectar un gesto real</mark> —un movimiento de ratón o una pulsación de tecla sobre la página ya visible— en lugar de aceptar el primer clic que llegue.

```javascript
// Patrón defensivo: el botón no existe funcionalmente hasta que hay interacción genuina
const btn = document.getElementById('authorize');
btn.disabled = true;
['mousemove','keydown','pointermove'].forEach(e =>
  document.addEventListener(e, () => { btn.disabled = false; }, { once: true })
);
```

A medio plazo el autor pide una **cabecera nueva** que permita al sitio bloquear el cambio de contexto durante una secuencia de doble clic; nada así existe todavía. Una capa adicional que sí está disponible hoy: exigir **reautenticación o un segundo factor** antes de las acciones de verdad críticas, que ningún ataque de un gesto puede satisfacer.

Dropbox aparece citado como ejemplo de sitio que ya aplicaba medidas preventivas.

# Defensas

| Mecanismo | Estado | Nota |
| - | - | - |
| `CSP frame-ancestors 'none'`/`'self'` | **Recomendado** | La defensa moderna; reemplaza a XFO y es más granular |
| `X-Frame-Options: DENY`/`SAMEORIGIN` | Legacy/refuerzo | Aún amplio soporte; sin granularidad de `frame-ancestors` |
| Frame busting JS (`if (top!=self)...`) | Obsoleto | <mark style="background: #FFB8EBA6;">Bypasseable</mark> con `sandbox` del iframe (bloquea su JS) o `onbeforeunload` |
| `SameSite=Lax`/`Strict` | Colateral | Corta la sesión en el iframe; mitiga de hecho aunque no sea su fin |
| Botón deshabilitado hasta gesto real | **Lo único contra DoubleClickjacking** | Ninguna cabecera actual cubre el cambio de contexto entre los dos clics |
| Reautenticación / 2FA en acciones críticas | Transversal | Un ataque de un gesto no puede satisfacerla |

`frame-ancestors` es una directiva de la misma [[04 - Content Security Policy (CSP)|CSP]] que ya usamos contra XSS — conviene revisarla en la cabecera al evaluar ambos.

# Detección

Lo primero: comprobar si la página se deja enmarcar. Revisa las cabeceras de respuesta (`X-Frame-Options`, `Content-Security-Policy: frame-ancestors`); si faltan o son laxas, monta un PoC con un `iframe` simple y mira si carga. <mark style="background: #FF5582A6;">El impacto depende de qué acción se logra con un clic</mark>: un *like* es *low*; borrar la cuenta o cambiar el email a uno tuyo, *high*. **Burp Clickbandit** genera el PoC de clickjacking automáticamente a partir de la página.

> [!warning]+ Por qué se reporta menos de lo que parece
> Muchos triajes rebajan el clickjacking: requiere interacción de la víctima y, con `SameSite=Lax` por defecto, a menudo la sesión ni viaja en el iframe. Para que sea un hallazgo sólido necesitas **las dos condiciones** (enmarcable + cookie cross-site) **y** una acción sensible de bajo número de clics. Demuéstralo con un PoC funcional y encadénalo a una acción de impacto real, o quedará como *informational*.

> [!info]+ Fuentes
> - [PortSwigger — Clickjacking](https://portswigger.net/web-security/clickjacking) · [Burp Clickbandit](https://portswigger.net/burp/documentation/desktop/tools/clickbandit)
> - [OWASP — Clickjacking Defense Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Clickjacking_Defense_Cheat_Sheet.html)
> - **DoubleClickjacking** (Paulos Yibelo, ene-2025) — el post original no responde a 2026-12-17; flujo, defensas sorteadas y vector OAuth contrastados entre [The Hacker News](https://thehackernews.com/2025/01/new-doubleclickjacking-exploit-bypasses.html), [Bitdefender](https://www.bitdefender.com/en-us/blog/hotforsecurity/emerging-doubleclickjacking-threat-exploits-double-clicks-for-account-hijacking), [Security Affairs](https://securityaffairs.com/172572/hacking/doubleclickjacking-clickjacking-on-major-websites.html) e [Infosecurity Magazine](https://www.infosecurity-magazine.com/news/doubleclickjacking-attack-bypasses). Sin CVE asignado

Todo lo visto hasta aquí es ataque y parche. La pregunta que queda es cómo se diseña hoy una aplicación para que ninguna de estas clases aplique: [[09 - Fetch Metadata y el diseño anti-CSRF de 2026]].
