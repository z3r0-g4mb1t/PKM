---
tags:
  - Web/Red-Team
  - Web-Services
  - Pentesting/Enumeracion
Descripción: "Las once rutas donde vive el contrato, cómo leer un WSDL buscando superficie de ataque y qué hacer cuando no hay contrato ninguno"
Fecha de actualización: 2026-12-23
Nota previa: "[[00 - Introducción a Web Services y APIs]]"
Nota siguiente: "[[02 - WS-Security - UsernameToken, firmas y XML Signature Wrapping]]"
Area: "[[Web Services.base|Web Services]]"
---

<mark style="background: #ADCCFFA6;">El WSDL (Web Service Description Language) es un fichero XML que describe un web service</mark>: qué **operaciones** ofrece, dónde residen y cómo invocarlas (parámetros, tipos, *bindings*). Es el contrato del servicio y, para un atacante, <mark style="background: #FF5582A6;">el mapa completo de la superficie de ataque</mark>.

La ventaja sobre REST es enorme: donde una API REST obliga a adivinar endpoints, un servicio SOAP **publica su esquema**, con los nombres internos de las operaciones y los tipos exactos de cada parámetro. Conseguirlo es el primer objetivo, siempre.

# Las rutas donde vive el contrato

| Patrón | Tecnología |
| - | - |
| `?wsdl`, `?WSDL` | El estándar de facto. Sensible a mayúsculas en algunos stacks: <mark style="background: #FFB8EBA6;">prueba ambos</mark> |
| `/servicio.wsdl`, `/servicio?wsdl=1` | Fichero servido como recurso |
| `.asmx?WSDL` | ASP.NET Web Services clásico |
| `.svc?wsdl` · `.svc?singleWsdl` | WCF. **`?singleWsdl`** devuelve el contrato con todos los esquemas **embebidos**, en un solo fichero: mucho más cómodo |
| `/mex`, `.svc/mex` | *Metadata Exchange* de WCF: un endpoint SOAP que sirve los metadatos |
| `?disco`, `/servicio.disco` | **DISCO**, la tecnología de descubrimiento de Microsoft |
| `/soap`, `/services`, `/ws`, `/axis2/services/` | Rutas por convención. `/axis2/services/listServices` **enumera todos** los servicios de un Axis2 |
| `?xsd=1`, `?xsd=xsd0` | Los esquemas por separado cuando el WSDL los importa |
| `/_vti_bin/*.asmx` | SharePoint |
| `/EWS/Exchange.asmx` | Exchange Web Services |
| UDDI | El registro global. Muerto desde hace años; no lo busques |

## Cuando el contrato está detrás de un parámetro

En el laboratorio, `/wsdl` existe pero responde vacío (`SIZE:0`): el contenido está tras un parámetro. Primero el endpoint, luego el parámetro:

```shell-session
$ ffuf -w /usr/share/seclists/Discovery/Web-Content/burp-parameter-names.txt \
       -u 'http://TARGET:3002/wsdl?FUZZ' -fs 0 -mc 200
wsdl  [Status: 200, Size: 4461, Words: 967, Lines: 186]
```

`-fs 0` filtra las respuestas vacías y `-mc 200` acota a los `200`: sin esos dos filtros, el endpoint devuelve `200` vacío para todo y el resultado es ilegible.

# Anatomía del WSDL

Un WSDL 1.1 se estructura así (de dentro afuera):

| Elemento | Qué define | Valor para el atacante |
| - | - | - |
| `definitions` | Raíz; nombre y namespaces | Fingerprint del stack por los namespaces |
| `types` | El esquema XML de los parámetros | <mark style="background: #FFB86CA6;">Los tipos exactos: dónde cabe un payload</mark> |
| `message` | Mensajes de entrada y salida | — |
| `portType` | Agrupa operaciones (en WSDL 2.0 → `interface`) | La lista de operaciones |
| `operation` | Las **SOAP actions** disponibles | El objetivo del [[03 - SOAP Action Spoofing\|action spoofing]] |
| `binding` | Protocolo, estilo (`document`/`rpc`) y codificación | Si es SOAP 1.1 o 1.2, y cómo formar el mensaje |
| `service` | El `soap:address` con la **ubicación** | <mark style="background: #FF5582A6;">A menudo un hostname o IP interna</mark> |

> [!info]+ WSDL 2.0 existe y casi nunca lo verás
> WSDL 2.0 es Recomendación del W3C desde 2007: renombra `portType` a `interface`, elimina `message` (los tipos van directos) y añade soporte REST. La adopción fue mínima. <mark style="background: #FFB8EBA6;">Prácticamente todo lo desplegado es WSDL 1.1</mark>, así que es el que hay que saber leer.

En el laboratorio, el WSDL delata dos operaciones:

```xml
<s:element name="ExecuteCommandRequest">
  <s:complexType><s:sequence>
    <s:element minOccurs="1" maxOccurs="1" name="cmd" type="s:string"/>
  </s:sequence></s:complexType>
</s:element>
...
<wsdl:operation name="ExecuteCommand">
  <soap:operation soapAction="ExecuteCommand" style="document"/>
</wsdl:operation>
```

<mark style="background: #FFB86CA6;">Una operación `ExecuteCommand` con un parámetro `cmd`</mark>. Aunque esté restringida, saber que existe habilita el ataque de [[03 - SOAP Action Spoofing]].

## Leer un WSDL buscando superficie

No se lee entero: se busca. Por orden de rentabilidad:

1. **Operaciones con verbos peligrosos**: `Execute*`, `Run*`, `Exec*`, `Admin*`, `Debug*`, `Test*`, `Upload*`, `Download*`, `Query*`, `Export*`, `Reset*`, `Impersonate*`. Las que no aparecen en la aplicación cliente son las interesantes.
2. **Tipos que delatan el vector**:
   - `xs:string` sin `maxLength` ni patrón → inyección de lo que sea.
   - `xs:base64Binary` → **subida de ficheros** dentro de SOAP.
   - `xs:anyType`, `xs:any` → el servicio acepta XML arbitrario; <mark style="background: #FF5582A6;">es una invitación a XXE y a confusión de tipos</mark>.
   - `xs:dateTime`, `xs:int` → candidatos a desbordamiento lógico y a *type juggling*.
3. **El `soap:address`**: si apunta a `http://srv-prod-04.interna.corp:8080/...`, acabas de obtener nomenclatura interna, un hostname nuevo y quizá un puerto alternativo sin el proxy delante.
4. **Los `import`**: `<wsdl:import location="http://...">` y `<xsd:import schemaLocation="http://...">`. Dos cosas a la vez: amplían la superficie (hay **otro** contrato ahí) y, si el servidor resuelve los imports que **tú** envías, son [[07 - Server-Side Request Forgery (API7)|SSRF]].
5. **Los namespaces y las extensiones**: `wsp:Policy` revela qué autenticación espera el servicio; `wsaw:`, `wsam:` indican WS-Addressing activo.

## Generar un cliente desde el contrato

Mejor que montar los sobres a mano. Con **zeep** (5.0.0, 2026-12-11), un solo comando vuelca el contrato legible:

```shell-session
$ pip install zeep
$ python -m zeep http://TARGET:3002/wsdl?wsdl
Prefixes:
     ns0: http://tempuri.org/
Global elements:
     ExecuteCommandRequest(cmd: xsd:string)
Service: Service
     Port: ServiceSoap (Soap11Binding)
        Operations:
           ExecuteCommand(cmd: xsd:string) -> ExecuteCommandResult: xsd:string
```

Ese volcado —operaciones con firma y tipos— es el inventario que necesita el resto del trabajo. Luego se invoca desde Python (`client.service.ExecuteCommand(cmd="id")`), que es mucho más rápido que editar XML en Repeater. Flags útiles: `--no-verify` (certificados autofirmados, habitual en interno), `--verbose` (vuelca las peticiones) y `--no-strict`, que <mark style="background: #FFB8EBA6;">acepta respuestas que no cumplen el esquema</mark> — imprescindible cuando el servidor devuelve algo inesperado, que es justo lo que buscas.

Dónde encaja esta lectura dentro del recorrido completo: [[09 - Playbook de Web Services|playbook del sub-tema]].

# Cuando no hay contrato

Pasa, y no cierra el trabajo:

- **Los *faults* hablan.** Invoca una operación inventada: muchos stacks responden con un *fault* que **lista las operaciones válidas** o dice *"method X not found"* frente a *"invalid parameters for Y"*. Ese diferencial es el oráculo.
- **El `?singleWsdl` o el `/mex`** pueden estar abiertos aunque el `?wsdl` devuelva `403`: son rutas distintas, con controles distintos.
- **El cliente lo sabe**: un cliente SOAP (una app de escritorio, un JAR, un `.NET`) lleva el proxy generado del WSDL dentro, con todos los nombres en claro. Descompilar es más rápido que adivinar.
- **Fuerza bruta de `SOAPAction`** con nombres por convención, leyendo el código de respuesta y el *fault* ([[03 - SOAP Action Spoofing]]).

> [!important]+ El WSDL es *information disclosure* de manual
> Exponerlo revela operaciones internas que el atacante no debería conocer. Aunque estén protegidas, el mapa es el primer paso de todo ataque. Trátalo como el `swagger.json` de una API REST — y repórtalo igual: no como "fuga de información" genérica, sino listando **qué** operaciones sensibles publica.

Con el contrato en mano, el siguiente paso es la cabecera del mensaje, donde vive la autenticación: [[02 - WS-Security - UsernameToken, firmas y XML Signature Wrapping]].

## Fuentes

- W3C — [WSDL 1.1 (Note, 2001)](https://www.w3.org/TR/2001/NOTE-wsdl-20010315) y [WSDL 2.0 Part 1 (Recomendación, 2007)](https://www.w3.org/TR/wsdl20/) (renombrado de `portType` a `interface`)
- Microsoft — [Metadata Exchange en WCF](https://learn.microsoft.com/dotnet/framework/wcf/feature-details/publishing-metadata-endpoints) (`/mex`, `?singleWsdl`)
- [zeep](https://github.com/mvantellingen/python-zeep) 5.0.0 (2026-12-11): invocación `python -m zeep <wsdl>` y flags `--cache`, `--no-verify`, `--verbose`, `--no-strict` verificados en `src/zeep/__main__.py` el 2026-12-23; soporta SOAP 1.1/1.2, WS-Addressing y WSSE
- OWASP — [WSTG — Testing Web Services](https://owasp.org/www-project-web-security-testing-guide/)
- HTB Academy — *Web Service & API Attacks* (borrador de partida)
