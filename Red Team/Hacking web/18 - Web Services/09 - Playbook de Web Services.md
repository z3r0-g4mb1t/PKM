---
tags:
  - Web/Red-Team
  - Web-Services
  - Pentesting/Explotacion
  - Tipo/Playbook
Descripción: "El procedimiento contra un servicio SOAP, WSDL o XML-RPC: del contrato al despacho, de la cabecera al cuerpo, y qué probar cuando el binding no es HTTP"
Fecha de actualización: 2027-01-02
Nota previa: "[[08 - Arsenal de herramientas para Web Services]]"
Nota siguiente:
Area: "[[Web Services.base|Web Services]]"
---

Este playbook cubre los *web services* clásicos —SOAP/WSDL, XML-RPC, JSON-RPC y sus stacks: WCF, ASMX, Axis2, CXF— que las notas de [[00 - Introducción a las API Attacks|API Attacks]] no tocan porque están orientadas a REST/JSON. <mark style="background: #FFB86CA6;">Legacy no significa muerto: significa poco auditado</mark>, y es el terreno donde aparece el dinero y los datos sensibles de banca, seguros, telco, salud, administración y ERP.

> [!important]+ Las tres reglas de este procedimiento
> **1 · Primero el contrato, siempre.** Donde una API REST obliga a adivinar endpoints, un servicio SOAP **publica su esquema** con los nombres internos de las operaciones y los tipos exactos de cada parámetro. Sin él se trabaja a ciegas; con él tienes el mapa completo de la superficie. Y si el `?wsdl` devuelve `403`, <mark style="background: #ADCCFFA6;">`?singleWsdl` y `/mex` son rutas distintas con controles distintos</mark>.
>
> **2 · El `Header` es la mitad del mensaje y casi nadie lo prueba.** El pentester medio ataca el `Body` y deja la cabecera intacta. Ahí viven la autenticación (WS-Security), el enrutado (WS-Addressing, que regala un SSRF por diseño si respeta el `ReplyTo`) y las políticas. Es la mitad más interesante.
>
> **3 · XXE primero, el resto después.** El cuerpo **es** XML, así que el parser corre antes que toda la lógica y, por tanto, antes que toda la validación. Es el vector número uno y el único que no depende de qué haga la operación. Después XPath y SQLi en cada parámetro, y las demás según lo que el WSDL diga que hace el servicio.

```mermaid
flowchart TD
    A["Content-Type: text/xml<br/>o cabecera SOAPAction"] --> B["Buscar el contrato:<br/>las once rutas"]
    B --> C{"¿Hay WSDL?"}
    C -->|"Sí"| D["Volcar con zeep:<br/>operaciones y tipos"]
    C -->|"No"| E["Faults como oráculo<br/>+ descompilar el cliente<br/>+ fuerza bruta de SOAPAction"]
    E --> D
    D --> F{"¿Qué stack es?"}
    F -->|".svc / mex"| G["WCF: ¿basicHttpBinding?<br/>¿NetDataContractSerializer?"]
    F -->|".asmx"| H["ASMX: ?op= y DISCO"]
    F -->|"/axis2/services/"| I["listServices +<br/>CVE del contenedor"]
    F -->|"net.tcp:// binario"| J["Generar cliente<br/>con dotnet-svcutil"]
    D --> K{"¿Hay wsse:Security<br/>en la cabecera?"}
    K -->|"UsernameToken"| L["Replay: quitar Nonce<br/>y Created"]
    K -->|"ds:Signature"| M["XSW: ¿qué cubre<br/>la firma? ¿quién<br/>elige la clave?"]
    K -->|"No hay"| N["Operación restringida:<br/>matriz de 8 pruebas<br/>de action spoofing"]
    L --> O["Inyección: XXE primero,<br/>luego el catálogo"]
    M --> O
    N --> O
    G --> O
    H --> O
    I --> O
    J --> O
    O --> P["Triaje: operación invocada,<br/>identidad y alcance real"]
```

# Señales

| Señal literal | Qué significa | Acción |
| - | - | - |
| `Content-Type: text/xml` + cabecera `SOAPAction` | Servicio SOAP **1.1**, aunque no veas el WSDL | Delata el servicio por sí solo; busca el contrato |
| `Content-Type: application/soap+xml` | SOAP **1.2**: la operación se mueve al `action` del media type | <mark style="background: #FF5582A6;">Ningún WAF busca la operación ahí</mark> |
| `?wsdl` responde `200` con `SIZE:0` | El contenido está tras un parámetro | `ffuf` con `-fs 0 -mc 200`; sin esos filtros el resultado es ilegible |
| `?wsdl` → `403` pero `?singleWsdl` → `200` | Rutas distintas, controles distintos | `?singleWsdl` trae además todos los esquemas embebidos |
| `/axis2/services/listServices` responde | **Enumera todos** los servicios desplegados | Una petición y tienes el inventario |
| `/axis2-admin/` con credenciales por defecto | Permite desplegar servicios nuevos | Es ejecución de código, no *information disclosure* |
| `soap:address` apuntando a `http://srv-prod-04.interna.corp:8080` | <mark style="background: #FFB86CA6;">Hostname interno, nomenclatura y un puerto sin el proxy delante</mark> | Activo nuevo para el inventario del engagement |
| `<wsdl:import location="http://...">` en el contrato | Hay **otro** contrato ahí, y si el servidor resuelve los imports que tú mandas, es SSRF | Dos cosas a la vez: más superficie y un vector |
| Operaciones con verbos `Execute*`, `Admin*`, `Debug*`, `Impersonate*` | Las que no aparecen en la aplicación cliente son las interesantes | Aunque estén restringidas, saber que existen habilita el action spoofing |
| `xs:anyType` o `xs:any` en el esquema | El servicio acepta XML arbitrario | <mark style="background: #FF5582A6;">Invitación a XXE y a confusión de tipos</mark> |
| `xs:base64Binary` en un parámetro | Subida de ficheros **dentro** de SOAP | Path traversal en el nombre del adjunto, y MTOM/SwA como superficie |
| `xs:string` sin `maxLength` ni patrón | Inyección de lo que sea | El tipado protege a los numéricos y a nadie más |
| `wsp:Policy` en el WSDL | WS-Policy activo | Te dice qué autenticación espera el servicio, gratis |
| Namespace `http://www.w3.org/2005/08/addressing` | WS-Addressing activo | Probar `ReplyTo`/`FaultTo` (SSRF por diseño) y `wsa:Action` (despacho alternativo) |
| `Type="...#PasswordText"` en el `UsernameToken` | Contraseña **en claro**. Y es el valor **por defecto** | Sobre HTTP sin TLS son credenciales en el cable |
| `Type="...#PasswordDigest"` | <mark style="background: #8000E1A6;">La propia spec dice que *"offers no real additional security"*</mark> | Implica que el servidor guarda la contraseña **recuperable**, y el digest es SHA-1 crackeable offline |
| El mensaje capturado se reenvía tal cual y funciona | `Nonce` y `Created` son **opcionales** en la spec | Prueba las cuatro variantes: tal cual, `Created` antiguo, mismo `Nonce`, y sin ninguno de los dos |
| El servicio está balanceado y acepta un `Nonce` repetido al reintentar | La caché de nonces es **local al nodo** | Es lo primero que se omite al escalar; reintenta hasta caer en otro nodo |
| `ds:Reference URI="#TheBody"` y la lógica lee por posición | **XML Signature Wrapping** | Mueve el original a donde el verificador lo encuentre por `Id`, inyecta el falso donde mira el procesador |
| La firma cubre el `Body` pero no el `Header` | Manipula el `Header` | `WS-Addressing`, `Timestamp`, el propio `UsernameToken` |
| `wsse:BinarySecurityToken` con un certificado que tú adjuntas | Si el servidor no valida la cadena, <mark style="background: #FF5582A6;">firmas con tu propia clave</mark> | Mismo fallo que el `jku`/`x5u` de JWT |
| `CoreWCF.Primitives` 1.8.0 o 1.9.0 | `CVE-2026-54783`, alta 7,4, XSW con replay **sin rate limit** | Pide la versión: es una comprobación de una pregunta |
| `DetectReplays` activado y el replay funciona igual | El atacante pone un `Timestamp` **nuevo**; la detección mira ese | Por eso hay que firmar el `Timestamp` dentro de lo firmado |
| `<error>This function is only allowed in internal networks</error>` | Hay control de acceso por operación | Línea base del action spoofing: ahora las siete pruebas restantes |
| `LoginRequest` en el cuerpo + `SOAPAction: "ExecuteCommand"` devuelve resultado | **Action spoofing confirmado** | *Confused deputy*: una capa autoriza por el cuerpo, otra despacha por la cabecera |
| `SOAPAction` vacía o ausente y la operación se ejecuta | Muchos stacks caen al despacho por cuerpo | <mark style="background: #FF5582A6;">Las filas 4, 5 y 6 de la matriz son las que más veces funcionan</mark>: la validación comprueba «si hay cabecera, que coincida» |
| Dos hijos en el `soap:Body` | El filtro ve el primero, el parser puede procesar el segundo | Ninguna operación legítima lo necesita |
| Un *fault* que lista las operaciones válidas | El oráculo cuando no hay contrato | `method X not found` frente a `invalid parameters for Y` es el diferencial |
| `call_user_func_array`, `$$var`, `array_map($fn, …)` con `$fn` controlable | *Dynamic dispatch* sobre entrada del usuario | El atacante elige **qué función se ejecuta**: RCE sin tocar el comando |
| `escapeshellarg` bien aplicado pero la función es controlable | Saneado el dato equivocado | Falsa sensación de seguridad: el bug no está donde parece |
| `basicHttpBinding` en un `.svc` | <mark style="background: #FF5582A6;">El **único** binding de WCF sin seguridad por defecto</mark> | Hipótesis de partida: ni cifrado ni auth de mensaje; todo depende de lo que haya delante |
| `NetDataContractSerializer` o `BinaryFormatter` | Microsoft lo declara **inseguro por escrito**: el tipo CLR viaja en el mensaje | El atacante elige qué clase se instancia → `ysoserial.net`. Crítico aunque no completes la cadena |
| `net.tcp://` o `net.pipe://` en el `soap:address` | Binding binario: **Burp no llega** | Generar cliente con `dotnet-svcutil` desde el `/mex` e instrumentarlo |
| Un error REST con `faultstring`, namespace `xmlsoap.org` o clases de `System.ServiceModel` | <mark style="background: #8000E1A6;">Detrás de esa API moderna hay SOAP</mark> | Cambia por completo lo que hay que probar: inyección XML a través de JSON |
| `system.listMethods` responde | Introspección de XML-RPC: es el `__schema` del protocolo | Completar con `system.methodSignature` y `system.methodHelp`: el contrato entero sin WSDL |
| `system.multicall` en la lista | N llamadas en una petición HTTP | Rompe todo rate-limit que cuente **peticiones**; el tope de WordPress son 60.000 caracteres `<` |
| `pingback.ping` en la lista | SSRF por diseño | Revela la IP real tras Cloudflare, escanea puertos internos, y sirve de reflector |
| El objetivo aplica `add_filter('xmlrpc_enabled','__return_false')` | <mark style="background: #FF5582A6;">Mata la fuerza bruta y deja el SSRF intacto</mark> | La propia documentación de WordPress lo advierte verbatim: sigue probando `system.listMethods` |
| `&#x27;` pasa el filtro y el parser entrega `'` | El filtro trabaja sobre la cadena, el parser entrega otra cosa | Cuela **datos**, no estructura: sirve para SQLi, shell o LDAP, no para inyectar elementos |
| `<![CDATA[&#x27;]]>` no funciona | Dentro de CDATA **no se decodifica nada** | Son alternativas, nunca acumulables. Y CDATA no puede contener `]]>` |
| El payload llega íntegro pero no ejecuta | Doble decodificación: el escape de una capa anula la otra | Prueba a codificar solo en una. Y al revés: `&amp;&amp;` cuela un `&&` a través de un filtro literal |

> [!danger]+ Control de alcance
> Tres cosas de este playbook actúan más allá del objetivo. El **`pingback.ping` como reflector** manda tráfico a un tercero: se prueba contra un host propio y nunca se encadena. El **`system.multicall`** con miles de intentos es una fuerza bruta: el hallazgo es que el lote se acepta, y eso se demuestra con dos entradas, no con tres mil. Y el `ExecuteCommand` de un action spoofing **ejecuta de verdad**: elige `whoami` o `id`, documéntalo y para — una shell interactiva sobre un servicio de producción de banca o salud no es evidencia, es intrusión. Para los bindings binarios y los clientes generados, todo sobre un entorno aislado.

# Fase 1 · Localizar el servicio

Los *web services* no aparecen en el inventario de aplicaciones web del cliente porque son integraciones máquina a máquina sin interfaz de usuario. Por eso no están en el alcance del escáner y no los ha visto un pentester nunca. Cuatro vías:

**En el tráfico que ya tienes**: `Content-Type: text/xml` o `application/soap+xml` con una cabecera `SOAPAction` delata un servicio SOAP aunque el WSDL no esté a la vista.

**Fuzzing de rutas** sobre la tabla de once patrones —`?wsdl`/`?WSDL` (prueba ambos: hay stacks sensibles a mayúsculas), `.asmx?WSDL`, `.svc?singleWsdl`, `/mex`, `?disco`, `/axis2/services/`, `?xsd=1`, `/_vti_bin/*.asmx`, `/EWS/Exchange.asmx`—. <mark style="background: #FFB8EBA6;">UDDI se cerró en 2006</mark>: es casilla a marcar, no técnica.

**Dorks**: `inurl:?wsdl`, `filetype:wsdl`, `inurl:.asmx`, `inurl:/axis2/services`. Los buscadores llevan años indexando contratos expuestos. Shodan y Censys para los de puertos no estándar.

**Por el error de una API REST**: un *fault* SOAP, un `faultstring` o una traza con `javax.xml`/`System.ServiceModel` en la respuesta de error de un endpoint aparentemente moderno. Eso significa traductor SOAP-to-REST delante, y tres consecuencias: la validación del gateway no es la del servicio, el servicio sigue alcanzable por su puerto original, y la configuración del traductor publica el mapeo.

# Fase 2 · El contrato

Conseguirlo es el primer objetivo, siempre. El volcado con `zeep` —operaciones con firma y tipos— es el inventario que necesita todo lo demás:

```shell-session
$ python -m zeep --no-verify --no-strict https://target/servicio.svc?singleWsdl
```

`--no-strict` acepta respuestas que no cumplen el esquema, que es justo lo que buscas; `--no-verify` es obligatorio en interno, donde los autofirmados son la norma. El contrato no se lee entero: se busca por orden de rentabilidad —verbos peligrosos, tipos que delatan el vector, el `soap:address`, los `import`, los namespaces—.

**Si no hay contrato, el trabajo no se acaba.** Los *faults* hablan y a menudo listan las operaciones válidas. El cliente SOAP —una app de escritorio, un JAR, un `.NET`— lleva el proxy generado del WSDL dentro, con todos los nombres en claro: descompilar es más rápido que adivinar. Y la cabecera `SOAPAction` funciona como oráculo de enumeración: el mismo cuerpo válido con cientos de valores, leyendo el *fault* diferencial, con nombres adivinados por convención del dominio y por el prefijo del namespace, que suele revelar el espacio de nombres del equipo que lo escribió.

Sobre el reporte: el WSDL expuesto es *information disclosure* de manual, y se reporta como el `swagger.json` de una REST — no como «fuga de información» genérica, sino listando **qué** operaciones sensibles publica.

# Fase 3 · Identificar el stack

Identificar el stack decide qué se prueba, y tres señales cambian el plan entero:

**WCF con `basicHttpBinding`** — es el único binding que Microsoft documenta sin seguridad habilitada por defecto, y es justo el que se usa para hablar con servicios legacy. Hipótesis de partida: ni cifrado ni autenticación de mensaje.

**WCF con `NetDataContractSerializer`** — Microsoft lo declara inseguro por escrito, porque incluye la información de tipo CLR en el XML serializado. Que el tipo viaje en el mensaje significa que el atacante elige qué clase se instancia: es deserialización insegura por definición, y el hallazgo es crítico aunque no completes la cadena de gadgets.

**Binding binario (`net.tcp://`, `net.pipe://`)** — Burp no sirve. Hay que generar el cliente desde el `/mex` con `dotnet-svcutil` (o `wsdl2java` para Java) e instrumentarlo desde código, que es lo mismo que editar el XML en Repeater pero en C#. Y una comprobación que paga: <mark style="background: #FFB86CA6;">si el `.svc` está protegido por HTTP, mira si el mismo servicio publica `net.tcp://`</mark> — es el mismo código sin nada delante.

Cuando el stack es un contenedor heredado —Axis 1.x retirado, Axis2 con su consola de administración, WebLogic con su familia de deserialización sobre T3— **comprueba el histórico de CVE antes de invertir horas en lógica de negocio**.

# Fase 4 · La cabecera

La mitad del mensaje que casi nadie prueba. Tres bloques:

**`UsernameToken`** — cuatro pruebas de replay en orden: reenviar tal cual (si el servicio no exige `Nonce` y `Created`, funciona indefinidamente), con un `Created` antiguo (la spec *sugiere* cinco minutos como mínimo, y sugerir no es obligar), con el mismo `Nonce` (la caché es lo primero que se omite al escalar a varios nodos), y quitando los dos (si el servidor los trataba como opcionales, acabas de desactivar la protección entera).

**Firma** — las dos preguntas de siempre: **¿qué cubre la firma?** Si cubre el `Body` pero no el `Header`, manipula el `Header`; si cubre un elemento y no sus hermanos, inserta hermanos. **¿Quién elige la clave?** Si el `KeyInfo` referencia un certificado que el atacante adjunta y el servidor no valida la cadena contra un almacén de confianza explícito, el atacante firma con su propia clave. Las ocho variantes de XSW se prueban igual en un `wsse:Security` que en una `saml:Assertion` —<mark style="background: #8000E1A6;">SAML es XML firmado y WS-Security es XML firmado</mark>— y `SAML Raider` las automatiza.

**WS-Addressing** — si está presente, merece una prueba explícita: si el `ReplyTo` o el `FaultTo` se respetan, tienes un SSRF ciego regalado por el protocolo, no por un bug. Y el `wsa:Action` es el tercer sitio donde puede vivir el despacho de la operación.

# Fase 5 · El despacho

La matriz de ocho pruebas de action spoofing es la puerta de esta fase, y existe porque el hueco está **en la especificación**: el cliente *debe* enviar `SOAPAction`, nada obliga al servidor a comprobar que concuerda con el cuerpo, y la propia spec invita a filtrar por ella en cortafuegos. Obligatoria de enviar, no verificada y recomendada como criterio de filtrado: la definición de un control evadible.

Cuerpo = operación permitida, objetivo = operación prohibida. Las combinaciones van del spoofing clásico (cuerpo permitido + cabecera prohibida) al inverso, a la cabecera vacía, a la ausente, a los dos hijos en el `Body`, al `action` del `Content-Type` de SOAP 1.2 y al `wsa:Action` de WS-Addressing. <mark style="background: #FF5582A6;">Las tres del medio son las que más veces funcionan en servicios que *sí* validan</mark>, porque la validación comprueba «si hay cabecera, que coincida» y no contempla su ausencia.

El patrón va más allá de SOAP: es el mismo desincronismo que el [[06 - Introducción a HTTP Request Smuggling|request smuggling]] y el *verb tampering*. Cuando audites cualquier API, busca dónde la autorización y el routing leen fuentes diferentes.

# Fase 6 · El cuerpo

**XXE primero**, porque ataca el parser y el parser está antes que toda la lógica. Si el XML lo construye el servicio y tú solo controlas el valor de un parámetro, no puedes declarar un `DOCTYPE`: ahí la vía es [[18b - XInclude y XXE sin control del DOCTYPE|XInclude]].

Después, el catálogo según lo que la operación diga hacer: XPath (muy común aquí, donde los datos ya son XML), SQLi, LDAP, command injection, SSTI, path traversal en los parámetros de fichero y en los `xs:base64Binary`, y deserialización en el serializador del framework —que corre **antes** que tu código—.

Cuando el parámetro está tipado, el framework valida antes de llegar a la aplicación. Lo que funciona: buscar los `xs:string` sin restricciones (que son la mayoría), `CDATA` para meter caracteres que romperían el XML, referencias de carácter para evadir filtros que corren antes del parser, elementos repetidos (qué valor gana depende del parser y a menudo no es el que validó el filtro), atributos en vez de texto, y la cabecera además del cuerpo.

Los dos límites que invalidan la mitad de los payloads que circulan: **dentro de `CDATA` no se decodifica nada** (son alternativas, no acumulables), y **las referencias de carácter cuelan datos, no estructura** — `&#60;` se entrega como el carácter `<` dentro de un valor de texto, no como apertura de etiqueta. Basta y sobra para una SQLi o un `;` de shell; no sirve para inyectar elementos XML nuevos.

# Fase 7 · Triaje

La asimetría de telemetría es el argumento más fuerte del informe: <mark style="background: #FF5582A6;">casi todo ocurre dentro de un `POST 200` a una única URL</mark>. El log del servidor web registra la misma línea para todas las operaciones, el WAF parsea mal el XML anidado y no entiende el binario de `netTcpBinding`, y el logging del middleware legacy suele estar en `ERROR`. Eso significa dos cosas: que el hallazgo es difícil de refutar con logs, y que la recomendación tiene que incluir telemetría de aplicación —operación invocada, identidad y resultado— porque sin ella un `POST 200` es ruido de fondo.

Lo que sí delata a un atacante, y hay que pedir en la recomendación: ráfaga de *faults* del mismo origen, discrepancia `SOAPAction` ↔ cuerpo (la detección más barata y precisa de todas), `DOCTYPE` o `ENTITY` en el mensaje (ningún cliente legítimo los manda: una sola aparición es un intento de XXE), `Nonce` repetido o `Created` fuera de ventana, y volumen o tamaño anómalo en el cuerpo.

## Límites de alcance

Fuera: el lado REST de las APIs, que vive en [[00 - Introducción a las API Attacks|API Attacks]] con el OWASP API Top 10; la mecánica completa de [[14 - Introducción a XXE|XXE]] y de la [[00 - Serialización y deserialización - el formato por dentro|deserialización]], que son sub-temas propios y aquí solo se invocan; las ocho variantes de [[13 - Ataque de envoltura de firma XML (XSW)|XSW]], desarrolladas sobre SAML; la fuerza bruta de login por XML-RPC, que está en [[02 - Login y fuerza bruta en WordPress]]; y [[13 - gRPC - fundamentos, transporte y enumeración|gRPC]], que comparte la asimetría de telemetría pero es otro protocolo.

# Criterio de abandono

1. **No hay contrato por ninguna de las once rutas, los *faults* no diferencian, y no hay cliente que descompilar.** Sin inventario de operaciones, la fuerza bruta de `SOAPAction` sin nombres de dominio es un palo de ciego caro.
2. **El servicio valida contra el esquema del WSDL antes de procesar.** Eso cierra los cuerpos con hijos de más, los tipos inesperados y buena parte del spoofing de una vez.
3. **El despacho es por el cuerpo y la discrepancia con `SOAPAction` devuelve un *fault*.** Las ocho pruebas de la matriz están agotadas; no hay una novena.
4. **`DOCTYPE` está deshabilitado en el parser.** Cierra la clase XXE entera. Comprueba `XInclude` antes de darlo por cerrado, que es otra ruta hacia el mismo sitio.
5. **El mensaje va firmado completo, con el `Timestamp` dentro de lo firmado, y la verificación es contra una política que dice qué elementos deben ir firmados.** No basta con «la firma es válida»: si además hay política, XSW no tiene hueco.
6. **El binding es binario y no hay `/mex` ni forma de generar el cliente.** Sin contrato y sin proxy posible, el coste de instrumentar a nivel de socket rara vez lo justifica frente a otras superficies del engagement.
7. **El serializador es `DataContractSerializer` con tipos conocidos declarados.** El conjunto de tipos aceptables es cerrado: la superficie de deserialización es mucho menor y casi nunca paga seguir.
8. **El servicio no hace nada que importe.** Un endpoint de *health check* o de eco sobre SOAP no merece las siete fases, por muy mal protegido que esté.

> [!info]+ Las notas que sostienen cada fase
> **Anatomía y stack WS-***: [[00 - Introducción a Web Services y APIs]] · **El contrato**: [[01 - WSDL - enumeración y descubrimiento]] · **La cabecera**: [[02 - WS-Security - UsernameToken, firmas y XML Signature Wrapping]] · **El despacho**: [[03 - SOAP Action Spoofing]] · **El cuerpo**: [[04 - Command Injection en Web Services]] · **XML-RPC**: [[05 - Ataques a xmlrpc.php]] · **Stacks reales**: [[06 - El SOAP vivo de 2026 - WCF, ASMX y la traducción a REST]] · **Detección y evasión**: [[07 - Detección y evasión en Web Services]] · **Arsenal**: [[08 - Arsenal de herramientas para Web Services]]
>
> **Transversales**: [[14 - Introducción a XXE]] · [[18b - XInclude y XXE sin control del DOCTYPE]] · [[13 - Ataque de envoltura de firma XML (XSW)]] · [[00 - Serialización y deserialización - el formato por dentro]] · [[01 - Deserialización insegura - de dato a ejecución de código]] · [[00 - Introducción a las API Attacks]] · [[12 - API gateways, BFF y el perímetro de la API]] · [[13 - gRPC - fundamentos, transporte y enumeración]] · [[02 - Login y fuerza bruta en WordPress]] · [[07 - Abuso de coste - aliasing, batching y DoS]] · [[06 - Introducción a HTTP Request Smuggling]]
