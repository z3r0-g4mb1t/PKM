---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Modern-Exploitation
  - Tipo/Playbook
Descripción: "El procedimiento para cazar lo que ningún escáner ve: sembrar canarios, catalogar efectos secundarios y cruzar el punto de almacenamiento con el de uso"
Fecha de actualización: 2027-01-02
Nota previa: "[[05 - Detección, herramientas y prevención de ataques de segundo orden]]"
Nota siguiente:
Area: "[[Ataques de segundo orden.base|Ataques de segundo orden]]"
---

Este playbook no trata una clase de vulnerabilidad: trata una **forma de buscarlas**. Cualquier clase clásica tiene su versión de segundo orden —[[06 - Introducción a IDOR|IDOR]], [[01 - Local File Inclusion (LFI)|LFI]], [[00 - Introducción a Command Injection|command injection]], [[07 - SQL Injection de segundo orden|SQLi]], [[01 - XSS Almacenado|XSS]]— y todas comparten la misma propiedad: <mark style="background: #ADCCFFA6;">el punto de inyección parece seguro porque no es el punto de disparo</mark>. Por eso el procedimiento es distinto del de primer orden, y por eso estos son los hallazgos que más diferencian a un tester en un programa maduro.

> [!important]+ Las tres reglas de este procedimiento
> **1 · Un input «seguro» no es un input descartado.** Cuando mandas un payload y la respuesta sale limpia, la conclusión correcta no es «no vulnerable» sino una pregunta: <mark style="background: #FF5582A6;">**¿dónde más acaba ese dato?**</mark> El primer orden se caza fuzzeando entradas; el segundo orden se caza entendiendo la aplicación.
>
> **2 · Se siembra antes de buscar, y con un canario por campo.** Un marcador único por entrada —no uno compartido— es lo que convierte «este dato reaparece aquí» en «este dato **del campo X** reaparece aquí». Sin esa trazabilidad tienes un hallazgo que no sabes reproducir.
>
> **3 · El filtro está en el sitio obvio.** En los cuatro casos del sub-tema el desarrollador protegió exactamente la entrada que parecía peligrosa: el `filename` y no el `username`, el `/ping` y no el logging, la validación de acceso y no el estado que ya se había escrito. <mark style="background: #8000E1A6;">Busca la entrada que compone la misma operación y que nadie pensó que la componía</mark>.

```mermaid
flowchart TD
    A["Un input parece seguro:<br/>payload enviado, respuesta limpia"] --> B["Sembrar canarios:<br/>uno distinto por campo"]
    B --> C["Barrer la superficie de salida<br/>buscando cada canario"]
    C --> D{"¿Reaparece<br/>en algún sitio?"}
    D -->|"Sí, sin sanear"| E["Ese es el punto de disparo"]
    D -->|"No lo ves"| F["Canal OOB:<br/>Collaborator / interactsh"]
    F --> G{"¿Llama a casa<br/>más tarde?"}
    G -->|"Sí"| E
    G -->|"No"| H["Catalogar efectos secundarios<br/>de cada acción"]
    H --> I{"¿Alguna acción<br/>'fallida' deja rastro?"}
    I -->|"Sí"| J["Cruzar: ¿ese efecto<br/>revalida autorización?"]
    I -->|"No"| K["¿Hay código?"]
    K -->|"Whitebox"| L["Los tres patrones:<br/>estado antes de validar,<br/>operación multi-entrada,<br/>proceso en background"]
    K -->|"Blackbox"| M["Mensajes de debug:<br/>delatan mecanismos ocultos"]
    J --> E
    L --> E
    M --> H
    E --> N["Explotar: qué clase es<br/>y qué controla cada punto"]
    N --> O["Triaje: la cadena completa,<br/>reproducible paso a paso"]
```

# Señales

| Señal literal | Qué significa | Acción |
| - | - | - |
| El payload se guarda con `200` y la respuesta sale limpia | El punto de inyección **no** es el de disparo | No lo descartes: siembra el canario y barre la superficie de salida |
| Un canario reaparece en un export, un PDF, un correo o un panel de admin | Ese es el punto de trigger | Si el payload activo se dispara ahí, tienes segundo orden |
| Un intento de acceso **denegado** y aun así el objeto aparece en «recientes» | <mark style="background: #FF5582A6;">La acción fallida dejó rastro en otro flujo</mark> | El control estaba en el endpoint, no en el efecto secundario |
| Una preview, un contador o un feed de actividad que refleja el objeto | Salida derivada sin control de acceso propio | Es la versión más productiva del IDOR de segundo orden |
| `$_SESSION['x'] = $_GET['x']` **antes** de `check_access(...)` | Estado mutado por input del usuario antes de validar | <mark style="background: #8000E1A6;">La firma whitebox número uno</mark>: cualquier variable de sesión escrita antes del control es candidata |
| El estado inseguro solo se limpia en una rama concreta (`error.php`) | La limpieza depende de que el cliente **siga** el redirect | No lo sigas: `curl` sin `-L` o intercepta en Burp, y ve directo al endpoint que consume el estado |
| Una ruta del filesystem construida con **dos** entradas del usuario | El filtro cubre una y no la otra | Comprueba cuál de las dos no se valida: esa es la vía |
| Cambiar el username actualiza la BD pero **no mueve los ficheros** | Incoherencia de estado entre la referencia lógica y la física | La ruta de lectura se redirige sin tocar nada en disco |
| `edit_filename` rechaza `..`, `/` y `\` pero `edit_username` no valida nada | El filtro está en el sitio obvio | Vía muerta por el nombre; vía abierta por el owner |
| Un mensaje de debug en el logout que revela una ruta del servidor | <mark style="background: #FF5582A6;">Delata un mecanismo de logging que consume datos de perfil</mark> | Sin ese mensaje no habría forma de saber que el proceso existe |
| El campo obvio solo acepta un carácter especial (el punto) | Sin operadores no hay inyección **por ahí** | El endpoint visible está bien protegido; busca el proceso en background |
| La app no deja modificar el perfil pero **sí** registrar usuarios nuevos | El registro es el punto de inyección | Mete el payload en `name`/`username` y provoca el flujo que los consume |
| Un hash en un parámetro de referencia (`c81e728d…`) | Referencia codificada, no un identificador opaco | `md5("2")`: itera IDs y detecta los válidos por el mensaje de error diferencial |
| `File does not exist!` frente a cualquier otra respuesta | Oráculo de enumeración | Un bucle de cien líneas te da el inventario de objetos |
| El canario aparece en el log de la aplicación y el log se renderiza en algún panel | Cadena de tres saltos: entrada → log → visor | Cada salto es un punto donde puede faltar el saneado |
| Una acción dispara un webhook, una notificación o una tarea cron | Superficie de disparo **diferida** | El efecto puede llegar minutos después: el canal OOB es la única forma de verlo |
| El efecto se dispara solo tras logout, tras un cron o tras generar un informe | El trigger necesita que **tú** provoques el flujo | La explotación es de tres pasos, y hay que documentar los tres |

> [!danger]+ Control de alcance
> Dos cosas propias de esta familia. La primera: <mark style="background: #FF5582A6;">sembrar canarios es escribir en la base de datos del cliente</mark>, y a veces en sitios visibles para sus usuarios o su equipo de soporte —nombres de perfil, comentarios, nombres de fichero—. Usa marcadores reconocibles como prueba (`canary_usr_9f3a`, no `<script>`), lleva la lista de lo que sembraste y ofrece limpiarlo al cerrar. La segunda: un payload de segundo orden se dispara **cuando la aplicación quiere**, no cuando tú quieres, así que un `<script>` en un nombre de perfil puede acabar ejecutándose en el navegador de un empleado real y una command injection en un nombre de usuario puede dispararse en un cron nocturno sobre producción. Primero se confirma **que el dato llega** con un marcador inerte, y solo después se arma el payload activo, sobre objetos propios y con el impacto acotado.

# Fase 1 · Sembrar

Es lo primero y va antes de cualquier hipótesis, porque el coste es una pasada de formularios y el retorno es el mapa entero de flujos de datos.

Un canario **distinto por campo**, porque lo que se busca no es solo «esto reaparece» sino «esto, que entró por aquí, reaparece allí»:

```text
username: canary_usr_9f3a
name:     canary_name_7b1c
bio:      canary_bio_e42d
filename: canary_file_3a55
```

Los campos que más rinden son los del **perfil**, porque son los que la aplicación reutiliza en procesos que el usuario no ve: logs, generación de informes, notificaciones, tareas programadas, integraciones. Un nombre de usuario acaba en más sitios que cualquier otro dato de la aplicación.

# Fase 2 · Barrer la superficie de salida

Con los canarios dentro, el trabajo es navegar **toda** la aplicación buscando cada uno. La lista de sitios donde mirar, por orden de rentabilidad: perfiles y previews, feeds de actividad y listas de «recientes», exports en CSV y PDF, notificaciones y correos, paneles de administración, logs visibles, y las respuestas de error.

<mark style="background: #FFB86CA6;">Donde reaparezca un canario sin sanear, ahí está el punto de trigger</mark>. Si el payload activo de esa clase se dispara en ese punto, tienes el hallazgo.

Y para lo que no se ve desde el navegador —una command injection o un SSRF que se ejecutan en un proceso en background—, el canal OOB es la única forma de detectarlo: Collaborator o `interactsh` confirman la ejecución diferida aunque no haya ninguna respuesta que leer. El escáner de Burp Pro cubre parte de este trabajo con su detección de vulnerabilidades *stored* y *out-of-band*, que inyecta en un punto y detecta el disparo en otro, pero no sustituye el modelado: no sabe qué flujos existen en esta aplicación.

# Fase 3 · Catalogar efectos secundarios

Cuando el canario no reaparece en ningún sitio visible, la pregunta cambia: <mark style="background: #8000E1A6;">¿qué **otras** funciones se ven afectadas por esta acción, incluso cuando la acción falla?</mark>

Es el paso que descubrió el IDOR de segundo orden del sub-tema: el acceso al fichero ajeno se denegaba, pero la aplicación igualmente lo registraba como «recientemente accedido», y la preview del perfil lo mostraba sin control de acceso adicional. El control estaba en un endpoint y no en el efecto.

El procedimiento es de tres columnas:

1. **Enumera referencias** —IDs, hashes, nombres— y confirma dónde el acceso directo se bloquea. Ese bloqueo es la línea base, no el final.
2. **Cataloga qué se actualiza** con cada acción: previews, «recientes», contadores, logs visibles, notificaciones, cachés, informes generados, webhooks.
3. **Cruza**: por cada efecto secundario, comprueba si expone o ejecuta el dato **sin revalidar** autorización.

En el laboratorio tropiezas con esto porque la aplicación es pequeña. En producción hay decenas de funciones que se afectan entre sí, así que la tercera columna es donde está el trabajo real.

# Fase 4 · Los tres patrones de código

Con acceso al código, el barrido se sustituye por tres búsquedas concretas, que son las firmas de los tres casos del sub-tema:

**Estado mutado antes de validar.** Una variable de sesión o global escrita con input del usuario antes del control de acceso, que solo se revierte en una rama concreta del flujo. El grep es `$_SESSION[...] =` en las líneas anteriores a cualquier `check_`, `authorize`, `can_`. La explotación consiste en **no** recorrer la rama que limpia: no seguir el redirect y llamar directamente al endpoint que consume el estado.

**Operaciones construidas con varias entradas donde el filtro cubre solo algunas.** Una ruta de fichero, una consulta o un comando que se componen de dos o más valores controlables, con validación en uno de ellos. <mark style="background: #FF5582A6;">El control parcial es la firma</mark>: filtrar solo la variable obvia deja la operación igual de inyectable por la otra.

**Procesos en background que consumen datos de perfil sin sanear.** Logging, cron, generación de informes, notificaciones. El grep es por `system(`, `exec`, `shell_exec` y por concatenación de rutas, pero fuera del flujo de petición — en los ficheros que nadie mira porque «no son endpoints».

En blackbox, lo que sustituye a esta fase son los **mensajes de debug**: un error que revela una ruta del servidor o el nombre de un mecanismo interno es lo que delata un proceso que de otro modo sería invisible.

# Fase 5 · Explotar y reportar

La explotación de un segundo orden casi nunca es un payload: es una **secuencia**. Tres pasos como mínimo —sembrar, provocar el flujo, observar el efecto—, y cada uno hay que documentarlo, porque un triaje que solo recibe el payload no va a reproducir nada.

Lo que hace sólido el reporte en esta familia:

- **La cadena completa y ordenada**, con el endpoint de cada paso y lo que hay que hacer (o dejar de hacer: «no seguir el redirect» es un paso).
- **Qué control existe en cada punto y cuál falta.** El argumento no es «falta validación» sino «la validación está en A y el dato se consume en B». Es lo que distingue este hallazgo de un duplicado del primer orden.
- **El impacto en el punto de disparo**, no en el de inyección. Un nombre de usuario no vale nada; el mismo nombre de usuario ejecutándose como comando en el host, sí.

La recomendación correcta tampoco es genérica. Los cinco principios que cortan esta familia de raíz: validar **antes** de mutar estado; sanear en el punto de **uso** y no solo en el de entrada; cubrir **todas** las entradas que componen una operación sensible; revalidar autorización en **cada** endpoint que sirva el objeto, previews y efectos secundarios incluidos; y mantener **coherencia de estado** cuando una acción cambia una referencia lógica —propagar el cambio, o desacoplar usando identificadores internos inmutables—.

## Límites de alcance

Este playbook cubre el **método de caza**, no la explotación de cada clase: el detalle de [[06 - Introducción a IDOR|IDOR]], [[01 - Local File Inclusion (LFI)|LFI]], [[00 - Introducción a Command Injection|command injection]], [[07 - SQL Injection de segundo orden|SQLi de segundo orden]] y [[01 - XSS Almacenado|XSS almacenado]] vive en sus respectivos sub-temas, y aquí solo aparece lo que cambia por ser de segundo orden. El rastreo automatizado de marcadores por toda la superficie está planteado como artefacto en [[03 - Rastreador de flujo de datos de caja negra]].

# Criterio de abandono

1. **Los canarios no reaparecen en ninguna salida y el canal OOB está mudo tras provocar todos los flujos.** Sembrado y barrido todo, el dato no viaja: no hay segundo orden que encontrar por esa entrada.
2. **Todos los efectos secundarios catalogados revalidan autorización.** La tercera columna del cruce sale limpia. Es lo que hay que comprobar antes de concluirlo, no antes de empezar.
3. **El saneado está en el punto de uso, no en el de entrada.** Si la aplicación escapa donde consume —query parametrizada, `execve` con argumentos separados, `textContent`—, el dato almacenado es inerte llegue por donde llegue.
4. **Todas las entradas que componen la operación sensible están validadas**, no solo la obvia. Con la ruta, la consulta o el comando cubiertos por completo, el control parcial deja de existir.
5. **No hay proceso en background que consuma datos de usuario.** En whitebox se comprueba; en blackbox, si ningún error revela mecanismo alguno y ningún canario sale por un canal diferido, la hipótesis se agota.
6. **El estado solo se escribe después de validar.** Cierra el patrón de IDOR de segundo orden completo, y es una comprobación de una línea.
7. **El dato que reaparece no llega a ningún sink.** Un canario visible en un panel de administración es *information disclosure* a lo sumo; si no alimenta HTML, SQL, una ruta ni un comando, no hay cadena que construir.
8. **La aplicación es pequeña y ya la has modelado entera.** <mark style="background: #FFB8EBA6;">Este es el único sub-tema donde agotar la superficie es realista</mark>: cuando el inventario de funciones y el de efectos secundarios están completos y cruzados, el trabajo está hecho y el tiempo rinde más en otra parte del engagement.

> [!info]+ Las notas que sostienen cada fase
> **Encuadre y el canario**: [[00 - Introducción a los ataques de segundo orden]] · **Estado antes de validar**: [[01 - Second-Order IDOR (whitebox)]] · **Efectos secundarios y enumeración**: [[02 - Second-Order IDOR (blackbox)]] · **Operación multi-entrada**: [[03 - Second-Order LFI]] · **Procesos en background**: [[04 - Second-Order Command Injection]] · **Detección, herramientas y prevención**: [[05 - Detección, herramientas y prevención de ataques de segundo orden]]
>
> **Transversales**: [[06 - Introducción a IDOR]] · [[09 - Bypass de referencias codificadas]] · [[01 - Local File Inclusion (LFI)]] · [[02 - Bypasses de filtros - traversal, encoding y normalización]] · [[00 - Introducción a Command Injection]] · [[02 - Operadores de inyección de comandos]] · [[09 - Prevención de Command Injection]] · [[07 - SQL Injection de segundo orden]] · [[01 - XSS Almacenado]] · [[03 - Rastreador de flujo de datos de caja negra]]
