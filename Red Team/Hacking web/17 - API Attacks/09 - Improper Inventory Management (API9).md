---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - API
Descripción: "Shadow, zombie y orphan APIs: la taxonomía del inventario que nadie mantiene, dónde se encuentra cada tipo y por qué el diff entre versiones es el hallazgo"
Fecha de actualización: 2026-12-23
Nota previa: "[[08 - Security Misconfiguration (API8)]]"
Nota siguiente: "[[10 - Unsafe Consumption of APIs (API10)]]"
Area: "[[API Attacks.base|API Attacks]]"
---

A medida que una API evoluciona, un **versionado** descuidado deja versiones viejas, incompatibles o de prueba **accesibles**. `Improper Inventory Management` es exactamente eso: <mark style="background: #ADCCFFA6;">no saber (ni controlar) qué endpoints, versiones y entornos están realmente expuestos</mark>.

Es la categoría que mejor describe la realidad de una organización con microservicios: no hay un fallo de código, hay una **lista que nadie mantiene**. Y por eso en bug bounty es de las más productivas — el trabajo es de enumeración, no de explotación.

# El caso base: la versión `v0` olvidada

Hemos trabajado con `v1`. En el desplegable *"Select a definition"* de Swagger aparece otra versión: `v0`, descrita como datos *legacy* y borrados — un backup sin mantenimiento que debería haberse eliminado. Al inspeccionar sus endpoints, <mark style="background: #FFB86CA6;">ninguno tiene el candado</mark>:

```http
GET /api/v0/customers/deleted
```

Devuelve los customers borrados, con sus <mark style="background: #FF5582A6;">hashes de contraseña</mark>. La cadena de impacto:

1. Versión vieja **sin autenticación**.
2. + [[03 - Broken Object Property Level Authorization (API3)|Excessive Data Exposure]]: devuelve hashes.
3. → *cracking* offline.
4. → por **reutilización de contraseñas**, compromiso de cuentas activas de quien volvió a registrarse con la misma clave.

<mark style="background: #8000E1A6;">Un endpoint que "ya no existe" tumba la seguridad del que sí existe</mark>.

# La taxonomía: qué tipo de API fantasma tienes delante

Distinguirlos importa porque cada uno se encuentra de una forma distinta y se reporta con un impacto distinto:

| Tipo | Qué es | Dónde aparece |
| - | - | - |
| **Documentada** | Está en el OpenAPI vigente | El punto de partida, no el hallazgo |
| <mark style="background: #FFB8EBA6;">**Shadow**</mark> | Existe y funciona, **nunca se documentó** | Bundle JS, tráfico de la app móvil, fuerza bruta |
| <mark style="background: #FFB8EBA6;">**Zombie**</mark> | Versión o endpoint **deprecado** que sigue vivo (el `v0` del caso) | Definiciones alternativas de Swagger, histórico de URLs |
| **Orphan** | Sigue en producción y <mark style="background: #FF5582A6;">ya nadie la mantiene ni la parchea</mark> | Subdominios olvidados, entornos de demo |
| **De terceros** | Lo que la API consume de fuera | Flujos de datos → [[10 - Unsafe Consumption of APIs (API10)]] |

La última fila es la mitad de la categoría que casi todo el mundo ignora: OWASP incluye en API9 el **inventario de flujos de datos**, es decir, saber **con quién** comparte datos la API y qué recibe de fuera.

# Metodología: cazar el inventario oculto

**1. Versiones y rutas, por fuerza bruta dirigida.** Tomando un endpoint conocido, se permutan las versiones:

```shell-session
$ ffuf -u "https://api.target.com/api/FUZZ/customers" \
       -w <(printf 'v0\nv1\nv2\nv3\nv1.1\nv2beta\nbeta\nalpha\ninternal\nlegacy\nold\n') \
       -mc all -fc 404 -H "Authorization: Bearer $JWT"
```

Y las definiciones del propio documentador: `/swagger/v0/swagger.json`, `/openapi.json`, `/api-docs`, `/v2/api-docs`, `/.well-known/openapi.json`.

**2. Histórico de URLs.** Lo que estuvo publicado sigue en los archivos públicos. Es el método que más endpoints *zombie* produce:

```shell-session
$ gau --subs target.com | grep -E '/api/|/v[0-9]+/' | sed 's/?.*//' | sort -u > endpoints.txt
```

**3. Superficie de red.** Subdominios (`dev.`, `staging.`, `uat.`, `api-internal.`), *certificate transparency* (`crt.sh`), y hosts virtuales: un `Host:` distinto sobre la misma IP alcanza APIs internas que no tienen DNS público. Procedimiento en [[05 - Enumeración de subdominios]].

**4. El cliente lo sabe todo.** El bundle JS y los *source maps* contienen todas las rutas que el front conoce, incluidas las que su UI nunca muestra. `katana` las extrae a escala; el detalle en [[23 - APIs web e identificación de endpoints]].

**5. Las fugas de documentación.** El vector más desatendido de 2026:

| Fuente | Qué buscar |
| - | - |
| **Workspaces públicos de Postman** | Colecciones que el equipo publicó sin querer, <mark style="background: #FF5582A6;">a menudo con tokens y entornos reales</mark> |
| SwaggerHub, APIs.guru, Stoplight | Especificaciones publicadas de APIs internas |
| GitHub / GitLab | `.har`, `insomnia.json`, `postman_collection.json`, `openapi.yaml` en repos y gists |
| Shodan / Censys / FOFA | Instancias de Swagger UI y gateways indexados |
| Wikis y Jira públicos | Documentación de endpoints internos |

**6. El diff entre versiones.** Cuando tengas `v1` y `v2` del mismo endpoint, compáralos formalmente en vez de a ojo:

```shell-session
$ oasdiff breaking https://api.target.com/swagger/v1/swagger.json \
                   https://api.target.com/swagger/v2/swagger.json
```

> [!tip]+ Qué dice el diff
> Un cambio entre versiones casi siempre documenta **el bug que arreglaron**. Si `v2` añadió un `security:` que `v1` no tenía, `v1` tiene un BFLA. Si `v2` quitó un campo de la respuesta, `v1` tiene *excessive data exposure*. Si `v2` añadió validación de un parámetro, `v1` acepta lo que sea. <mark style="background: #8000E1A6;">La versión deprecada y viva hereda todos los fallos que la nueva corrigió</mark>, y el changelog te dice cuáles son.

# Prevención

- **Inventario como código**: un catálogo generado automáticamente desde el gateway y desde el *service mesh*, no un documento mantenido a mano. Lo que no está en el catálogo no se enruta.
- **Ciclo de vida explícito**: anunciar la retirada con la cabecera **`Sunset`** ([RFC 8594](https://www.rfc-editor.org/rfc/rfc8594.html)) y un enlace `rel="sunset"` a la documentación, y **retirar de verdad** al cumplirse el plazo. Deprecar sin apagar no es deprecar.
- **Separación real de entornos**: los no productivos no comparten red, datos ni credenciales con producción. El fallo del caso base es tanto de inventario como de **datos reales en un entorno de pruebas**.
- **Mismos controles en todas las versiones**: autenticación, autorización, rate-limit y registro, verificados en CI para cada versión publicada.
- **Documentación interactiva fuera de producción**, y detección de *shadow APIs* comparando el tráfico observado contra el catálogo (lo que hacen los productos de *API discovery*).

Siguiente, el último riesgo: [[10 - Unsafe Consumption of APIs (API10)|Unsafe Consumption of APIs]].

## Fuentes

- OWASP — [API9:2023 Improper Inventory Management](https://owasp.org/API-Security/editions/2023/en/0xa9-improper-inventory-management/) (incluye el inventario de flujos de datos con terceros)
- [RFC 8594 — The Sunset HTTP Header Field](https://www.rfc-editor.org/rfc/rfc8594.html) (Informational, mayo de 2019)
- Herramientas verificadas el 2026-12-23: [oasdiff](https://github.com/oasdiff/oasdiff) v1.46.0 (2026-12-16) · [katana](https://github.com/projectdiscovery/katana) v1.9.0 (2026-12-02) · [gau](https://github.com/lc/gau) v2.2.4 (2024-10-28) · [waybackurls](https://github.com/tomnomnom/waybackurls)
- HTB Academy — *API Attacks* (borrador de partida, 2024)
