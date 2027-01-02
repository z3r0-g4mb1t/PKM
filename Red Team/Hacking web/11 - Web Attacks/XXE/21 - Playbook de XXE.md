---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - XXE
  - Tipo/Playbook
Descripción: "El procedimiento de XXE - inventariar dónde vive el XML antes de lanzar payloads, probar reflejo-error-OOB en ese orden y diagnosticar el callback que no llega"
Fecha de actualización: 2027-01-02
Nota previa: "[[20 - Herramientas para XXE]]"
Nota siguiente: ""
Area: "[[XXE.base|XXE]]"
---

El procedimiento de XXE de principio a fin. Las notas `14`–`20` explican cada técnica; aquí está el orden en que se prueban, qué significa cada respuesta y cuándo se suelta el endpoint.

> [!important]+ Las tres reglas
> **1 · Reflejo → error → OOB, en ese orden, y cada paso cuesta más que el anterior.** <mark style="background: #FF5582A6;">Montar la infraestructura fuera de banda antes de comprobar si la aplicación refleja una entidad interna es tirar una hora</mark>. Y la entidad **interna** va primero que la externa: son dos configuraciones distintas del parser, y distinguirlas es lo que evita diagnosticar mal el fallo.
>
> **2 · Buscar XXE hoy es un ejercicio de inventario, no de payloads.** Ya no lo encuentras probando el endpoint principal de una aplicación moderna: está en el componente antiguo, en el servicio SOAP interno, en el conversor de documentos y en la biblioteca de SSO que alguien configuró hace ocho años. Desde `libxml2 2.9` y `.NET 4.5.2` los defaults son seguros; lo que queda es el stack mal configurado.
>
> **3 · Toda la explotación avanzada deriva de una sola restricción del estándar.** La *well-formedness constraint* **PEs in Internal Subset** prohíbe componer entidades de parámetro dentro de una declaración del subconjunto interno. Por eso hay que alojar un DTD: no es una defensa del parser ni un capricho del payload, es la gramática de XML. Entenderlo permite escribir CDATA, error-based y OOB de memoria en vez de copiarlos.

```mermaid
flowchart TD
    INV["Inventario: ¿dónde vive el XML?<br/>Content-Type · SOAP · SAML · uploads · feeds"] --> INT["Entidad INTERNA<br/>&lt;!ENTITY x 'texto'&gt;"]
    INT --> R1{"¿Se refleja<br/>el valor?"}
    R1 -->|"Literal &x;"| NOENT["No hay resolución de entidades.<br/>¿Tu entrada cae dentro de un XML<br/>que construye el servidor?"]
    NOENT --> XI["XInclude: el único vector<br/>sin control del prólogo"]
    R1 -->|"Error de parseo"| ERRB["El DOCTYPE llega y algo lo rechaza:<br/>lee el mensaje → error-based"]
    R1 -->|"Nada"| OOB
    R1 -->|Sí| EXT["Entidad EXTERNA<br/>SYSTEM file:///etc/hostname"]

    EXT --> R2{"¿Llega el<br/>contenido?"}
    R2 -->|Sí| READ["Lectura confirmada.<br/>environ · cmdline · .env · id_rsa · cwd"]
    R2 -->|"Rompe el XML"| WRAP["php://filter si es PHP<br/>CDATA en cualquier stack"]
    R2 -->|No| ERRB
    ERRB --> OOB["OOB: canario primero,<br/>exfiltración después"]
    WRAP --> READ
    READ --> ESC["Escalar: SSRF a la red interna ·<br/>NetNTLM si es Windows ·<br/>CVE-2024-2961 si es PHP + glibc"]
    OOB --> NOCB{"¿Llega el<br/>callback?"}
    NOCB -->|No| DIAG["Diagnóstico en cinco pasos:<br/>¿llegó la petición del .dtd?"]
    NOCB -->|Sí| ESC
    XI --> ESC
```

# Señales

| Lo que ves | Lo que significa | Qué haces |
| - | - | - |
| `Inlane Freight` (el valor de tu entidad interna) | <mark style="background: #FF5582A6;">El parser procesa tu `DOCTYPE`</mark> | Pasa a la entidad externa: el camino está abierto |
| `&company;` literal en la respuesta | El valor se trata como texto: no hay resolución de entidades | Mira si tu entrada cae dentro de un XML que construye el servidor → XInclude |
| Entidad interna sí, externa no | Dos configuraciones distintas, y solo una está cerrada | **Sigue siendo reportable** (el parser procesa DTD del atacante), y te dice que el camino es el *billion laughs*, no la lectura |
| La petición es JSON y acepta `Content-Type: application/xml` | La mayoría de frameworks registran varios *body parsers* y eligen por la cabecera | <mark style="background: #FFB8EBA6;">La prueba que más XXE inesperados destapa</mark>, y cuesta una petición |
| Un parámetro inocuo devuelve error de parseo XML ante un `<` | Tu texto viaja a un parser aunque la petición sea JSON o formulario | Ahí no hay prólogo que tocar: XInclude |
| Listado de directorio al apuntar a `file:///var/www/html/` | **Es Java**: ni PHP ni .NET hacen esto | Explora a ciegas antes de pedir ficheros concretos. Y prueba `jar://` y `netdoc://` |
| Error de parseo al pedir `index.php` | El fichero contiene `<`, `>` o `&` y rompe la estructura | `php://filter` en PHP, `CDATA` en cualquier stack, o `parse="text"` con XInclude |
| Un error del parser que incluye la **ruta absoluta** del fichero | Regalo: información útil por sí sola | Úsala para construir las rutas de los payloads siguientes |
| El error se trunca a media lectura | Los mensajes tienen límite de longitud y **no avisan** | Lee por partes con desplazamiento, o pasa a OOB |
| Un fichero concreto falla y otros funcionan | Protección contra expansión recursiva, no cierre del XXE | <mark style="background: #8000E1A6;">No descartes la técnica: prueba otra ruta</mark> |
| Error de parseo genérico que no dice nada | Causa número uno: confundir `%` con `&` | `%entidad;` vive **entre corchetes**, `&entidad;` en el cuerpo |
| El SSRF «funciona» pero no ves nada | La respuesta del servicio interno no es XML válido y rompe el parseo | Úsalo como **oráculo ciego**: la diferencia entre conexión rechazada y aceptada convierte el XXE en escáner de puertos |
| Un `302` en la cadena del SSRF | No sigues redirecciones de forma controlada | Normalmente corta la cadena: apunta al destino final |
| El payload a `169.254.169.254` no devuelve nada | Una entidad externa solo emite un `GET` **sin cabeceras** | <mark style="background: #FF5582A6;">IMDSv2, GCP y Azure quedan fuera de alcance</mark>. El valor del SSRF por XXE es la red interna, no los metadatos |
| Respuesta `406 Not Acceptable` del endpoint interno | Exige una cabecera `Accept` | XInclude reenvía `accept` y `accept-language`: el único caso en que da más que una entidad |
| `CERRADO` (tu `xi:fallback`) en la respuesta | El recurso no se pudo obtener | <mark style="background: #FFB86CA6;">Oráculo binario limpio</mark>, sin depender de tiempos ni de errores. Escáner de puertos interno |
| Dos `xi:fallback` en un `xi:include` | **Error fatal** de la spec: se rechaza el documento entero | El error no menciona el `fallback`, así que es el fallo más caro de diagnosticar al generar payloads en bucle |
| `xpointer` junto a `parse="text"` | **Error fatal**: son incompatibles | Elige: `parse="text"` para leer cualquier fichero, `parse="xml"`+`xpointer` para un nodo de un XML |
| XInclude ignorado sin error | El procesador no es *XInclude-aware* | Prueba de coste bajísimo y resultado binario. Fin de ese vector |
| `disallow-doctype-decl` a `true` pero `XIncludeAware` a `true` | <mark style="background: #8000E1A6;">Sigue siendo explotable</mark>: puerta del prólogo cerrada, puerta del cuerpo abierta | Mención **aparte** en el informe: el equipo cree razonablemente que aplicó el hardening de XXE |
| `SAMLResponse` en el `POST` del ACS | XML en base64, y a veces además DEFLATE | El WAF ve una cadena opaca: el vector más silencioso que existe |
| Un `AuthnRequest` sin firmar | La otra mitad de la superficie, y la que se olvida | El objetivo es el parser del **IdP**, que da servicio a decenas de aplicaciones |
| Resolución DNS desde la infraestructura del SP o del IdP | Un documento **no autenticado** alcanza un parser con recursos externos | Hallazgo reportable aunque no leas un byte |
| Llegó la petición del `.dtd` a tu log | <mark style="background: #FF5582A6;">El XXE existe: solo falta ajustar el payload</mark> | Es el diagnóstico que más tiempo ahorra de todo el tema |
| **No** llegó la petición del `.dtd` | El parser no resuelve DTD externos | El camino está cerrado: el esfuerzo rinde más en otro endpoint |
| Llega la consulta DNS pero no la petición HTTP | Egress HTTP filtrado, DNS no | Mueve el dato al subdominio y codifica en **base32** |
| El callback llega horas después | Procesamiento asíncrono: cola o cron | <mark style="background: #FFB8EBA6;">Deja el listener corriendo y revísalo al día siguiente</mark>. Es lo que más hallazgos hace perder |
| Cero callback con `oast.pro` / `oast.fun` | Dominios públicos conocidos, en más listas negras de las que parece | Antes de concluir que no hay bug, repite con dominio propio |
| `External entity loading disabled` en el log de aplicación | El parser endurecido **registra** el intento | Para el defensor es detección gratis; para ti, que un intento fallido queda escrito igual |
| El SVG subido se rasteriza a PNG | El texto incluido puede acabar **dibujado en la imagen** | Exfiltración visual sin salida de red: de lo más reportado en subidas de avatar |
| `.odt`/`.ods`/`.odp` rechazado tras recomprimir | El `mimetype` debe ir **primero y sin comprimir** | `zip -X -0` para el mimetype, luego el resto. En OOXML esto no pasa |

> [!danger]+ Control
> - **El *billion laughs* es una denegación de servicio.** No se lanza: se reporta la configuración que lo permitiría. Y hoy casi no funciona —los parsers limitan profundidad y expansión por defecto—, así que el riesgo de tumbar algo supera con creces lo que demuestra.
> - **El canario antes que la exfiltración.** Confirmar con una entidad apuntando a tu dominio, y solo después pedir ficheros. El canario prueba el hallazgo sin sacar un solo byte de datos del cliente.
> - **Lo que se exfiltra por OOB viaja por la red y queda en logs de terceros.** Con un dominio público de Collaborator o interactsh, el contenido del fichero pasa por infraestructura ajena. Para datos sensibles, servidor propio; y `/etc/hostname` o `/etc/hosts` como canario en vez de `/etc/shadow`.
> - **`/proc/self/environ` suele contener credenciales de producción.** Se cita lo justo para probar el hallazgo —el nombre de la variable, no su valor entero— y no se conserva el volcado más de lo necesario.
> - **El robo de NetNTLM captura un hash de una cuenta real.** Se crackea en el entorno del engagement, no se relaya sin autorización explícita, y el hash se destruye al cierre.
> - **El `.docx` malicioso acaba en el buzón o el gestor documental de alguien.** En una función de «subir CV» o «adjuntar factura», el fichero queda almacenado: nómbralo de forma identificable y anótalo en artefactos para poder pedir su borrado.
> - **La lectura de ficheros del cliente es acceso a datos, no una prueba técnica neutra.** Vale la misma regla que en cualquier engagement: el listado prueba el acceso, el contenido convierte al pentester en custodio.

# 0 · Inventario: dónde vive el XML

Antes de ningún payload, la pregunta es si hay un parser detrás — y la respuesta casi nunca está anunciada:

| Superficie | Por qué |
| - | - |
| `Content-Type: application/xml`, `text/xml`, `application/soap+xml` | Objetivo directo |
| **Un endpoint JSON al que le cambias el `Content-Type`** | Muchas APIs aceptan los dos y solo documentan uno |
| `.docx`, `.xlsx`, `.pptx`, `.odt` | Son ZIP con XML dentro |
| `.svg` y cualquier función que acepte imágenes | Un SVG **es** XML |
| `.xml`, `.xsd`, `.xsl`, `.rss`, `.gpx`, `.kml`, `.plist` | Todos XML |
| Login federado (SAML) | La aserción es XML firmado, y se parsea antes de validar |
| SOAP / WSDL, XML-RPC, sitemaps, feeds | XML por diseño, y es donde viven los stacks viejos |
| Importación de datos y feeds de configuración | A menudo aceptan XML sin anunciarlo |

Y el estado del parser por stack, que decide cuánto esfuerzo merece el endpoint:

| Stack | Por defecto |
| - | - |
| **Java** | <mark style="background: #FF5582A6;">El más vulnerable</mark>: `DocumentBuilderFactory`, `SAXParser` y `XMLReader` vienen inseguros salvo hardening explícito. Además lista directorios y acepta `jar://` y `netdoc://` |
| **PHP** | Desde `libxml2 2.9`, entidades externas desactivadas. Necesita un `libxml_disable_entity_loader(false)` o una versión vieja |
| **.NET** | Seguro desde 4.5.2; vulnerable antes, o con un `XmlResolver` puesto a mano |
| **Python** | `xml.etree` no resuelve externas; `lxml` sí si se le pide. `defusedxml` existe para el resto |

# 1 · Confirmar, en dos pasos que no se saltan

**Entidad interna primero.** No toca el disco ni la red: es limpia, silenciosa y concluyente, y separa «mi `DOCTYPE` llega» de «el parser resuelve recursos externos», que son dos cosas distintas.

**Entidad externa después**, y contra un fichero que exista seguro y no rompa el XML —`/etc/hostname`, `/etc/hosts`—. `/etc/passwd` es el canario, no el objetivo.

Los ficheros que de verdad pagan, por orden de retorno:

| Objetivo | Qué da |
| - | - |
| `/proc/self/environ` | <mark style="background: #FFB8EBA6;">El más infravalorado</mark>: en contenedor, la configuración entera viene por variables de entorno. Un fichero da lo que buscarías en diez |
| `/proc/self/cmdline` | La línea de comandos con rutas y flags reveladores |
| `/proc/self/cwd/<fichero>` | Resuelve no saber dónde está desplegada la aplicación |
| `.env`, `config.php`, `settings.py` | Secretos de la aplicación |
| `~/.ssh/id_rsa`, `/root/.ssh/id_rsa` | El camino más fiable de XXE a ejecución |
| `~/.aws/credentials`, `~/.kube/config` | Credenciales de nube o de clúster |

# 2 · Cuando el básico no basta

Las cuatro salidas, por orden de coste:

| Situación | Técnica |
| - | - |
| Hay reflejo y el fichero es texto limpio | Entidad externa directa |
| Hay reflejo, el fichero rompe el XML, stack PHP | `php://filter` con base64 |
| Hay reflejo, el fichero rompe el XML, cualquier stack | **CDATA** — devuelve el fuente en claro, sin decodificar |
| No hay reflejo pero sí errores visibles | **Error-based**, el menos fiable: trunca sin avisar |
| Ni reflejo ni errores | **OOB** |
| No controlas el prólogo | **XInclude** con `parse="text"` |

Y una pieza de contexto que se olvida: el CDATA devuelve el fuente **en claro**, no en base64. Cuando revisas veinte ficheros buscando secretos, cada decodificación manual es fricción que hace que dejes de mirar.

Para el caso de **no controlar el prólogo** —tu parámetro aterriza dentro de un XML que construye el servidor para hablar con un SOAP interno—, `XInclude` es el único vector, y `parse="text"` es el detalle que decide si funciona: sin él intenta parsear el fichero como XML y falla. Con él, cualquier fichero vale, lo que además esquiva de golpe el problema de los caracteres que rompen el XML y hace innecesarios el `php://filter` y el `CDATA`.

# 3 · Escalar: la jerarquía real de impacto

Casi todo el valor está en los dos primeros:

1. **Lectura de ficheros y código fuente.** Convierte la caja negra en whitebox parcial, y el código revela las otras vías de RCE.
2. **SSRF a la red interna.** Un `GET` sin cabeceras basta para paneles de administración, Elasticsearch, Redis sobre HTTP y servicios internos sin autenticación. Lo que **no** alcanza son los metadatos modernos.
3. **Robo de hash NetNTLM** con una ruta UNC, si el backend es Windows. Convierte un XXE en pie de entrada al dominio.
4. **`php://filter` + `CVE-2024-2961`**, la ruta más realista hoy de lectura arbitraria a ejecución en PHP: una escritura fuera de límites en `iconv()` de glibc ≤ 2.39 al convertir a `ISO-2022-CN-EXT`. <mark style="background: #FFB86CA6;">Eleva el hallazgo de `High` por lectura a candidato a `Critical` por RCE</mark> — pero la cadena de filtros es enorme y a través de un atributo de entidad el límite de tamaño de la petición suele ser el que manda. Lee y documenta la versión de glibc: decide si el escalado es real o teórico.
5. **RCE directo por `expect://`**: requiere el módulo instalado **y habilitado**, algo raro en PHP moderno.
6. **DoS**: reliquia.

# 4 · OOB: el canario, luego el dato

El montaje correcto pone el dato en el **subdominio**, no en la query string. Eso es deliberado: el mismo payload funciona por HTTP y, si el HTTP saliente está bloqueado, el servidor sigue resolviendo el nombre y el dato llega por DNS. Un payload, dos canales.

Codificar en **base32, no base64**: el alfabeto base64 (`+`, `/`, `=`) no es válido en una etiqueta DNS, y el DNS es *case-insensitive*, lo que destruiría la distinción de mayúsculas. Y el DNS tiene tope de 63 caracteres por etiqueta y 253 por nombre, así que para ficheros grandes hay que fragmentar — razón por la que el HTTP es el canal preferido cuando funciona.

Cuando no llega el callback, el diagnóstico va de lo barato a lo caro: ¿llegó la petición del `.dtd`? → ¿llegó el DTD pero no el dato? → ¿sale el DNS y no el HTTP? → ¿el dato rompe la URL? → ¿es asíncrono?

**Sin salida a internet**, queda la técnica que más rinde y menos se conoce: **reutilizar DTDs locales**. Se carga un DTD que ya existe en el sistema —`/usr/share/xml/fontconfig/fonts.dtd`, `/usr/share/xml/svg/svg11.dtd`, `/usr/share/yelp/dtd/docbookx.dtd`—, se redefine una de sus entidades de parámetro para incluir el payload, y se provoca un error que filtra el fichero. Error-based sin necesidad de alojar nada.

## Evasión

| Técnica | Qué evade |
| - | - |
| **Doble codificación UTF-16** (`iconv -f UTF-8 -t UTF-16BE`) | Los parsers **deben** soportar varias codificaciones y cambian a la declarada **antes** de validar; el WAF solo inspecciona ASCII/UTF-8 |
| Entregar el payload **dentro de un fichero** | SVG como avatar, `[Content_Types].xml` de un `.docx`: el WAF no inspecciona dentro del ZIP |
| SAML | El payload viaja en base64, y en el binding de redirección además comprimido |
| HTML-encodear la declaración de la entidad | Filtros de palabra clave (`SYSTEM`, `ENTITY`) |
| Variar esquema y ubicación del DTD | `file://` vs `netdoc://` vs `jar://`; interno vs externo |

El punto de inyección preferente en OOXML es `[Content_Types].xml` por una razón concreta: <mark style="background: #8000E1A6;">es el primer fichero que lee cualquier procesador para saber qué contiene el paquete, así que se parsea **antes** de validar el contenido</mark>. `word/document.xml` solo se parsea si el paquete ya se consideró válido.

## Límites de alcance

- Una entidad externa emite un `GET` sin cabeceras, no sigue redirecciones de forma controlada, y la respuesta tiene que ser XML válido para reflejarse. Cuatro limitaciones que descartan la mitad de los objetivos antes de probarlos.
- XInclude añade exactamente **dos** cabeceras (`accept`, `accept-language`), no cabeceras arbitrarias: los servicios de metadatos siguen fuera.
- Del esquema `xpointer()` —el que permite XPath— el soporte es **opcional**: un payload con XPath puede fallar por no estar implementado, no por estar protegido.
- `oxml_xxe` y `docem` llevan años sin mantenimiento. El método manual son cuatro comandos y funciona con cualquier formato y versión.

# Criterio de abandono

1. **La entidad interna se devuelve literal y tu entrada no cae dentro de un XML del servidor.** No hay resolución de entidades ni vector XInclude: no hay XXE en ese endpoint. Se documenta que se probó.
2. **No llega la petición del `.dtd` a tu servidor.** El parser no resuelve DTD externos, que es la puerta de todo lo avanzado. Queda la entidad interna —reportable por sí sola— y nada más.
3. **El DTD se descarga pero `file://` está bloqueado.** Prueba una ruta que exista seguro para descartar el «fichero inexistente»; si sigue sin llegar, el esquema está capado y el vector es SSRF, no lectura.
4. **El procesador ignora `XInclude` sin error y no controlas el prólogo.** Prueba binaria agotada: ese parámetro no llega a un procesador *XInclude-aware*.
5. **Error-based que trunca y OOB sin salida ni DTD local reutilizable.** Hay XXE y no hay canal. Se reporta con lo conseguido —la confirmación del parser— y se dice explícitamente qué quedó sin probar.
6. **El payload no cabe.** Pasa con la cadena de filtros de `CVE-2024-2961` a través de un atributo de entidad: se reporta la lectura arbitraria con la nota de que el escalado a RCE es plausible pero no demostrado en este vector.
7. **Sin callback y ya probaste con dominio propio.** Descartada la lista negra del dominio público, y descartada la asincronía tras dejar el listener un día, el camino está cerrado.
8. **El parser está bien endurecido** —DTD deshabilitado, entidades externas y de parámetro a `false`, `XIncludeAware` a `false`, errores ocultos en producción—. Es el caso en que el control **funciona**: dilo en el informe, y aprovecha para comprobar que el hardening cubre también la biblioteca de SAML y los procesadores de documentos, que instancian sus propios parsers con los valores por defecto.

> [!info]+ El sub-tema completo
> **Base** · [[14 - Introducción a XXE]] · [[15 - Divulgación de archivos locales]] · [[16 - XXE a RCE, SSRF y DoS]]
> **Avanzado** · [[17 - Divulgación avanzada de archivos]] · [[18 - Exfiltración de datos ciega (OOB)]] · [[18b - XInclude y XXE sin control del DOCTYPE]] · [[18c - XXE en SAML y SSO federado]]
> **Cierre** · [[19 - Detección, evasión y prevención de XXE]] · [[20 - Herramientas para XXE]]
> **Transversales** · [[08 - Archivos comprimidos y documentos - ZIP Slip, symlinks y XXE en OOXML|El contenedor como superficie]] · [[11 - Introducción a SAML|SAML]] · [[12 - Ataque de exclusión de firma SAML|Exclusión y envoltura de firma]] · [[01 - Local File Inclusion (LFI)|LFI]] · [[00 - Introducción a los ataques server-side|SSRF]] · [[09 - Exfiltración Out-of-Band por DNS|Canal DNS]]
