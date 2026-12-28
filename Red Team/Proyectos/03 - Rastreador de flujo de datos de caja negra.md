---
tags:
  - Proyectos
  - Go
  - Web/Red-Team
  - Modern-Exploitation
  - Tipo/Proyecto
Descripción: "Siembra marcadores únicos en cada entrada y los busca por toda la superficie de salida —informes, correos, exports, otras cuentas— para cazar el second-order"
Fecha de actualización: 2026-12-28
Nota previa: "[[02 - Espejo de huella del atacante]]"
Nota siguiente: "[[04 - Planificador de spraying con modelo de bloqueo]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 3
Esfuerzo: 3-4 semanas
Lenguaje: Go
---

**Nombre propuesto**: `dyetrace`

Un escáner web clásico funciona con un bucle cerrado: manda un payload, mira la respuesta, decide. Ese bucle es <mark style="background: #FFB86CA6;">estructuralmente incapaz de ver un fallo de segundo orden</mark>, porque la entrada y la salida ocurren en peticiones distintas, a veces en interfaces distintas y a veces con días de diferencia. El dato entra por el formulario de perfil, se guarda, y sale semanas después en el PDF de facturación que genera un servicio interno con otro motor de plantillas y otros privilegios.

Ahí es donde viven los hallazgos que valen dinero en bug bounty, y donde ningún automatismo te ayuda hoy.

# El problema que resuelve

El pentester acaba haciendo esto a mano: escribe `test123` en cada campo y luego navega la aplicación buscando dónde reaparece. Funciona a pequeña escala y se rompe en cuanto la aplicación tiene cincuenta campos y seis canales de salida. Y sobre todo, <mark style="background: #ADCCFFA6;">se rompe porque `test123` no es único: cuando lo encuentras, no sabes de qué campo vino</mark>.

La idea es sustituir esa exploración manual por trazadores: cada campo recibe un marcador irrepetible, y lo que se automatiza no es la inyección sino la **búsqueda del marcador por toda la superficie de salida**.

# Alcance del proyecto

Tres fases desacopladas, que es lo que permite que la tercera corra durante días.

**Siembra.** Recorre la aplicación y escribe en cada punto de entrada un marcador con estructura propia, del estilo `DY7A3F9K` — corto, alfanumérico, sin caracteres que disparen validación o codificación. La estructura importa más que la aleatoriedad: el marcador debe sobrevivir a HTML-encoding, a URL-encoding, a un `strip_tags`, a una normalización a mayúsculas y a un truncado por longitud. Un mapa local asocia cada marcador con su origen: URL, método, parámetro, cuenta usada y momento.

**Cosecha.** Rastrea la superficie de salida buscando marcadores. Y aquí está el valor real del proyecto: la superficie no es solo el HTML de respuesta.

| Canal de salida | Por qué importa |
| --- | --- |
| Respuestas HTML y JSON | El caso base, ya cubierto por los DAST |
| Documentos generados | Facturas y reportes en PDF, XLSX o DOCX. Motor de plantillas distinto → superficie de `SSTI` distinta |
| Correo saliente | Notificaciones y confirmaciones; el marcador viaja a un buzón que controlas |
| Exportaciones a CSV | Superficie clásica de `CSV injection` que casi nadie prueba |
| Vista de otro usuario | Un marcador sembrado por la cuenta A que aparece en la sesión de B es un `IDOR` o una fuga entre inquilinos |
| Panel de administración | Donde acaba el `XSS` que se dispara sobre el que más privilegios tiene |
| Logs y trazas accesibles | Interfaces de observabilidad expuestas donde el dato aparece sin escapar |
| **Salida generada por un LLM** | El canal nuevo de 2026: resúmenes automáticos de tickets, descripciones generadas, respuestas de un asistente. Un marcador que reaparece ahí es a la vez un flujo de datos **y** una superficie de inyección indirecta |

**Escalado.** Cuando un marcador reaparece, se sabe exactamente qué campo alimenta qué sumidero, y solo entonces se prueba el payload que corresponde a ese contexto. <mark style="background: #8000E1A6;">Se invierte el orden habitual: primero se descubre el flujo, después se ataca el sumidero</mark> — que es como razona un humano y no como funciona un escáner.

# Funcionalidades principales

- **Alfabeto de marcadores resistente a transformaciones**, con variantes que sobreviven a `urlencode`, entidades HTML, truncado por longitud y cambio de caja. Si un campo trunca a 8 caracteres, el marcador tiene que seguir siendo identificable.
- **Correlación multi-identidad**: siembra con la cuenta A y cosecha con la B y con la de administración. Es lo que convierte el rastreo en detección de `IDOR` de segundo orden y de fugas entre inquilinos.
- **Cosecha diferida y reanudable**: el estado vive en disco, y una pasada de cosecha semanas después contra la misma base de marcadores es una operación normal, no un caso raro.
- **Receptor de correo integrado**, un `SMTP` mínimo que acepta cualquier destinatario y busca marcadores en el cuerpo, en el asunto y en los adjuntos.
- **Extracción de texto de documentos** para buscar dentro de PDF, XLSX y DOCX generados.
- **Grafo de flujo** como salida principal: `entrada → sumidero`, con el contexto de cada sumidero (¿HTML? ¿atributo? ¿plantilla? ¿celda de hoja de cálculo? ¿prompt de un modelo?), que es lo que dicta el payload de la fase tres.

# Funcionalidades secundarias

- **Siembra en dos tandas separadas por un día**, para detectar trabajos nocturnos que purgan datos de prueba. Si la segunda tanda sobrevive y la primera no, el hallazgo es que hay limpieza asíncrona — y eso cambia la estrategia de cosecha.
- **Modo limpieza**: revertir lo reversible y **listar lo que no**, que es tan importante como lo primero. Un informe que entrega la lista exacta de registros plantados es lo que distingue a un profesional.
- **Clasificador de contexto del sumidero**: no solo «aquí reaparece» sino «reaparece dentro de un atributo HTML sin comillas», que es lo que determina el payload. Sin esto, la fase tres vuelve a ser manual.
- **Detección de normalización**: comparar el marcador sembrado con el recuperado para inferir qué transformaciones aplicó la aplicación por el camino — mayúsculas, truncado, escape, entidades. Esa tabla de transformaciones **es** el mapa de la sanitización del objetivo, y vale por sí sola.
- **Export a formato de hallazgo**: cada flujo confirmado sale como una entrada reproducible con la petición de siembra y la de cosecha, listo para el informe o para el reporte de bug bounty.

# Casos de uso y actores

**Actores:**

- **Bug hunter sobre una aplicación grande**, el caso canónico: cincuenta campos, seis canales de salida y ninguna forma de cubrirlos a mano.
- **Pentester de aplicación con varias cuentas de prueba**, que es quien puede usar la correlación multi-identidad para cazar `IDOR` de segundo orden.
- **Auditor de multi-tenancy**, donde la pregunta es si el dato de un inquilino puede aparecer en la vista de otro — y donde el marcador es la única prueba limpia.
- **Equipo de AppSec** (uso defensivo): mapear el flujo real de los datos de usuario por su propia aplicación, que suele sorprender al equipo que la escribió.

**Casos de uso:**

- Descubrir que el campo `nombre_empresa` del perfil acaba sin escapar en el PDF de factura que genera otro servicio.
- Confirmar una fuga entre inquilinos con una prueba irrefutable: el marcador de A visible en la sesión de B, con la petición de siembra registrada.
- Mapear qué sanitiza la aplicación y qué no, a partir de la tabla de transformaciones observadas, antes de gastar un solo payload.
- Detectar que un dato de usuario alimenta el prompt de un resumen generado por un modelo, que es a la vez un flujo no documentado y la puerta a una inyección indirecta.

# Qué existe ya y dónde se queda corto

El antecedente académico serio es **Black Widow** (Chalmers, 2021), que introduce exactamente esta idea: inyectar un *taint token* después de fuzzear el parámetro y rastrear su aparición para modelar el flujo entre peticiones. Es un buen artículo y una prueba de concepto, no una herramienta operativa: se limita al HTML y no contempla canales fuera de la respuesta.

En el lado comercial, las **colaboraciones fuera de banda** (el `Collaborator` de Burp y equivalentes) cubren un problema hermano pero distinto: detectan la interacción *de red* que provoca un payload, no el **viaje del dato** por dentro de la aplicación. Y los DAST de mercado siguen puntuando mal en detección de inyección almacenada, algo que la literatura lleva quince años midiendo sin que cambie mucho.

<mark style="background: #FFB8EBA6;">El hueco es la cosecha multicanal</mark>: nadie busca el marcador en el PDF, en el correo, en el CSV y en la sesión de otra cuenta, que es donde está el hallazgo que paga.

# Lo que la defensa de 2026 te va a romper

- **La fase de siembra tiene el perfil exacto de un bot.** Rellenar cincuenta campos de una aplicación desde una sesión, en orden, con valores de la misma forma, es el patrón que el bot management puntúa primero. <mark style="background: #FF5582A6;">Si la siembra se corta a la mitad, el grafo de flujo resultante miente por omisión</mark> y no hay forma de saberlo: los campos que no se sembraron se parecen a los que no tienen sumidero. La contramedida es de diseño: la siembra lleva cadencia y jitter, y **registra qué campos no consiguió sembrar** como estado explícito, no como ausencia.
- **El correo saliente es un riesgo para el cliente, no solo para ti.** Provocar que la aplicación del cliente mande decenas de correos a un dominio que controlas tiene dos consecuencias reales en 2026: su reputación de dominio puede resentirse, y su propio DMARC en modo `reject` puede hacer que los mensajes no lleguen nunca —con lo cual el canal parece vacío cuando en realidad está funcionando—. Antes de concluir que el correo no lleva el marcador hay que verificar que el correo **sale y llega**.
- **Tu receptor SMTP es infraestructura expuesta.** Un servidor que acepta cualquier destinatario para poder cosechar es, para el resto de internet, un candidato a relay. Tiene que escuchar solo lo que necesita, no reenviar nada, y estar documentado como infraestructura del pentester.
- **El marcador no sobrevive a un LLM.** El canal nuevo trae un problema nuevo: un resumen generado por un modelo **parafrasea**, y un marcador alfanumérico de ocho caracteres desaparece o se altera. <mark style="background: #8000E1A6;">Para el canal de salida generada por IA hace falta un marcador distinto</mark>: una entidad improbable pero lingüísticamente estable —un nombre propio inventado, una cifra con formato inusual— que el modelo tienda a copiar literalmente porque no sabe parafrasearla. Es una línea de diseño abierta y es, probablemente, la parte más original del proyecto.
- **La privacidad del dato plantado.** Sembrar en una aplicación con usuarios reales deja registros en la base de datos del cliente que luego entran en su ciclo de vida de datos personales. No es solo ruido de imagen: es trabajo de borrado que alguien tendrá que hacer. El modo limpieza y la lista de lo irreversible dejan de ser cortesía.

# Por qué Go

El proyecto es, en su núcleo, **tres servidores y un rastreador concurrente** que tienen que vivir días: el receptor SMTP escuchando, el canal HTTP de cosecha, y el rastreador recorriendo la superficie de salida con decenas de peticiones en vuelo y un presupuesto de ruido. Go hace eso con una goroutine por canal y un `errgroup` con límite, y lo empaqueta en un binario que se deja corriendo en un VPS propio durante la semana que dura la cosecha diferida.

Además el ecosistema encaja: el crawler del que conviene consumir la superficie (`katana`) es Go, el receptor SMTP tiene librería madura en Go, y los formatos OOXML —DOCX, XLSX— son ZIP con XML dentro, es decir, `archive/zip` y `encoding/xml` de la biblioteca estándar. La parte que en Python sería `pip install` aquí es stdlib.

# Arquitectura

Las tres fases **no comparten proceso**, y ese es el requisito que gobierna el diseño: la cosecha tiene que poder arrancar siete días después de la siembra, en otra máquina, contra el mismo estado. Lo que las une es el almacén de marcadores, que es la única pieza con estado.

```mermaid
flowchart TB
  subgraph F1["Fase 1 · Siembra"]
    CR["Superficie de entrada<br/>katana · OpenAPI · request.txt"]
    GEN["Generador de marcadores<br/>base32 + dígito de control"]
    SOW["Sembrador<br/>cadencia + jitter"]
    CR --> SOW
    GEN --> SOW
  end
  SOW --> ST
  ST[("Almacén de marcadores<br/>marcador → origen, cuenta, instante")]
  subgraph F2["Fase 2 · Cosecha · días después"]
    H1["HTTP / JSON"]
    H2["Documentos<br/>PDF · XLSX · DOCX"]
    H3["SMTP propio<br/>cuerpo · asunto · adjuntos"]
    H4["CSV export"]
    H5["Sesión de otra cuenta"]
    H6["Salida de LLM<br/>marcador lingüístico"]
  end
  ST --> F2
  F2 --> MATCH
  subgraph nucleo["Núcleo puro · sin red"]
    MATCH["Emparejador<br/>exacto · normalizado · difuso"]
    TRANS["Inferencia de transformaciones<br/>caja · truncado · escape · entidades"]
    CTX["Clasificador de contexto<br/>HTML · atributo · plantilla · celda · prompt"]
    MATCH --> TRANS --> CTX
  end
  CTX --> G["Grafo de flujo<br/>entrada → sumidero + contexto"]
  G --> OUT["DOT · JSON · hallazgos reproducibles"]
  G -.dicta el payload.-> F3["Fase 3 · Escalado<br/>trabajo del operador"]
```

El emparejador es el único punto delicado y tiene tres niveles por orden de confianza: **exacto** (el marcador tal cual), **normalizado** (tras deshacer las transformaciones conocidas) y **difuso** (el marcador partido o con caracteres intercalados). El dígito de control del marcador es lo que permite que el nivel difuso no genere basura: una coincidencia parcial que no valida el control se descarta.

# Stack de implementación (Go)

| Capa | Elección | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Marcadores | Base32 de 8 caracteres con dígito de control | Base32 es **alfanumérico y estable ante mayúsculas**, que es justo la transformación que mata a un marcador en base64; 8 caracteres sobreviven al truncado típico; el dígito de control hace verificable la coincidencia parcial | UUID — demasiado largo, lleva guiones que se escapan y no sobrevive a un truncado. Base64 — `+`, `/`, `=` disparan codificación y la caja importa |
| Superficie de entrada | Consumir la salida de `projectdiscovery/katana` | El rastreo es un problema resuelto y mantenido; reimplementarlo es un proyecto entero que no es este | Crawler propio — la sección «fuera de alcance» existe por esto |
| Receptor SMTP | `github.com/emersion/go-smtp` + `go-message` para MIME | Servidor SMTP mínimo que acepta cualquier destinatario y parsea cuerpo y adjuntos; el MIME a mano es un pozo | `net/smtp` — es **cliente**, no servidor |
| OOXML (DOCX, XLSX) | `archive/zip` + `encoding/xml` (stdlib) | Un `.docx` es un ZIP con XML dentro: extraer el texto de `word/document.xml` es stdlib y cero dependencias | Librería de ofimática completa — trae un modelo de documento entero para buscar una cadena |
| PDF | `pdfcpu` para la extracción de texto | Mantenido y puro-Go; la extracción no necesita renderizar | Llamar a `pdftotext` — dependencia externa en el host, rompe el binario único |
| Almacén | `modernc.org/sqlite` | La cosecha diferida consulta por marcador y por origen; es SQL con índices, y puro-Go mantiene el binario único | `mattn/go-sqlite3` — cgo. Fichero JSON — se corrompe a medias con una cosecha interrumpida |
| Emparejado difuso | Distancia de edición propia sobre el alfabeto del marcador | El alfabeto es de 32 símbolos y la longitud fija: una comparación específica es más precisa y más rápida que una librería genérica | Expresión regular laxa — genera falsos emparejamientos y el grafo miente |
| Grafo y salida | `gonum.org/v1/gonum/graph` + `graph/encoding/dot` | El grafo entra directo en el informe como figura, y DOT lo renderiza cualquiera | Dibujarlo a mano en el informe — no se actualiza y no escala |
| Ritmo de siembra | `golang.org/x/time/rate` + jitter | La siembra es la fase detectable; la cadencia es parámetro de primera clase | Rellenar todo lo rápido que se pueda — es el patrón que dispara el bot management |
| CLI | `spf13/cobra` | `sow`, `harvest`, `graph`, `clean`, `serve-smtp` | Flags a mano |

# Plan de implementación por fases

1. **Marcadores y almacén (días 1-4).** El alfabeto con dígito de control, el modelo de estado y el emparejador en sus tres niveles, probado sobre un corpus sintético de marcadores transformados (urlencode, entidades, mayúsculas, truncado, partidos). Sin red.
2. **Siembra sobre una superficie dada (días 5-9).** Consumo de la salida de `katana`, escritura en cada punto de entrada con cadencia y jitter, y el registro explícito de **qué no se pudo sembrar**.
3. **Cosecha HTTP y multi-identidad (días 10-14).** El canal base y el que da los hallazgos caros: siembra con A, cosecha con B y con la cuenta de administración.
4. **Canales no-HTTP (días 15-21).** Receptor SMTP, extracción de PDF y OOXML, exportaciones CSV. Es la fase que convierte el proyecto en lo que ninguna herramienta hace.
5. **Grafo, contexto, limpieza y canal LLM (días 22+).** Clasificador de contexto del sumidero, tabla de transformaciones inferidas, modo limpieza con su lista de irreversibles, y el marcador lingüístico para salidas generadas por modelo.

# Cosas a tener en cuenta

> [!warning]+ Sembrar marcadores es escribir en la aplicación del cliente
> Esto no es una prueba pasiva: deja registros, correos enviados a direcciones que controlas y basura en la base de datos del cliente. <mark style="background: #FF5582A6;">Tiene que estar autorizado explícitamente en las reglas de compromiso</mark>, y la herramienta debe llevar un modo de limpieza que revierta lo que pueda revertirse y liste lo que no. Enviar correo desde la infraestructura del cliente hacia fuera puede además afectar a su reputación de dominio.

- **La colisión de marcadores destruye el resultado.** Si dos campos comparten marcador, el grafo miente. Con longitud suficiente el riesgo es despreciable, pero conviene verificar unicidad contra el mapa antes de sembrar, no confiar solo en el generador.
- **El marcador puede no sobrevivir intacto.** Aparecerá partido, con caracteres intercalados o normalizado. La cosecha necesita búsqueda difusa además de exacta, y ahí es donde la mayoría de implementaciones ingenuas fallan en silencio.
- **La aplicación puede tener limpieza asíncrona.** Un trabajo nocturno que purga datos de prueba borra tus marcadores antes de la cosecha. Merece la pena sembrar en dos tandas separadas por un día para detectarlo.
- **Ojo con el ruido en producción.** Marcadores en campos visibles para usuarios reales son un incidente de imagen para el cliente. En entornos con usuarios reales, restringir la siembra a campos no públicos y decirlo en el informe.
- **La ausencia de marcador no es ausencia de flujo.** Es el error de razonamiento que más falsos negativos produce: el dato puede haber llegado al sumidero transformado más allá de lo que el emparejador reconoce, o el canal puede no haberse cosechado aún. El grafo tiene que distinguir «sin sumidero conocido» de «no cosechado», y nunca presentar lo segundo como lo primero.

# Dónde se tuerce

- **Se escribe el crawler.** Es la rama fácil y se come el proyecto entero: rastrear bien una SPA moderna es más trabajo que las tres fases juntas. Consumir `katana` y seguir.
- **La fase 4 nunca llega.** Las fases 1-3 son infraestructura y producen un rastreador de HTML que ya hacía Black Widow en 2021. <mark style="background: #FFB8EBA6;">Todo el valor diferencial está en los canales no-HTTP</mark>, y el patrón de fracaso es pulir el emparejador hasta que se acaba el tiempo. El correo y el PDF se empiezan con la fase 3 a medias.
- **Se automatiza la fase 3.** La tentación de rematar con un motor de explotación convierte el proyecto en un DAST mediocre. Termina en el grafo con el contexto; el payload lo elige el operador.
- **Se olvida la limpieza.** Es la parte que no da demo y la que decide si el cliente te vuelve a llamar.

# Fuera de alcance

No es un crawler de propósito general —conviene consumir la salida de uno existente— ni un motor de explotación. Termina en el grafo de flujo y en la lista de sumideros con su contexto. Lo que se hace con eso es trabajo del pentester y del arsenal que ya está en el vault. Tampoco es un escáner de inyección: no manda payloads, manda identificadores inertes.

# El entregable

**Criterio de terminado.** En un laboratorio con `IDOR` de segundo orden y `SSTI` en un PDF generado, la herramienta produce el grafo `campo → sumidero` sin intervención manual y con el contexto de cada sumidero; la cosecha diferida a los siete días recupera correctamente el estado de la siembra; el marcador sembrado por la cuenta A aparece atribuido correctamente al encontrarlo en la sesión de B; y la tabla de transformaciones refleja las que el laboratorio aplica a propósito.

**La métrica de impacto.** <mark style="background: #FF5582A6;">La fracción de sumideros que quedan fuera del alcance de un DAST por estar en un canal que no es la respuesta HTTP</mark>, medida sobre el laboratorio: de los N flujos plantados, cuántos solo son visibles en el PDF, el correo, el CSV o la sesión ajena. Es la cifra que justifica el proyecto entero y la que nadie publica. La métrica de apoyo: tasa de recuperación del marcador por tipo de transformación —exacto, mayúsculas, truncado a 8, partido, con entidades—, que es lo que un revisor va a querer ver para creerse el emparejador.

**El laboratorio.** Una aplicación deliberadamente realista en `docker compose`: perfil de usuario, generación de factura en PDF con un motor de plantillas distinto al de la web, export a CSV, notificaciones por correo hacia el receptor, panel de administración, dos inquilinos y un trabajo nocturno que purga datos de prueba. Los sumideros difíciles van plantados: uno que trunca a 8 caracteres, uno que pasa a mayúsculas, uno que aplica `strip_tags`, y uno que resume el campo con un modelo.

**La demo.** El flujo que solo existe fuera del HTML, en treinta segundos: un marcador escrito en el campo `nombre_empresa` del perfil, y su reaparición sin escapar dentro de la factura en PDF que genera otro servicio — con el grafo señalando `perfil.nombre_empresa → plantilla PDF (sin escapar)`. El README abre con el problema: *tu escáner mira la respuesta a la petición que acaba de hacer; el hallazgo que paga sale tres pantallas más allá y dos semanas después*.

# Conexiones en el vault

La teoría del ataque está en [[00 - Introducción a los ataques de segundo orden]] y sus variantes concretas en [[02 - Second-Order IDOR (blackbox)]], [[03 - Second-Order LFI]] y [[04 - Second-Order Command Injection]]; la contraparte defensiva, en [[05 - Detección, herramientas y prevención de ataques de segundo orden]]. La metodología de caza que enmarca todo esto vive en el bloque de bug bounty del área web.

El patrón de correlacionar un identificador único con el payload que lo disparó es el mismo del canal OOB del [[10 - Cazador de SSRF moderno]], y la filosofía de descubrir el flujo antes de atacar el sumidero, la del [[13 - Explotador de condiciones de carrera]]. El canal de salida generada por modelo conecta con [[01 - Prompt injection y por qué no tiene parche]] y con el [[25 - Banco de pruebas de inyección indirecta]]. El contrato de ingeniería del tramo está en el [[35 - Estándar de ingeniería del catálogo Go]].

> [!info]+ Fuentes
> - Eriksson, Pellegrino & Sabelfeld, [*Black Widow — Blackbox Data-driven Web Scanning*](https://www.cse.chalmers.se/~andrei/bw21.pdf), IEEE S&P 2021 — el modelo de *taint token* entre peticiones y por qué el orden de inyección importa.
> - OWASP WSTG, sección de *Testing for Stored Injection* — metodología manual que este proyecto automatiza.
> - ProjectDiscovery, [`katana`](https://github.com/projectdiscovery/katana) — el crawler cuya salida se consume en vez de reimplementarlo (consultado 2026-12-28).
> - `emersion/go-smtp`, [documentación del paquete](https://pkg.go.dev/github.com/emersion/go-smtp) — servidor SMTP mínimo en Go para el receptor de cosecha.
