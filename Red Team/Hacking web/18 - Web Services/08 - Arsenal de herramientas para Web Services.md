---
tags:
  - Web/Red-Team
  - Web-Services
  - Pentesting/Explotacion
  - Tipo/Arsenal
Descripción: "Qué herramienta de SOAP sigue viva y cuál lleva ocho años parada, con el comando que la hace útil y las alternativas cuando el stack es binario"
Fecha de actualización: 2026-12-23
Nota previa: "[[07 - Detección y evasión en Web Services]]"
Nota siguiente: "[[09 - Playbook de Web Services]]"
Area: "[[Web Services.base|Web Services]]"
---

El testing de SOAP es sobre todo **manual**: los escáneres genéricos apenas lo cubren. Y el arsenal que recomiendan las guías arrastra un problema que conviene mirar de frente antes de nada — <mark style="background: #FF5582A6;">las dos extensiones de Burp que todo el mundo cita llevan casi una década sin tocarse</mark>.

# Estado real de las herramientas

Verificado vía API de GitHub el **2026-12-23**:

| Herramienta | Última actividad | Veredicto |
| - | - | - |
| [SoapUI](https://github.com/SmartBear/soapui) | push 2026-12-17 | <mark style="background: #FF5582A6;">Vivo</mark>. La pieza central |
| [zeep](https://github.com/mvantellingen/python-zeep) | 5.0.0 · 2026-12-11 | Vivo. La vía programática |
| [SAML Raider](https://github.com/CompassSecurity/SAMLRaider) | v2.5.2 · 2026-02-24 | Vivo. Para XSW sobre WS-Security |
| [ysoserial.net](https://github.com/pwntester/ysoserial.net) | push 2026-09-07 | Mantenido (release v1.36 de 2023) |
| [Wsdler](https://github.com/NetSPI/Wsdler) | **push 2018-06-25** | Parado hace 8 años. Útil, con reservas |
| [WSDL Wizard](https://github.com/PortSwigger/wsdl-wizard) | **push 2017-02-13** | Parado hace 9 años |

La conclusión práctica: **apóyate en `zeep` y SoapUI**, y trata las extensiones de Burp como una comodidad que puede fallar con cualquier WSDL moderno.

# El núcleo: zeep + Repeater

La combinación que más rinde no es una suite: es generar el cliente con `zeep` para **entender** el contrato, y mover los sobres a Burp para **manipularlos**.

```shell-session
$ python -m zeep https://target/servicio.svc?singleWsdl     # el inventario de operaciones
$ python -m zeep --no-verify --no-strict https://target/servicio.asmx?WSDL
```

Y desde Python, con las cabeceras de WS-Security incluidas —`zeep` las implementa de forma nativa, igual que WS-Addressing:

```python
from zeep import Client, Settings
from zeep.wsse.username import UsernameToken
from zeep.transports import Transport
import requests

s = requests.Session(); s.verify = False
cli = Client("https://target/servicio.svc?singleWsdl",
             wsse=UsernameToken("svc_integration", "S3cr3t!"),
             transport=Transport(session=s),
             settings=Settings(strict=False, raw_response=True))

print(cli.service.ExecuteCommand(cmd="id"))      # la llamada
print(cli.wsdl.dump())                           # el contrato entero
```

`raw_response=True` y `strict=False` son los dos ajustes que importan en un pentest: devuelven la respuesta **sin validar contra el esquema**, que es justo lo que necesitas cuando el servidor contesta algo que no debería.

Para capturar y modificar el tráfico de ese script, apúntalo a Burp con `s.proxies = {"http": "http://127.0.0.1:8080", "https": "http://127.0.0.1:8080"}`.

# Burp

- **Content Type Converter** — convierte el cuerpo entre JSON, XML y form. <mark style="background: #FF5582A6;">Es la vía a [[14 - Introducción a XXE|XXE]] en endpoints que "no usan XML"</mark>: reenvía una petición JSON como `text/xml` y mira si el servidor la parsea. Vigente y mantenida.
- **SAML Raider** — pensada para SAML, sirve igual para WS-Security: automatiza las ocho variantes de [[13 - Ataque de envoltura de firma XML (XSW)|XSW]], gestiona certificados y permite re-firmar con una clave propia. Si el mensaje SOAP va firmado, es la herramienta.
- **Wsdler** — parsea el WSDL y autogenera las peticiones SOAP (clic derecho → *Parse WSDL*). Cuando funciona, ahorra mucho tiempo; con WSDL complejos o con muchos `import` se atraganta. Parada desde 2018.
- **WSDL Wizard** — descubre WSDL en un host rastreando el tráfico. Sustituible por `ffuf` sobre la tabla de rutas de [[01 - WSDL - enumeración y descubrimiento]], que además es exhaustiva.

# SoapUI

Es lo mejor para **importar un WSDL** y obtener las peticiones por defecto de cada operación, con soporte nativo de WS-Security y WS-Addressing en su interfaz. En la práctica se usa para tres cosas: generar los sobres bien formados, probar combinaciones de cabeceras de seguridad, y exportar las peticiones para seguir en Burp. Su versión de pago (**ReadyAPI**) añade *security scans* —SQLi, XXE, inyección XPath, XML malformado, fuzzing— y es de las pocas suites comerciales que cubre SOAP de verdad.

# Cuando el stack no es HTTP ni texto

El caso de `netTcpBinding` y `net.pipe` de WCF, donde Burp no llega ([[06 - El SOAP vivo de 2026 - WCF, ASMX y la traducción a REST]]):

```shell-session
$ dotnet-svcutil "http://target/servicio.svc/mex" -o Cliente.cs
$ wsdl2java -uri https://target/servicio?wsdl -d src          # Apache CXF, para stacks Java
```

Generado el cliente, se instrumenta desde código: cambiar valores antes de serializar es lo mismo que editar el XML en Repeater, solo que en C# o en Java. Y para la deserialización, **`ysoserial.net`** genera las cadenas de *gadgets* de .NET y **`ysoserial`** las de Java.

# Fuzzing y escaneo

- **`ffuf`** para las rutas del contrato y para los nombres de operación ([[01 - WSDL - enumeración y descubrimiento]], [[03 - SOAP Action Spoofing]]).
- **Dorks**: `inurl:?wsdl`, `filetype:wsdl`, `inurl:.asmx`, `inurl:/axis2/services`. Los buscadores llevan años indexando contratos expuestos.
- **Shodan / Censys** para localizar servicios WCF y Axis publicados, incluidos los de puertos no estándar.
- **Nuclei** cubre lo que tiene firma: `/axis2-admin` con credenciales por defecto, WSDL expuestos, CVE del contenedor.

> [!info]+ Reparto por propósito
> **Descubrir** → `ffuf` sobre la tabla de rutas, dorks, Shodan. **Entender el contrato** → `zeep`, SoapUI, `?singleWsdl`. **Manipular** → Burp Repeater + Content Type Converter, SAML Raider si hay firma, un cliente generado si el binding es binario. **Explotar** → scripts con `zeep`, `ysoserial.net`/`ysoserial` para deserialización. **Escanear** → ReadyAPI y Nuclei, sabiendo que ninguno sustituye el trabajo manual sobre el WSDL.

Con esto se cierra **Web Services**. El puente natural es [[00 - Introducción a las API Attacks|API Attacks]] para el lado REST y [[14 - Introducción a XXE|XXE]] para el motor XML que hay debajo de todo esto.

## Fuentes

- Estado de los proyectos verificado vía API de GitHub el 2026-12-23 (fechas de último push y última release en la tabla)
- [zeep](https://docs.python-zeep.org/) — documentación de `wsse.username.UsernameToken`, `Settings(strict=…, raw_response=…)` y `Transport(session=…)`
- [SoapUI](https://www.soapui.org/docs/security-testing/overview-of-security-scans/) — catálogo de *security scans* de ReadyAPI
- Burp BApp Store — [Wsdler](https://portswigger.net/bappstore/594a49bb233748f2bc80a9eb18a2e08f) · [Content Type Converter](https://portswigger.net/bappstore/db57ecbe2cb7446292a94aa6181c9278) · [SAML Raider](https://portswigger.net/bappstore/c61cfa893bb14db4b01775554f7b802e)
- Microsoft — [dotnet-svcutil](https://learn.microsoft.com/dotnet/core/additional-tools/dotnet-svcutil-guide) · Apache CXF — [wsdl2java](https://cxf.apache.org/docs/wsdl-to-java.html)
