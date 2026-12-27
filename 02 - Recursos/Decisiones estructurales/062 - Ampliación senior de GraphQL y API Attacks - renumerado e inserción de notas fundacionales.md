---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-23
Estado: Aceptada
---

## Contexto

`16 - GraphQL` (8 notas, 4.936 palabras) y `17 - API Attacks` (13 notas, 8.069 palabras) venían de los módulos de CPTS y CWEE de HTB Academy con una media de ~620 palabras por nota, menos de la mitad del estándar del vault. Tres problemas concretos:

1. **Títulos genéricos** heredados del índice de HTB (`01 - Information Disclosure`, `03 - Injection Attacks`) que no dicen de qué va la nota en un índice `.base`.
2. **Huecos fundacionales**: faltaba el transporte (GraphQL-over-HTTP), la federación, la reconstrucción de esquema sin introspección, el BaaS gestionado, los gateways, la matriz de autorización y gRPC entero.
3. **Orden de lectura incorrecto** en cuanto se insertara lo fundacional: el transporte y la reconstrucción de esquema van antes que la explotación, no al final.

Añadido a eso, erratas verificadas contra fuente primaria (el `allowBatchedHttpRequests` de Apollo Server, que por defecto es `false` y desmonta el ejemplo estrella de HTB; `CWE-200` asignado a un fallo de autorización; herramientas muertas presentadas como vigentes).

## Decisión

**Renumerar ambas carpetas e insertar las notas nuevas en su posición lógica**, no al final.

- `16 - GraphQL`: 8 → **14 notas** (`00`–`13`), 21.640 palabras. Seis net-new, siete renombradas, los 7 ficheros antiguos borrados tras escribir los nuevos.
- `17 - API Attacks`: 13 → **17 notas** (`00`–`16`), 23.606 palabras. La espina OWASP `00`–`10` se mantiene en su numeración (es la taxonomía oficial y debe poder citarse por número) y se amplía; lo transversal se inserta después: `11` matriz de autorización, `12` gateways y BFF, `13`–`14` gRPC, `15` detección (antes `11`, **reorientada**: fuera el recon duplicado, que vive en `02 - Reconocimiento Web/23` y `/24`), `16` arsenal (antes `12`, reescrito con comandos y estado verificado).
- `18 - Web Services`: 7 → **9 notas** (`00`–`08`), 3.622 → 10.560 palabras. Dos net-new insertadas en su sitio: `02` WS-Security (UsernameToken, firmas, XSW) justo después del contrato, y `06` el SOAP vivo de 2026 (WCF, ASMX, serializadores y traducción a REST) antes de detección. Las cinco restantes renumeradas a `03`–`05`, `07` y `08`.

Los enlaces entrantes del resto del vault se reescribieron en lote (`grep -rlZ | xargs -0 sed -i`): 11 ficheros para GraphQL, 1 para API Attacks, 2 para Web Services.

## Alternativas descartadas

- **Añadir las notas nuevas al final sin renumerar.** Habría evitado tocar enlaces entrantes, pero deja `01 - Information Disclosure` como segunda nota del tema y la reconstrucción de esquema como la decimocuarta, cuando se necesita antes de explotar nada. El orden `prev`/`next` **es** el itinerario de estudio: romperlo vacía de sentido la cadena.
- **Híbrido**: renombrar los títulos genéricos sin cambiar los números. No resuelve el orden y deja huecos numéricos que confunden más que renumerar del todo.
- **Renumerar también la espina OWASP** de API Attacks para intercalar las notas transversales por afinidad temática. Descartado: `API1`…`API10` es una taxonomía citable y el número de nota debe coincidir con el del riesgo.

## Consecuencias

- **Cadenas Zettelkasten** verificadas en las tres carpetas: una sola cabecera, una sola cola, invariante `X.next = Y ⇄ Y.prev = X` correcta en los 13 + 16 + 8 pares.
- **Enlaces**: cero rotos en las tres tras la verificación (83 wikilinks distintos solo en API Attacks). Dos fantasmas intencionales de GraphQL (`12 - API gateways…`, `15 - Detección…`) quedaron resueltos al escribir la tanda 2.
- **`.base` sin cambios**: los tres filtran por `Area`, que es idéntico en todas las notas.
- **Tag nuevo**: `gRPC` (2 notas). `API` y `Web-Services` se reutilizaron.
- **Enlaces entrantes añadidos** desde `02 - Reconocimiento Web/23`, `10 - Authentication/11` y `/Avanzado/13`, `11 - Web Attacks/IDOR/10` y `/13`, `20 - NoSQL Injection/12`, `24 - CSRF/03`, `36 - Deserialización/02`.
- **Total de la ampliación**: 16.627 → **60.012** palabras en 40 notas (28 originales + 12 net-new), ×3,6.

## Pasada de verificación (2026-12-23, posterior a la escritura)

Repaso completo de las tres carpetas contra fuente primaria. Cazó **cinco erratas en la redacción propia**, que es lo que la regla de verificación del `CLAUDE.md` predice (el error suele estar en lo que uno escribe, no solo en la fuente):

1. `__Schema.types(includeDeprecated: true)` en la introspección por fases — **inválido**: ese campo no acepta argumentos en ninguna edición de la spec. Solo `__Type.fields` y `__Type.enumValues` lo declaran en October 2021, y el borrador lo extiende a `__Schema.directives` e `__Type.inputFields`.
2. graphw00f prueba **22** rutas en modo `-d`, no «~40». Sustituido el número por la lista real y por las rutas que le faltan (`/admin/graphql`, `/api/v1/graphql`, `/subscriptions`…).
3. graphql-cop tiene **13** tests, no 12. Enumerados por familia, con lo que **no** cubre (authz, inyección, profundidad, coste, federación).
4. Apollo Server: la nota daba **v5.5.5** como major actual cuando **v6.0.0 es GA desde 2026-12-10** (v6.0.1 el 17). Corregido, y aprovechado: v6 exige `graphql-js` v17 y Node ≥ 22.18.
5. CVE-2025-23369 (XSW en GHES) se corrigió en **cuatro ramas** (3.12.14, 3.13.10, 3.14.7, 3.15.2), no solo en «3.12.14+» — una instancia en 3.13.5 sigue siendo vulnerable.

Y añadió material nuevo de fuente primaria que no estaba:

- **`GHSA-9q82-xgwf-vj6h`** — el *bypass* de la prevención de XS-Search de Apollo por un bug de CORS de un navegador, con la primitiva concreta (`Content-Type: message/`) y la asimetría query/mutation. Explica *por qué* existe la restricción de la v5.5.0 que la nota ya citaba sin razón.
- **`CVE-2026-54783` / `GHSA-gqv6-pwcg-87r8`** — XSW en WS-Security de CoreWCF (7,4 alta, junio 2026): un mensaje firmado capturado permite operar como la víctima sin límite de reintentos, y `DetectReplays` no lo para porque el atacante pone un `Timestamp` nuevo. Es la demostración práctica de las dos recomendaciones de la nota de WS-Security.
- **`GHSA-xf7q-mfv9-cvhx`** — DoS alta en `startStandaloneServer` (`>= 5.0.0, < 5.5.4`): crash del proceso con una petición malformada.
- **`exposeLimits: true`** por defecto en los cinco plugins de GraphQL Armor: cruzar el límite devuelve el límite configurado, lo que ahorra la búsqueda binaria entera.
- **`hideSuggestions` de v6 cubre los errores de coerción** y `hideSchemaDetailsFromClientErrors` de v5 no: el oráculo de coerción sobrevive a la configuración «endurecida» de Apollo Server 5. Más la ventana de la v6.0.0, que ignoraba la opción vieja en silencio hasta que la v6.0.1 añadió el `throw`.
- **El `-d` de clairvoyance** (`query { FUZZ }` por defecto): sin él no se enumeran las mutations.
- **El *method override* explicado de verdad** (API5), verificado en el código de Symfony y Spring: qué stack respeta qué, la condición de que el método real sea `POST`, y que el bug vive en la coexistencia de `getMethod()` y `getRealMethod()`.
- **Los dos límites de los payloads XML** (Web Services 04): dentro de `CDATA` no se decodifica nada, y las referencias de carácter cuelan datos pero no estructura.

Verificado además sin encontrar fallo: los 17 códigos de estado de gRPC (0–16), los defaults de `grpc-go` (4 MiB / `MaxInt32`), las once cabeceras de Kong en `constants.lua`, los ocho defaults numéricos de GraphQL Armor, el `toGlobalId` de `graphql-relay-js`, el `294 Partial Success` de GraphQL-over-HTTP, los once códigos de error de Apollo, y las fechas de actividad de las veinte herramientas de los tres arsenales.
- `mapeo-paths.md` actualizado con la nueva numeración de las tres carpetas.
