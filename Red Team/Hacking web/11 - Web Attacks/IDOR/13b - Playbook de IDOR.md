---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - IDOR
  - Tipo/Playbook
Descripción: "El procedimiento completo: el método de las dos cuentas, el oráculo de acierto que no es el código de estado, y las ocho técnicas que resucitan un IDOR bloqueado"
Fecha de actualización: 2026-12-29
Nota previa: "[[13 - Herramientas para IDOR]]"
Nota siguiente: "[[14 - Introducción a XXE]]"
Area: "[[IDOR.base|IDOR]]"
---

Esta nota encadena el sub-tema en el orden en que se usa contra un objetivo real. Tres ideas que deciden todo:

1. <mark style="background: #ADCCFFA6;">**La referencia expuesta no es el bug.**</mark> El bug es que **falta la comprobación de propiedad**. Un `id=1337` visible no es un hallazgo; un `id=1337` ajeno que responde con datos, sí.
2. **Dos cuentas, siempre.** El método es el *diff*: haces la acción con la cuenta A, repites la petición con la sesión de B y comparas. <mark style="background: #FF5582A6;">Sin la segunda cuenta no puedes distinguir «el objeto es mío» de «no hay control»</mark>.
3. **El código de estado casi nunca es el oráculo.** Muchos IDOR responden `200` a todo, incluido lo que no existe. El acierto se mide por diferencia contra tu línea base o por un campo extraído.

# El flujo

```mermaid
flowchart TD
    A["1 · Dos cuentas<br/>y la línea base de cada una"] --> B["2 · Mapear referencias<br/>URL · cuerpo · JSON · cabeceras · JS"]
    B --> C["3 · Diff: la petición de A<br/>con la sesión de B"]
    C --> D{"¿Responde con<br/>datos ajenos?"}
    D -->|"Sí"| E["4 · Fijar el oráculo de acierto<br/>diff · campo extraído · longitud"]
    D -->|"No: 403/404"| F["5 · Las ocho técnicas<br/>que resucitan un IDOR"]
    F --> D
    E --> G["6 · Enumerar según la forma del ID"]
    G --> H{"¿Solo lectura?"}
    H -->|"Lectura"| I["Fuga de datos.<br/>Mide el alcance"]
    H -->|"Escritura"| J["7 · Encadenar:<br/>leak → mass assignment → privesc"]
    I --> R["8 · Reporte"]
    J --> R
    style C fill:#ffb86c
    style J fill:#ff5582,color:#fff
    style R fill:#8000e1,color:#fff
```

# Señales

## El oráculo: qué cuenta como acierto

| Oráculo | Cuándo sirve | Cómo se aplica |
| - | - | - |
| **Diff contra tu línea base** | casi siempre | guarda tu propia respuesta y quédate con las que difieren |
| **Un campo extraído** | cuando la respuesta trae un dato identificativo | *grep-extract* del nombre, el correo o la ruta |
| **Longitud de respuesta** | respuestas de tamaño variable | `-fs` / `-ms` en `ffuf`, ordenar por longitud en Intruder |
| **Código de estado** | <mark style="background: #FFB8EBA6;">raramente</mark> | muchos IDOR devuelven `200` a todo, incluido lo inexistente |
| **Tiempo de respuesta** | el objeto existe pero no se devuelve | una consulta que encuentra algo tarda más que una que no |

## Lo que dice la forma del identificador

| Forma del ID | Qué significa | Estrategia |
| - | - | - |
| Secuencial | regalo | `seq 1 10000`, con rate limit |
| Secuencial con huecos | objetos borrados | barre el rango completo; los huecos **no son obstáculo** |
| Compuesto (`2024-00123`) | patrón derivable | genéralo con `seq` y `printf`, no con wordlist |
| Timestamp o *snowflake* | lleva la hora dentro | acota por fecha conocida y barre milisegundos |
| Numérico corto pero no ordinal | hay un mapeo | wordlist de IDs **recolectados** de respuestas y JS, no generada |
| `UUID` v4 | <mark style="background: #FFB8EBA6;">no se enumera</mark> | cosecha identificadores en vez de adivinarlos |
| `UUID` v1 | contiene timestamp y MAC | el espacio se reduce muchísimo si conoces la hora de creación |
| Referencia opaca (base64, hash, cifrada) | hay una receta | reconstrúyela → [[09 - Bypass de referencias codificadas\|09]] |

## Lo que dice el rechazo

| Lo que ves | Qué significa | A dónde va |
| - | - | - |
| `GET /api/user/2` da `403` pero `POST`/`PUT` no | <mark style="background: #FF5582A6;">control de acceso incoherente entre verbos</mark> | cambiar el método |
| `id=2` bloqueado pero `id[]=2` o `{"id":[2]}` pasa | el validador ve un tipo y el backend desempaqueta otro (*JSON globbing*) | envolver el ID |
| `?id=1&id=2` devuelve el objeto de `2` | el filtro lee uno y el sink el otro | *parameter pollution* |
| Valida `id` pero resuelve por `email`, `username` o `phone` | identificador alternativo | sustituir el campo |
| `/api/v2/user/2` parcheado pero `/api/v1/user/2` no | la versión antigua conserva el bug | versiones viejas de API |
| `/user/2` bloqueado pero `/user/2.json` o `/user/2/` no | rutas alternativas con distinto control | sufijos |
| Responde igual sin la cabecera `Authorization` | el endpoint no autentica | <mark style="background: #FFB86CA6;">convierte el IDOR en no-autenticado</mark>: sube la severidad |
| El objeto es tuyo pero de **otro tenant** y responde | nadie comprobó el `tenant_id` | [[11b - Aislamiento multi-tenant e IDOR en SaaS\|aislamiento multi-tenant]] |
| La respuesta trae campos que la UI no muestra | el objeto serializado expone más de lo necesario | *mass assignment* → [[10 - IDOR en APIs inseguras\|10]] |

> [!danger]+ Sin control, no hay oráculo
> <mark style="background: #FF5582A6;">La línea base es tu propia respuesta</mark>, guardada antes de empezar: la del objeto que **sí** es tuyo. Y hace falta un segundo control que casi nadie hace: pide un ID que **sabes que no existe** (uno absurdamente alto). Si responde igual que uno ajeno, el `200` no significa nada y necesitas otro oráculo. Sin esas dos referencias, un barrido de 10.000 IDs produce 10.000 falsos positivos o ninguno.

# 1-2 · Dónde se esconden hoy

No solo en `?id=`: en el **cuerpo** de un `POST`, en el JSON anidado, en un campo de un objeto serializado, en cabeceras propias de la app, en el `Referer`, en rutas de descarga de ficheros, en identificadores de *tenant*, y <mark style="background: #8000E1A6;">en los ficheros JS, que son la mejor fuente de identificadores y de endpoints no documentados</mark>. El mapa completo de superficie, y de dónde se cosechan los IDs, en [[07 - Identificación de IDORs|07]].

# 5 · Las ocho técnicas, cuando devuelve 403

Están en la tabla de § Señales con su disparador. El orden de rendimiento: **quitar la autenticación** primero (es gratis y a veces lo cambia todo), luego **cambiar el método**, luego **envolver el ID**, luego **versión vieja de API**. Encoding y *parameter pollution* al final, porque dependen de que haya un WAF o un parser raro de por medio → [[12 - Detección, evasión y prevención de IDOR|12]].

# 7 · De leer a comprometer

El patrón que sube la severidad de golpe: **leak → mass assignment → privesc**. Se lee un objeto ajeno para obtener el campo que falta (un ID interno, un rol, un token), y se escribe con él → [[11 - Encadenamiento de IDOR|11]]. <mark style="background: #FFB86CA6;">El salto de leer a ejecutar</mark> vive en los parámetros ocultos del objeto serializado → [[10 - IDOR en APIs inseguras|10]].

# 8 · Reporte

El endpoint y el parámetro, **las dos cuentas** y qué hizo cada una, el dato ajeno obtenido —identificativo pero **mínimo**, no un volcado—, el oráculo usado, el alcance medido (cuántos objetos son accesibles) y si hay escritura, qué cambia. Formato y severidad: `Red Team/Pentesting/11 - Documentación y reporting/06 - Cómo redactar un hallazgo.md`.

> [!warning]+ No barras 10.000 objetos para demostrarlo
> Tres objetos ajenos demuestran lo mismo que la base entera, y no convierten tu informe en una brecha. Además te delata: <mark style="background: #FF5582A6;">«objetos distintos por sesión y unidad de tiempo» es la firma directa del ataque y casi no tiene falsos positivos</mark>; «IDs en orden monótono» también, y esa sí se evade barajando la lista. Un `COUNT` estimado y tres ejemplos es la forma correcta de medir alcance.

# Criterio de abandono

- Las dos cuentas devuelven `403` o `404` en todos los endpoints, y han caído las ocho técnicas → el control de propiedad es coherente. Antes de cerrar, prueba el eje **tenant**: mucha gente comprueba el dueño del objeto y casi nadie la organización.
- Los IDs son `UUID` v4 y no has podido cosechar ninguno ajeno → la enumeración está cerrada **por diseño**. El IDOR puede seguir existiendo: el bug no es el formato del ID, es la falta de comprobación. Busca una fuga de identificadores (listados, exportaciones, notificaciones, JS).
- Responde `200` tanto a objetos ajenos como a IDs inexistentes y no hay diferencia de contenido, longitud ni tiempo → <mark style="background: #FFB8EBA6;">no tienes oráculo</mark>, no «no hay IDOR». Consigue uno antes de barrer nada.
- Lectura confirmada pero sin escritura ni campo escalable → reporta la fuga con su alcance real. No fuerces un encadenamiento que no existe.
- El endpoint responde igual sin `Authorization` → para de probar IDs y reporta **eso**: un endpoint sin autenticación es más grave que un IDOR, y cambia la clase del hallazgo.
- Hay rate limit que hace inviable el barrido → no abandones: tres aciertos bastan. Y si el `403` llega también a peticiones limpias, estás baneado.

> [!info]+ Notas que sostienen cada paso
> [[06 - Introducción a IDOR|06 · qué es el bug de verdad]] · [[07 - Identificación de IDORs|07 · identificación]] · [[08 - Enumeración masiva de IDOR|08 · enumeración]] · [[09 - Bypass de referencias codificadas|09 · referencias opacas]] · [[10 - IDOR en APIs inseguras|10 · APIs y mass assignment]] · [[11 - Encadenamiento de IDOR|11 · encadenamiento]] · [[11b - Aislamiento multi-tenant e IDOR en SaaS|11b · multi-tenant]] · [[12 - Detección, evasión y prevención de IDOR|12 · evasión y prevención]] · [[13 - Herramientas para IDOR|13 · Autorize y Auth Analyzer]].
