---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - XSS
Descripción: "Escribir en Object.prototype hace que toda la aplicación herede tu propiedad: la cadena source → contaminación → gadget y cómo cazar el gadget con un getter"
Fecha de actualización: 2026-12-11
Nota previa: "[[08 - DOM Clobbering]]"
Nota siguiente: "[[10 - XSS en frameworks modernos]]"
Area: "[[XSS Avanzado.base|XSS Avanzado]]"
---
En JavaScript casi todos los objetos heredan de `Object.prototype`. La `prototype pollution` de cliente explota eso: <mark style="background: #ADCCFFA6;">si consigues escribir una propiedad en `Object.prototype`, **todos** los objetos de la página la heredan</mark> — incluidos los que el código asume vacíos o de confianza. Cuando esa propiedad llega a un sink, es XSS.

Es uno de los vectores de cliente más rentables, y lo que lo hace peculiar es que el código vulnerable **no tiene ningún bug visible**: el fallo está repartido entre dos puntos que por separado parecen correctos.

# La cadena: source → contaminación → gadget

```mermaid
flowchart LR
    A["Source<br>merge inseguro,<br>parser de query"] --> B["Object.prototype<br>contaminado"]
    B --> C["Gadget<br>código que LEE<br>una propiedad heredada"]
    C --> D["Sink<br>innerHTML, script.src, eval"]
```

Las tres piezas hay que encadenarlas, y <mark style="background: #FF5582A6;">la difícil es la tercera</mark>: contaminar es fácil y se automatiza; encontrar el gadget que convierte la contaminación en ejecución es el trabajo real.

## Las claves mágicas, y por qué hay tres

```javascript
?__proto__[x]=y
?constructor[prototype][x]=y
?constructor.prototype.x=y
```

`__proto__` es el accesor directo. <mark style="background: #FFB8EBA6;">`constructor.prototype` llega al mismo sitio por otro camino</mark>: `({}).constructor` es `Object`, y `Object.prototype` es el objeto que buscas. Esa segunda vía importa porque **muchas defensas filtran solo la cadena `__proto__`** —es la que todo el mundo conoce— y dejan `constructor` pasar. Probar las dos siempre.

## Sources típicos

- <mark style="background: #FFB86CA6;">**Parsing de query string o hash a un objeto**</mark>: `?__proto__[innerHTML]=<img src=x onerror=alert(1)>`. Routers caseros y parsers de URL escritos a mano son el caso más común.
- **Merge o clone recursivo inseguro**: `$.extend(true, ...)` (jQuery < 3.4), `_.merge`/`_.set` de Lodash antiguo, cualquier *deep merge* propio.
- **`JSON.parse` + merge** de datos que el usuario controla: un perfil, unas preferencias, un `localStorage` que otro XSS contaminó.
- **`postMessage`** cuyo contenido se mergea en configuración — ver [[12 - XSS vía postMessage]].

```javascript
merge({}, JSON.parse('{"__proto__":{"polluted":"yes"}}'));
({}).polluted      // → "yes"   : ahora lo hereda cualquier objeto de la página
```

# Cazar el gadget: la técnica que cambia el juego

Buscar a mano qué propiedad no inicializada lee el código es inviable en un bundle minificado. <mark style="background: #8000E1A6;">La técnica correcta es invertirlo: pones un *getter* en `Object.prototype` y dejas que la aplicación te diga qué lee</mark>.

```javascript
// Pegar en la consola ANTES de navegar, y luego usar la app con normalidad
const vistos = new Set();
['innerHTML','src','srcdoc','template','html','url','href','callback','script',
 'baseURI','endpoint','apiUrl','onload','sanitize','ADD_ATTR','ALLOWED_TAGS']
.forEach(p => {
  try {
    Object.defineProperty(Object.prototype, p, {
      configurable: true,
      get() {
        if (!vistos.has(p)) { vistos.add(p); console.warn('GADGET leyó:', p); console.trace(); }
        return undefined;
      }
    });
  } catch (e) {}
});
```

Cada `console.trace()` es un gadget candidato con su pila de llamadas, que te lleva directo a la línea del bundle que lee la propiedad. <mark style="background: #FF5582A6;">De "buscar una aguja en un pajar" pasa a "leer una lista"</mark>. Devolver `undefined` evita romper la página mientras exploras; para confirmar el gadget, luego devuelves tu payload en lugar de `undefined`.

**DOM Invader** (Burp) hace una versión automatizada de esto: inyecta sondas en los sources, detecta si llegan a `Object.prototype` y además busca gadgets conocidos. Es el camino rápido; el getter manual es el que encuentra los que no están en ninguna lista.

# Los gadgets que llevan a XSS

| Clase de gadget | Código vulnerable típico | Resultado |
| - | - | - |
| **`script.src` heredado** | La app crea un `<script>` y lee su URL de una opción | Carga JS remoto: el más limpio |
| **`innerHTML` / `template`** | Una plantilla o widget que lee `opts.html` | Inyección directa |
| **`srcdoc`** | Creación de `iframe` configurable | HTML arbitrario en un iframe del origen |
| **Configuración del sanitizador** | `DOMPurify.sanitize(x, opts)` donde `opts` hereda | <mark style="background: #FFB86CA6;">Desactiva las defensas y habilita mXSS</mark> |
| **Opciones de framework** | `vue-router`, config de jQuery, plantillas de gestores de tags | Depende del framework |

```javascript
// El gadget más buscado, y por qué no parece un bug
const s = document.createElement('script');
const o = config.loader || {};
s.src = o.src;                    // __proto__.src contaminado → carga tu script
document.head.appendChild(s);
```

La cuarta fila merece atención especial: <mark style="background: #FF5582A6;">contaminar `Object.prototype.ADD_ATTR` o `ALLOWED_TAGS` reconfigura `DOMPurify` desde fuera</mark>, porque el objeto de opciones que el desarrollador pasa hereda lo que tú escribiste. Es el mecanismo detrás de CVE-2024-45801 y de buena parte de la [[06 - Evasión de filtros XSS y ofuscación|cadena de bypasses del sanitizador]]: no hace falta encontrar un mXSS nuevo, basta apagar la comprobación.

# Detección sistemática

```text
1. Sondear el source:   ?__proto__[probe]=1  y  ?constructor[prototype][probe]=1
2. Confirmar en consola: ({}).probe   →  "1"  = contaminado
3. Cazar gadgets:        el getter de arriba, usando la app con normalidad
4. Encadenar:            contaminar la propiedad del gadget con el payload real
```

Herramientas: **DOM Invader** (lo integrado y lo mejor), `ppmap` para barrer muchos endpoints, y el catálogo de [BlackFan — client-side-prototype-pollution](https://github.com/BlackFan/client-side-prototype-pollution), que lista gadgets ya conocidos por librería y versión — vale la pena mirarlo antes de buscar uno propio.

# Defensa

| Medida | Eficacia |
| - | - |
| <mark style="background: #8000E1A6;">`Object.freeze(Object.prototype)`</mark> | La más contundente: ninguna escritura pasa |
| Rechazar las claves `__proto__`, `constructor`, `prototype` al parsear/mergear | Buena, si se filtran **las tres** |
| `Map` en vez de objetos para datos clave-valor | Estructural: `Map` no usa el prototipo |
| `Object.create(null)` para objetos de configuración | Estructural, sin prototipo que contaminar |
| Librerías al día (jQuery ≥ 3.4, Lodash parcheado) | Necesaria pero no suficiente: el gadget puede ser código propio |

> [!warning]+ No es solo XSS
> La prototype pollution es un **primitivo**, no un fin. Según el gadget, deriva en bypass de autorización (contaminar `isAdmin`), DoS, y en Node.js en RCE *server-side*. <mark style="background: #FFB86CA6;">Al encontrarla, mapea **todos** los gadgets antes de reportar</mark>: el mismo source puede valer `medium` como XSS y `critical` como RCE. Familia completa en [[00 - Introducción a Prototype Pollution]]; el lado servidor, en [[01 - Prototype Pollution server-side]].

El clobbering y la prototype pollution atacan el JavaScript genérico de la página. El siguiente bloque va a los sinks propios de los frameworks que dominan la web actual: [[10 - XSS en frameworks modernos]].

> [!info]+ Fuentes de referencia
> - [PortSwigger — Client-side prototype pollution](https://portswigger.net/web-security/prototype-pollution) y sus labs de gadget hunting.
> - [BlackFan — client-side-prototype-pollution](https://github.com/BlackFan/client-side-prototype-pollution) — catálogo de gadgets por librería.
> - [PortSwigger Research — Bypassing DOMPurify again with mutation XSS](https://portswigger.net/research/bypassing-dompurify-again-with-mutation-xss) — PP como habilitador de mXSS.
> - [MDN — `Object.defineProperty()`](https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Object/defineProperty) — la base de la caza de gadgets con getters.
