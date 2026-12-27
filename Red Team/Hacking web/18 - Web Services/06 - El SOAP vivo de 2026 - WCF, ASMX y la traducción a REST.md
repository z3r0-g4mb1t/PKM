---
tags:
  - Web/Red-Team
  - Web-Services
  - Pentesting/Enumeracion
Descripción: "Dónde sigue vivo SOAP, cómo se reconoce cada stack por sus rutas y bindings, y el serializador de WCF que Microsoft declara inseguro por escrito"
Fecha de actualización: 2026-12-23
Nota previa: "[[05 - Ataques a xmlrpc.php]]"
Nota siguiente: "[[07 - Detección y evasión en Web Services]]"
Area: "[[Web Services.base|Web Services]]"
---

"SOAP está muerto" es falso de una forma muy concreta: no se escriben servicios SOAP nuevos, pero <mark style="background: #ADCCFFA6;">los que existen mueven el dinero y los datos de las organizaciones grandes</mark>, y llevan diez o quince años sin que nadie los mire. Esta nota sitúa dónde aparecen y cómo se reconoce cada variante, porque identificar el stack decide qué se prueba.

# Dónde vive

| Sector / producto | Qué habla SOAP |
| - | - |
| **Microsoft** | Exchange Web Services (`/EWS/Exchange.asmx`), SharePoint (`/_vti_bin/*.asmx`), Dynamics, BizTalk |
| **Banca y seguros** | Núcleos bancarios, pasarelas de pago antiguas, los esquemas de ACORD en seguros |
| **Telco** | Las APIs de TM Forum en su generación SOAP; aprovisionamiento y facturación |
| **Salud** | HL7 v3 e IHE sobre SOAP; sistemas de imagen y de historia clínica |
| **Administración pública** | Registros, notificaciones, pasarelas de firma electrónica |
| **ERP y logística** | SAP (servicios web de PI/PO), EDI encapsulado en SOAP |
| **Middleware / ESB** | MuleSoft, WSO2, Oracle Service Bus, IBM Integration Bus, Apache Axis2, Apache CXF |

El patrón común: <mark style="background: #FFB86CA6;">son integraciones *máquina a máquina*, sin interfaz de usuario</mark>. Por eso no aparecen en el inventario de aplicaciones web del cliente, no están en el alcance del escáner y no los ha visto un pentester nunca.

# Reconocer el stack

| Señal | Stack |
| - | - |
| `.asmx`, `.asmx?WSDL`, `?op=<Operacion>` | **ASP.NET Web Services (ASMX)**, el clásico de Microsoft |
| `.svc`, `.svc?wsdl`, `.svc?singleWsdl`, `/mex` | **WCF** |
| `net.tcp://`, `net.pipe://` en el `soap:address` | WCF con *binding* binario: <mark style="background: #FF5582A6;">ni HTTP ni texto</mark> |
| `/axis2/services/`, `/axis2-admin/` | **Apache Axis2** (Java) |
| `/services/`, cabecera `X-Powered-By: Servlet` | Axis 1.x, CXF u otro contenedor Java |
| `?wsdl` con namespaces `http://schemas.xmlsoap.org/` | SOAP 1.1 |
| `Content-Type: application/soap+xml` | SOAP 1.2 |
| `wsp:Policy` en el WSDL | WS-Policy activo: dice qué autenticación espera |

Dos rutas que merecen prueba inmediata por lo que entregan: **`/axis2/services/listServices`** enumera todos los servicios desplegados de un Axis2, y **`?singleWsdl`** de WCF devuelve el contrato con todos los esquemas embebidos en un fichero, sin tener que perseguir los `import`.

# WCF: los bindings deciden la postura

Un servicio WCF se configura con un *binding* que fija transporte, codificación y seguridad. Microsoft lo documenta de forma que conviene citar tal cual:

> *"By default, all bindings except the `<basicHttpBinding>` element have security enabled."*

Y, en la misma página: *"Always select a binding that includes security."* La consecuencia es directa:

| Binding | Transporte y codificación | Seguridad por defecto |
| - | - | - |
| <mark style="background: #FF5582A6;">`basicHttpBinding`</mark> | HTTP, texto/XML. Para interoperar con ASMX y WS-Basic Profile 1.1 | **Ninguna** |
| `wsHttpBinding` | HTTP, texto/XML, interoperable "WS" | Mensaje |
| `netTcpBinding` | TCP, **codificación binaria**, seguridad de Windows | Transporte |
| `netNamedPipeBinding` | Named pipes, binaria. Solo misma máquina | Transporte |
| `NetHttpsBinding` | HTTP/WebSocket, binaria por defecto | — |

<mark style="background: #8000E1A6;">El binding sin seguridad es justo el que se usa para hablar con los servicios legacy</mark>, que es donde más SOAP queda. Si encuentras un `.svc` con `basicHttpBinding`, la hipótesis de partida es que no hay ni cifrado ni autenticación a nivel de mensaje, y que todo depende de lo que haya puesto el servidor web delante.

El `netTcpBinding` plantea otro problema, esta vez para el atacante: el cuerpo va en **binario** y por TCP, así que Burp no sirve. Para tocarlo hace falta generar un cliente desde el `/mex` (con `svcutil.exe` o `dotnet-svcutil`) e instrumentarlo, o interceptar a nivel de socket.

## El serializador que Microsoft declara inseguro

El punto que convierte un servicio WCF en objetivo prioritario. Hay dos serializadores, y la diferencia es de seguridad, no de rendimiento. La documentación de `NetDataContractSerializer` dice, literalmente:

> *"NetDataContractSerializer is insecure. For more information, see the BinaryFormatter security guide."*

Y explica por qué: *"the NetDataContractSerializer includes CLR type information in the serialized XML, whereas the DataContractSerializer does not"*, de modo que *"can be used only if both the serializing and deserializing ends share the same CLR types"*.

<mark style="background: #FFB86CA6;">Que el **tipo CLR viaje en el mensaje** significa que el atacante elige qué clase se instancia al deserializar</mark>. Eso es la definición de [[01 - Deserialización insegura - de dato a ejecución de código|deserialización insegura]], y el camino a RCE pasa por una cadena de *gadgets* generada con `ysoserial.net`. Qué comprobar:

- Si el servicio usa `NetDataContractSerializer` (o el `BinaryFormatter` heredado), el hallazgo es crítico aunque no completes la cadena.
- Si usa `DataContractSerializer` con tipos conocidos declarados, la superficie es mucho menor: el conjunto de tipos aceptables es cerrado.
- En Java, el equivalente es un endpoint que deserialice con `ObjectInputStream`, y la herramienta es `ysoserial`.

El tratamiento completo —cómo se reconoce el formato, cómo se elige la cadena y qué hace cada *gadget*— está en [[00 - Serialización y deserialización - el formato por dentro|el sub-tema de deserialización]].

# La traducción a REST, y por qué importa

Muchas organizaciones no sustituyeron el SOAP: le pusieron un traductor delante. Azure API Management, MuleSoft, WSO2 y los gateways de AWS ofrecen "SOAP to REST", de modo que el cliente ve `POST /api/v1/orders` y el backend recibe un sobre SOAP.

Tres consecuencias:

1. **La validación del gateway no es la del servicio.** El traductor construye el XML a partir del JSON que recibe; si no escapa bien, un valor del JSON se convierte en **estructura** XML. Es [[14 - Introducción a XXE|inyección XML]] a través de una API REST aparentemente moderna.
2. **El servicio sigue ahí**, y a menudo alcanzable por su puerto original sin pasar por el traductor: el [[12 - API gateways, BFF y el perímetro de la API|ataque al perímetro]] en su versión más literal.
3. **El traductor publica el mapeo.** Su configuración —o su propia especificación OpenAPI— dice qué operación SOAP hay detrás de cada ruta REST, y con eso tienes el contrato del backend sin haber visto el WSDL.

> [!tip]+ El indicador que lo delata
> Un endpoint REST cuya respuesta de error trae un *fault* SOAP, un `faultstring`, un namespace `xmlsoap.org` o una traza de Java/.NET con clases de `javax.xml` o `System.ServiceModel`. <mark style="background: #FF5582A6;">Ese error te acaba de decir que detrás hay SOAP</mark>, y cambia por completo lo que hay que probar.

# Framework viejo, CVE viejos

Cuando el stack es un contenedor de servicios web heredado, antes de buscar lógica toca comprobar el producto:

- **Apache Axis 1.x** está retirado y sin soporte; cualquier despliegue actual es por inercia.
- **Apache Axis2**: la consola `/axis2-admin/` con credenciales por defecto permite desplegar servicios nuevos — es decir, ejecución de código.
- **Oracle WebLogic**: históricamente la familia de deserialización sobre T3 e IIOP, y varios fallos en sus componentes de web services.
- **Apache CXF** y los contenedores Java en general: fallos de parseo XML y de validación de firma.

La regla práctica: identifica producto y versión desde el WSDL, las cabeceras y los *faults*, y **comprueba el histórico de CVE antes de invertir horas en lógica de negocio**.

Siguiente: cómo se detecta todo esto en un objetivo real y cómo se evaden sus defensas: [[07 - Detección y evasión en Web Services]].

## Fuentes

- Microsoft, verificado el 2026-12-23: [System-Provided Bindings](https://learn.microsoft.com/dotnet/framework/wcf/system-provided-bindings) (*"By default, all bindings except the `<basicHttpBinding>` element have security enabled"* y la tabla de modos por defecto) · [`<netTcpBinding>`](https://learn.microsoft.com/dotnet/framework/configure-apps/file-schema/wcf/nettcpbinding) (seguridad de transporte y codificación binaria por defecto) · [`NetDataContractSerializer`](https://learn.microsoft.com/dotnet/api/system.runtime.serialization.netdatacontractserializer) (*"NetDataContractSerializer is insecure"* y la inclusión de información de tipo CLR) · [Publishing Metadata Endpoints](https://learn.microsoft.com/dotnet/framework/wcf/feature-details/publishing-metadata-endpoints)
- Microsoft — [BinaryFormatter security guide](https://learn.microsoft.com/dotnet/standard/serialization/binaryformatter-security-guide)
- [ysoserial.net](https://github.com/pwntester/ysoserial.net) (push 2026-09-07; última release v1.36 de 2023-10-17) · [ysoserial](https://github.com/frohoff/ysoserial) para Java (push 2025-12-04)
- Apache — [Axis 1.x retirement](https://axis.apache.org/) · [Axis2 documentation](https://axis.apache.org/axis2/java/core/)
