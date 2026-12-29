---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - SSRF
  - Tipo/Playbook
Descripción: "El procedimiento completo: confirmar por OOB, decidir si refleja o es ciega, qué método emite el servidor y por qué eso fija el techo en cloud metadata"
Fecha de actualización: 2026-12-29
Nota previa: "[[08 - Arsenal de herramientas SSRF]]"
Nota siguiente:
Area: "[[SSRF.base|SSRF]]"
---

Esta nota encadena el sub-tema en el orden en que se usa contra un objetivo real. Tres preguntas deciden el techo antes de intentar nada:

1. <mark style="background: #ADCCFFA6;">**¿Refleja o es ciega?**</mark> Se resuelve apuntando la app a sí misma. Si vuelve su propio HTML, tienes toda la explotación disponible; si no, el trabajo es construir un oráculo.
2. **¿Qué método emite el servidor?** Una SSRF que solo emite `GET` sin cabeceras personalizadas <mark style="background: #FF5582A6;">no puede con IMDSv2</mark>, ni con GCP, ni con Azure. Esto se comprueba en una petición y decide si el premio cloud está o no a tu alcance.
3. **¿Pasa por un proxy?** Si algo en el camino añade `X-Forwarded-For`, Azure y GCP rechazan la petición. <mark style="background: #8000E1A6;">La primitiva puede ser perfecta y el metadata seguir inalcanzable por una cabecera que tú no pones</mark>.

# El flujo

```mermaid
flowchart TD
    A["1 · Localizar el parámetro<br/>que pide algo por ti"] --> B["2 · Confirmar por OOB<br/>canal DNS primero"]
    B --> C{"¿Llega?"}
    C -->|"No"| D["Sin SSRF, o sin egreso.<br/>Control: ¿sale algo?"]
    C -->|"Sí"| E["3 · ¿Refleja o es ciega?<br/>apuntarla a sí misma"]
    E -->|"Refleja"| F["Port scan interno<br/>+ lectura directa"]
    E -->|"Ciega"| G["Oráculo: tiempo,<br/>código o error diferencial"]
    F --> H["4 · ¿Qué método emite?<br/>listener propio"]
    G --> H
    H -->|"GET sin cabeceras"| I["IMDSv2/GCP/Azure cerrados.<br/>Red interna sigue abierta"]
    H -->|"Método y cabeceras propias"| J["5 · Cloud metadata<br/>→ credenciales IAM"]
    I --> K["Servicios internos,<br/>file://, gopher://"]
    J --> L["6 · Compromiso de cuenta cloud"]
    K --> R["7 · Reporte"]
    L --> R
    style H fill:#ffb86c
    style L fill:#ff5582,color:#fff
    style R fill:#8000e1,color:#fff
```

# Señales

| Lo que ves | Qué significa | A dónde va |
| - | - | - |
| Llega la consulta **DNS** a tu canal OOB, pero no el HTTP | SSRF confirmada **y** filtrado de egreso | <mark style="background: #FFB86CA6;">dos hallazgos</mark>: usa DNS como oráculo |
| No llega ni DNS ni HTTP | sin SSRF, o sin egreso ninguno | el control de abajo lo distingue |
| Apuntas a `http://127.0.0.1/index.php` y vuelve el HTML de la propia app | <mark style="background: #ADCCFFA6;">**no es ciega**</mark> | toda la explotación disponible → [[03 - Explotación de SSRF\|03]] |
| Vuelve siempre lo mismo apuntes a donde apuntes | es **ciega** | hay que montar oráculo → [[04 - Blind SSRF\|04]] |
| A tu listener le entra un `GET` aunque enviaste `POST` | el servidor **fija el método** internamente | IMDSv2, GCP y Azure quedan fuera de alcance |
| A tu listener le entra tu `POST` con tus parámetros | comportamiento de **proxy**: respeta el método | el techo cloud está abierto |
| Puerto cerrado devuelve un error reconocible y distinto del abierto | tienes oráculo de **port scan** | mapea la red interna → [[02 - Identificación de SSRF\|02]] |
| `169.254.169.254` responde a un `GET` pelado | **IMDSv1**, legado y aún frecuente | ruta de oro: `/latest/meta-data/iam/security-credentials/` |
| `169.254.169.254` exige un `PUT` para obtener token | **IMDSv2** | necesitas método y cabecera propios, o no hay premio |
| GCP o Azure devuelven denegado con la cabecera correcta puesta | <mark style="background: #FF5582A6;">algo del camino añade `X-Forwarded-For`</mark> | ambos lo rechazan por diseño: busca una primitiva que no pase por el proxy |
| `100.100.100.200` o `192.0.0.192` responden | Alibaba Cloud u Oracle Cloud Classic | la IP de metadata **no siempre es la de AWS** |
| El parámetro acepta `file://` | lectura de ficheros del servidor | ya no es solo SSRF |
| `403` a tu payload pero no a una URL normal | filtro de esquema o de destino | [[05 - Evasión de defensas SSRF\|evasión]], no abandono |

> [!danger]+ Sin control, no hay oráculo
> **Uno**: antes de concluir «no hay SSRF», comprueba que tu canal OOB funciona — una petición desde tu propia máquina al mismo dominio. Sin eso no distingues «no hay inyección» de «no hay egreso» ni de «mi canal está caído». **Dos**: <mark style="background: #FF5582A6;">el port scan interno necesita referencia</mark>: apunta a un puerto que sabes cerrado y a uno que sabes abierto (el de la propia app) antes de interpretar nada.

# 1 · Dónde vive el parámetro

Cualquier sitio donde la app **pide algo por ti**: importar desde URL, webhooks, previsualización de enlace, conversión de documento, generación de PDF, comprobadores de salud, carga de avatar por URL, integraciones con terceros. En caja blanca, el sink es directo:

| Lenguaje | Sinks de petición saliente |
| - | - |
| **PHP** | `curl_exec` · `file_get_contents` · `fopen` · `fsockopen` |
| **Python** | `requests.get` · `urllib.request.urlopen` · `httpx` |
| **Node.js** | `http(s).get` · `axios` · `got` · `node-fetch` |
| **Java** | `URL.openConnection` · `HttpURLConnection` · `HttpClient` |
| **Go** | `http.Get` · `http.NewRequest` |
| **Ruby** | `open-uri` · `Net::HTTP` |

# 2-4 · Confirmar, clasificar y medir el método

En este orden exacto, porque cada paso barato evita trabajo caro:

```text
1. OOB            → ¿sale algo del servidor?
2. a sí misma     → ¿refleja o es ciega?
3. a tu listener  → ¿qué método y qué cabeceras emite de verdad?
```

El paso 3 es el que casi nadie hace y el que decide si el metadata cloud está a tu alcance. Se monta con `nc -lnvp 8000` y se mira **qué llega**, no qué enviaste.

# 5 · Evasión, cuando hay filtro

Las representaciones alternativas del destino, que es lo primero que se prueba contra una denylist:

| Forma | `127.0.0.1` | `169.254.169.254` |
| - | - | - |
| Decimal entero | `2130706433` | `2852039166` |
| Hexadecimal | `0x7f000001` | `0xa9fea9fe` |
| Octal | `0177.0.0.1` | `0251.0376.0251.0376` |
| Formato corto | `127.1` | — |
| IPv6 mapeada | `[::ffff:127.0.0.1]` | `[::ffff:a9fe:a9fe]` |
| IPv6 loopback / todo-cero | `[::1]` · `0.0.0.0` | — |

Y las otras tres familias, en orden de rendimiento: **confusión del parser de URL** (el `@`, el `#`, la barra de más), **redirección** (un `302` tuyo hacia el destino prohibido, que sortea la validación hecha solo en la primera URL) y **trucos de DNS** (un `A` tuyo apuntando a interno, o *rebinding* si la resolución se hace dos veces). Todo en [[05 - Evasión de defensas SSRF|05]].

# 6 · El techo: cuenta cloud

Con credenciales IAM en la mano, la llamada que siempre funciona y la enumeración de lo que esas credenciales alcanzan están en [[06 - De la SSRF al compromiso de la cuenta cloud|06]]. <mark style="background: #FFB86CA6;">Es el salto de «el servidor hace peticiones raras» a «controlo la cuenta»</mark>, y es lo que decide la severidad del informe.

# 7 · Reporte

El parámetro y el destino exactos, **la clase** (refleja o ciega, y el método que emite), el canal OOB usado con su identificador —para que el triador correlacione—, qué alcanzaste de la red interna descrito sin barrerla entera, y si hubo credenciales, **qué permisos tenían** sin usarlas más allá de identificar el principal. Formato y severidad: `Red Team/Pentesting/11 - Documentación y reporting/06 - Cómo redactar un hallazgo.md`.

> [!warning]+ Una SSRF ciega confirmada ya es reportable
> No esperes al metadata para reportar. <mark style="background: #8000E1A6;">Una petición saliente forzada y demostrada vale un informe por sí sola</mark>, y llega mucho antes que cualquier escalada. Y en cuanto haya credenciales reales de por medio, **para y avisa**: enumerar una cuenta cloud ajena sin autorización explícita para esa fase es salirse del alcance aunque la SSRF estuviera dentro.

# Criterio de abandono

- Todos los parámetros candidatos sondeados por OOB, **con el canal verificado**, y nada sale → no hay SSRF por esa vía. Antes de irte, prueba los parámetros que no parecen URLs: un `id` de recurso remoto, un nombre de host suelto, un `?format=` que carga una plantilla externa.
- Sale la consulta DNS pero nunca una conexión a nada → egreso filtrado a todo salvo DNS. <mark style="background: #FFB8EBA6;">No es un callejón</mark>: reporta la SSRF ciega y usa DNS para exfiltrar lo que puedas resolver.
- Es ciega y no consigues ninguna diferencia —ni de tiempo, ni de código, ni de error— entre un destino vivo y uno muerto → sin oráculo no hay extracción. Reporta la confirmación OOB y cierra; no inventes impacto.
- El servidor fija `GET` sin cabeceras y el objetivo era el metadata → ese techo está cerrado **por diseño**, y conviene decirlo: es una defensa que funciona. Queda la red interna, `file://` y `gopher://` si el esquema pasa.
- La cabecera correcta de GCP/Azure se envía y aun así deniega → casi seguro hay un proxy añadiendo `X-Forwarded-For`. Si no puedes evitar ese salto, el metadata es inalcanzable desde esta primitiva, no desde cualquiera.
- Agotadas las cuatro familias de evasión (representación, parser, redirección, DNS) contra una allowlist estricta de dominios → la defensa es correcta. Documéntalo como control efectivo y pasa a otra superficie.

> [!info]+ Notas que sostienen cada paso
> [[00 - Introducción a los ataques server-side|00 · server-side]] · [[01 - Introducción a SSRF|01]] · [[02 - Identificación de SSRF|02 · identificación]] · [[03 - Explotación de SSRF|03 · explotación]] · [[04 - Blind SSRF|04 · ciega]] · [[05 - Evasión de defensas SSRF|05 · evasión]] · [[06 - De la SSRF al compromiso de la cuenta cloud|06 · cuenta cloud]] · [[07 - Prevención de SSRF|07 · prevención]] · [[08 - Arsenal de herramientas SSRF|08 · arsenal]].
