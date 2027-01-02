---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Frameworks-SSR
  - Tipo/Introduccion
Descripción: "Por qué en Next.js, Nuxt o SvelteKit la superficie de ataque ya no es la tabla de rutas sino la frontera servidor/cliente, y por qué ningún crawler la ve"
Fecha de actualización: 2026-12-21
Nota previa: 
Nota siguiente: "[[01 - Server Actions como endpoints públicos]]"
Area: "[[Frameworks SSR modernos.base|Frameworks SSR modernos]]"
---

Durante veinte años, enumerar una aplicación web ha significado lo mismo: **encontrar las rutas**. Un controlador por URL, un método por verbo, y el trabajo del atacante es descubrir las que no están enlazadas. Toda la metodología de recon —*crawling*, fuzzing de directorios, análisis de `robots.txt` y de sitemaps— está construida sobre esa premisa.

<mark style="background: #FF5582A6;">En la generación actual de frameworks SSR esa premisa es falsa</mark>, y es el motivo de que estas aplicaciones estén infra-auditadas en bug bounty pese a estar por todas partes. Next.js (App Router), Nuxt, SvelteKit y Remix comparten un modelo en el que una porción grande de la superficie **no tiene URL propia**: se declara con una directiva dentro de un fichero de componente, se invoca por un identificador generado en tiempo de compilación, y no aparece en ningún listado que un escáner pueda recorrer.

# Qué cambió: la frontera se declara, no se enruta

El modelo nuevo mezcla código de servidor y de cliente **en el mismo árbol de ficheros**, y marca cuál es cuál con directivas:

```javascript
// Esto corre en el servidor. Tiene acceso a la BBDD, al secreto, al sistema de ficheros.
'use server'

// Esto corre en el navegador del usuario. Es público por definición.
'use client'
```

<mark style="background: #ADCCFFA6;">Esa línea es la frontera de confianza de toda la aplicación, y es una cadena de texto dentro de un fichero</mark>. No es un `middleware`, no es una capa, no es una configuración revisable de un vistazo: es una decisión tomada archivo a archivo por quien escribe la feature. Un error al ponerla —o al moverla durante una refactorización— no rompe nada, no da error de compilación y no sale en los tests. Simplemente mueve código al lado equivocado.

De ahí salen las dos familias de fallo de esta clase:

| Dirección del error | Qué pasa |
| - | - |
| **Código de servidor tratado como si fuera privado** | Se expone una función que escribe en BBDD como un endpoint invocable sin pasar por la UI → [[01 - Server Actions como endpoints públicos\|Server Actions]] |
| **Cabeceras internas del framework aceptadas desde fuera** | El framework habla con su propia capa de routing por cabeceras que nunca filtró en la petición del usuario, y eso reescribe el contrato de caché → [[03 - Envenenamiento de caché en el Pages Router de Next.js\|Envenenamiento de caché en el Pages Router]] |
| **Datos de servidor que cruzan al cliente** | El objeto completo del usuario (con `passwordHash`, `stripeCustomerId`, `internalNotes`) viaja serializado al navegador porque se pasó como *prop* a un componente de cliente → [[02 - Fuga de datos en el payload RSC\|payload RSC]] |

# Por qué el recon clásico no lo ve

Tres razones, y conviene tenerlas claras porque explican qué hay que hacer en su lugar:

1. **No hay rutas que fuzzear.** Una *Server Action* se invoca con un `POST` **a la misma URL de la página** que la contiene, diferenciada solo por una cabecera. Un `ffuf` sobre directorios puede correr una semana sin tocar ni una.
2. **El identificador es un hash de build.** No es un nombre adivinable como `/api/deleteUser`: es un valor opaco que solo existe en los artefactos de compilación. No se descubre con una wordlist — <mark style="background: #FFB86CA6;">se extrae del bundle de JavaScript</mark>.
3. **El escáner automático no genera la petición.** Burp Scanner, ZAP y cualquier DAST navegan y mutan peticiones que *han visto*. Si la acción solo se dispara al enviar un formulario tras tres pasos de un asistente, el escáner no llega, y si llega no sabe reconstruir el formato del cuerpo.

<mark style="background: #8000E1A6;">El resultado es una superficie amplia que solo encuentra quien lee el bundle.</mark> Esa es exactamente la condición que hace rentable una clase de bug: alto valor, bajo número de cazadores.

# El método: el bundle es la especificación

La metodología se invierte respecto al recon clásico. En lugar de sondear el servidor para descubrir qué acepta, <mark style="background: #FFB8EBA6;">se lee el cliente para saber qué pedir</mark> — es el mismo giro que con [[06 - Frameworks sobre WebSocket - socket.io, SignalR y graphql-ws|los frameworks sobre WebSocket]] y con las [[02 - Introspección y fuga de esquema|APIs GraphQL]]: el cliente lleva encima el contrato.

Los pasos, en orden de rentabilidad:

1. **Identificar el framework y su versión.** `x-powered-by`, la forma de las rutas de los *assets* (`/_next/static/`, `/_nuxt/`, `/_app/immutable/`), el `__NEXT_DATA__` o su equivalente, y los *chunks* con nombres reconocibles. La versión importa porque esta clase de frameworks tiene CVE de impacto alto y ciclos de parcheo rápidos — el caso de referencia es [[11 - Bypass en el perímetro - proxies, middleware y confusión de ruta|`CVE-2025-29927`]].
2. **Descargar todo el JavaScript y los *source maps*.** Si hay `.js.map` servidos en producción —y los hay más veces de las que debería— tienes el código fuente original, con nombres de variable y comentarios ([[29 - Recon de JavaScript|recon de JavaScript]]).
3. **Buscar la frontera.** `grep` por las directivas, por los identificadores de acción, por nombres de función que suenen a escritura (`delete`, `update`, `invite`, `transfer`, `approve`, `refund`) y por rutas de API embebidas.
4. **Reconstruir e invocar.** Fabricar la petición a mano y lanzarla **sin pasar por la UI**, que es el punto entero del ejercicio.
5. **Variar identidad y parámetros.** Una vez que la petición funciona, es un endpoint como cualquier otro: [[06 - Introducción a IDOR|IDOR]], [[01 - Parameter tampering y mass assignment|mass assignment]], [[00 - Introducción a la lógica de negocio|lógica de negocio]].

> [!important]+ Lo que de verdad se está probando
> La pregunta de fondo en toda esta área es una sola: <mark style="background: #FF5582A6;">**¿la autorización está en el componente que renderiza, o en la función que ejecuta?**</mark> Si está en el componente —"este botón solo se dibuja para administradores"— no es una autorización, es una decisión de interfaz, y se evade mandando la petición directamente. El framework no la aplica por ti; la documentación de Next.js lo dice con todas las letras y aun así es el fallo más común de la clase. Esa es la primera prueba de cada acción que encuentres.

Todo esto en orden de ejecución, con tabla de señales y criterio de abandono: [[05 - Playbook de frameworks SSR modernos]].

> [!warning]+ Qué cubre esta área y qué no
> Aquí va el modelo de confianza propio de estos frameworks. Los fallos que ocurren *en* ellos pero pertenecen a otra clase viven en su sub-tema: el bypass de `middleware` está en [[11 - Bypass en el perímetro - proxies, middleware y confusión de ruta|autenticación de perímetro]], el XSS específico de React en [[10 - XSS en frameworks modernos|XSS en frameworks modernos]],. Cross-linkeados, no duplicados.

## Fuentes

- Next.js — [Data Security guide](https://nextjs.org/docs/app/guides/data-security) y [Server Actions guide](https://nextjs.org/docs/app/guides/server-actions) (consultadas el 2026-12-21)
- Next.js — [*How to Think About Security in Next.js*](https://nextjs.org/blog/security-nextjs-server-components-actions) (2023-10-23; escrito para Next.js 14, partes desfasadas)
