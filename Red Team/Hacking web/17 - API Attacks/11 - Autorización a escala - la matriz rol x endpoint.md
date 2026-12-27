---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - API
Descripción: "El método sistemático para auditar BOLA, BFLA y BOPLA de una API entera: construir la matriz identidad x operación, automatizar el barrido e interpretar las celdas"
Fecha de actualización: 2026-12-23
Nota previa: "[[10 - Unsafe Consumption of APIs (API10)]]"
Nota siguiente: "[[12 - API gateways, BFF y el perímetro de la API]]"
Area: "[[API Attacks.base|API Attacks]]"
---

Los tres fallos de autorización —[[01 - Broken Object Level Authorization (API1)|BOLA]], [[05 - Broken Function Level Authorization (API5)|BFLA]] y [[03 - Broken Object Property Level Authorization (API3)|BOPLA]]— son el grueso de los hallazgos reales de una API, y <mark style="background: #ADCCFFA6;">ningún escáner los encuentra</mark>: detectar uno exige saber **quién debería** poder hacer qué, y eso no está en ninguna especificación ni en ninguna firma.

Probarlos endpoint por endpoint, a mano, no escala: una API mediana tiene 60 operaciones y 5 roles, o sea **300 celdas** antes de contar los objetos. Lo que sí escala es construir la matriz primero y luego rellenarla de forma automatizada.

# La matriz

Tres ejes, y los tres hacen falta:

| Eje | Contenido | Qué fallo descubre |
| - | - | - |
| **Identidad** | Cada rol × cada tenant, más el anónimo | BFLA |
| **Operación** | Cada par (ruta, método) del inventario | BFLA y *verb tampering* |
| **Objeto** | Un recurso propio y uno ajeno por cada tipo | BOLA |

Cada celda guarda dos cosas: el resultado **esperado** y el **observado**. <mark style="background: #8000E1A6;">El hallazgo es la discrepancia, no el código de estado</mark>.

## El conjunto mínimo de identidades

Con dos cuentas no basta. El conjunto que funciona son **cinco**:

| Identidad | Para qué sirve |
| - | - |
| `A` — usuario de bajo privilegio | La identidad atacante |
| <mark style="background: #FFB8EBA6;">`A'` — **otra** cuenta del mismo rol</mark> | Distingue "la función existe para mi rol" de "accedo a objetos de otro". Sin `A'` no se puede separar BOLA de comportamiento normal |
| `B` — rol administrativo | Genera el tráfico privilegiado que luego se reproduce con `A` |
| `C` — cuenta de **otro tenant** | Rompe el aislamiento multi-tenant, que es el hallazgo más caro en SaaS |
| `∅` — anónimo | Un endpoint que responde sin token es un fallo mayor |

Y un detalle operativo: **crear objetos con cada identidad antes de empezar** y anotar sus IDs. La matriz necesita un objeto propio y uno ajeno de cada tipo; improvisarlos a mitad del barrido es la vía rápida a conclusiones falsas.

## De dónde sale el resultado esperado

Tres fuentes, por orden de fiabilidad:

1. **La documentación**: cada `security:` del OpenAPI y cada mención a un rol es una aserción que hay que falsar ([[05 - Broken Function Level Authorization (API5)|BFLA]]).
2. **El endpoint de roles**, si existe (`/api/v1/roles/current-user`): te dice qué debería poder hacer la identidad actual. En el laboratorio de HTB los roles se llaman como el endpoint (`Suppliers_GetAll`), lo que hace el mapeo directo.
3. **La UI del rol privilegiado**: lo que `B` puede pulsar define el conjunto de operaciones privilegiadas a probar con `A`.

# Automatizar el barrido

## Los proxies de autorización

| Herramienta | Qué hace | Límite |
| - | - | - |
| **Autorize** (Burp) | Reproduce cada petición que navegas con la cookie/cabecera de otra identidad, y la clasifica con su *enforcement detector* | <mark style="background: #FF5582A6;">Solo reproduce lo que navegas</mark>: si `A` nunca ve la UI de admin, esas peticiones no existen |
| **Auth Analyzer** (Burp) | Igual, con varias sesiones a la vez y **extracción de token por regex** (renueva el JWT solo cuando caduca) | Mismo límite de cobertura |
| **AuthMatrix** (Burp) | Matriz explícita rol × petición, con ejecución por lotes | Repositorio sin cambios desde 2024-03; útil pero sin mantenimiento activo |

Dos ajustes que marcan la diferencia en Autorize y que casi nadie toca:

- **El *enforcement detector*** compara la respuesta con la original. Por defecto se fija en el contenido; en una API conviene añadir reglas por **código de estado** y por **longitud**, porque un `403` con cuerpo JSON y un `200` con datos ajenos pueden medir casi lo mismo.
- **Los filtros de alcance**: sin excluir el `/login`, el `/refresh` y los estáticos, el panel se llena de ruido y los hallazgos se pierden entre cientos de filas verdes.

La conclusión práctica: estas herramientas cubren el eje **identidad** muy bien y el eje **operación** solo parcialmente. El inventario completo de endpoints ([[23 - APIs web e identificación de endpoints]], [[09 - Improper Inventory Management (API9)]]) tiene que ir **antes**, y lo que falte hay que inyectarlo a mano en el proxy.

## El barrido guiado por el OpenAPI

Cuando hay especificación, el barrido se automatiza entero. El esqueleto, con `GET` solamente —lo seguro para una primera pasada:

```python
#!/usr/bin/env python3
"""Matriz identidad x operacion a partir de un OpenAPI. Solo GET: no muta estado."""
import json, sys, requests

BASE   = "https://api.target.com"
SPEC   = json.load(open(sys.argv[1]))
IDS    = {"A": "<jwt_a>", "Aprime": "<jwt_a2>", "C": "<jwt_otro_tenant>", "anon": None}
SAMPLE = {"id": "7", "ID": "7", "name": "laptop"}        # valores para los path params

ops = [(p, m) for p, item in SPEC["paths"].items()
              for m in item if m.lower() == "get"]

print("path;method;" + ";".join(IDS))
for path, method in sorted(ops):
    url = BASE + path
    for key, val in SAMPLE.items():                       # sustituye {id} -> 7
        url = url.replace("{%s}" % key, val)
    if "{" in url:                                        # param sin valor de muestra
        continue
    row = []
    for name, jwt in IDS.items():
        h = {"Accept": "application/json"}
        if jwt:
            h["Authorization"] = "Bearer " + jwt
        try:
            r = requests.get(url, headers=h, timeout=10)
            row.append("%d/%d" % (r.status_code, len(r.content)))
        except requests.RequestException:
            row.append("ERR")
    print("%s;%s;%s" % (path, method, ";".join(row)))
```

La salida es un CSV que se abre en una hoja de cálculo y se ordena por la columna de `anon` y la de `C`: <mark style="background: #FF5582A6;">toda fila donde esas columnas no sean `401`/`403` es un candidato</mark>.

> [!danger]+ Por qué solo `GET` en la primera pasada
> Un barrido con `POST`, `PATCH` y `DELETE` sobre una API real **modifica datos**, y `DELETE` sobre objetos ajenos es destructivo e irreversible. El orden correcto: primero `GET` para localizar las desviaciones, después los métodos que escriben **solo sobre los endpoints sospechosos** y **solo sobre objetos creados por ti**, y nunca en producción sin autorización explícita para operaciones de escritura.

# Interpretar las celdas

El código de estado miente a menudo. Qué significa cada resultado:

| Observado | Lectura |
| - | - |
| `200` con datos de otro | BOLA confirmado — **compruébalo por el campo de propietario** |
| `200` con lista **vacía** | El filtro por propietario funciona. No es hallazgo |
| `200` pero idéntico al de tu propio objeto | Puede ser caché o un endpoint que ignora el ID. Varía el ID y vuelve a medir |
| `403` | El control existe. Prueba otro verbo, otra versión y el *method override* |
| `404` | <mark style="background: #FFB8EBA6;">Ambiguo</mark>: "no existe" u "oculto por autorización". Compáralo con un ID que sabes que existe y con uno inventado: si responden distinto, hay **enumeración** aunque no haya acceso |
| `500` | Llegaste al código sin pasar por el control: bug de autorización **y** de manejo de errores |
| `401` con token válido | El control está en el perímetro, no en el servicio ([[12 - API gateways, BFF y el perímetro de la API]]) |

# Cómo se reporta

Cuarenta celdas rotas no son cuarenta vulnerabilidades. Agrúpalas por **causa**:

- Un rol al que le falta la comprobación en todo un controlador → **un** hallazgo de BFLA con la lista de endpoints como evidencia.
- Un patrón de consulta que no filtra por propietario en varios endpoints → **un** BOLA con alcance medido.
- Y las excepciones individuales, por separado.

<mark style="background: #8000E1A6;">La matriz misma es el mejor anexo del informe</mark>: una tabla de verde/rojo muestra de un vistazo si el problema es sistémico o puntual, y eso cambia la recomendación — de "añadir la comprobación aquí" a "centralizar la autorización en la capa de datos".

## Fuentes

- OWASP — [Authorization Testing Automation Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Authorization_Testing_Automation_Cheat_Sheet.html) · [WSTG — Authorization Testing](https://owasp.org/www-project-web-security-testing-guide/latest/4-Web_Application_Security_Testing/05-Authorization_Testing/)
- Estado verificado el 2026-12-23 vía API de GitHub: [Autorize](https://github.com/Quitten/Autorize) (upstream, último push 2026-03-21; la versión del BApp Store es el fork de PortSwigger) · [Auth Analyzer](https://github.com/simioni87/auth_analyzer) (push 2026-09-03, release v1.1.14 de 2024-04-23) · [AuthMatrix](https://github.com/SecurityInnovation/AuthMatrix) (sin cambios desde 2024-03-07)
- Corey Ball — *Hacking APIs*, capítulos de autorización
