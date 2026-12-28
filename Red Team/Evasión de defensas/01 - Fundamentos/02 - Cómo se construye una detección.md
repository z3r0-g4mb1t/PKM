---
tags:
  - Evasion
  - Windows
  - EDR
  - Tipo/Deteccion
Descripción: "Para evadir con criterio hay que pensar como el ingeniero de detección que hay al otro lado"
Fecha de actualización: 2026-12-28
Nota previa: "[[01 - Mapa de telemetría de Windows]]"
Nota siguiente: "[[03 - Tipos de bypass y la cadena de evasión]]"
Area: "[[Fundamentos de evasión.base|Fundamentos de evasión]]"
---

Para evadir con criterio hay que pensar como el ingeniero de detección que hay al otro lado. Su trabajo no es "conocer las últimas TTPs": es <mark style="background: #ADCCFFA6;">coger *datapoints* sueltos y potencialmente no relacionados de los sensores e identificar **clusters** de actividad que huelan a malicioso</mark> — sabiendo que la abrumadora mayoría de acciones en un host son benignas. Eso es mucho más difícil de lo que parece, y sus decisiones (qué marcar, cuánto tolerar en falsos positivos) definen exactamente las grietas por las que te cuelas.

# El contexto lo es todo

Un evento aislado casi nunca es concluyente; se juzga contra las **normas** del usuario y del entorno. El libro lo ilustra con una secuencia de `chatapp.exe`:

| Acción | Contexto | Veredicto |
| --- | --- | --- |
| 2:55 AM `chatapp.exe` arranca como `jdoe` | El usuario viaja y trabaja a deshora | Benigno |
| Carga `usp10.dll` sin firmar desde `%APPDATA%` | La app admite plugins de terceros | Levemente sospechoso |
| Conexión saliente TCP/443 | Su servidor está en cloud, hace *polling* | Benigno |
| Consulta `HKLM\...\LSA\LsaCfgFlags` | La app no toca claves de Credential Guard | Muy sospechoso |
| Abre *handle* a `lsass.exe` con `PROCESS_VM_READ` | La app no accede a otros procesos | **Malicioso** |

Ninguna línea, sola, dispara; la **acumulación** sí. <mark style="background: #8000E1A6;">Esto es exactamente lo que explotas al evadir: repartir tus acciones para que ningún cluster supere el umbral</mark> ([[03 - Tipos de bypass y la cadena de evasión|la cadena de evasión]]).

# Detecciones frágiles vs robustas

Los EDR mezclan dos tipos de regla, y saber cuál te enfrenta decide la técnica:

- <mark style="background: #ADCCFFA6;">**Frágil** (*brittle*): apunta a un artefacto concreto</mark> — un hash, un string, un nombre de fichero. Falso positivo casi nulo, falso negativo altísimo: cambia un byte y el hash cambia; renombra `mimikatz.exe` a `mimidogz.exe` y la regla por nombre muere. Baratas de crear y mantener; cazan al que usa herramientas *off-the-shelf* sin tocar.
- <mark style="background: #ADCCFFA6;">**Robusta**: apunta a un **comportamiento** o técnica</mark>, a veces con modelos ML. Cambia especificidad por generalidad: baja el falso negativo a costa de subir el falso positivo. Más difícil de escribir y de tunear.

> [!important]+ La regla de oro del atacante
> <mark style="background: #FFB86CA6;">Las mejores detecciones frágiles apuntan a atributos **inmutables o difíciles de cambiar**</mark>. Corolario ofensivo: si la detección depende de algo que puedes modificar trivialmente (nombre, argumento, hash), evádela cambiándolo; si depende de un comportamiento intrínseco (abrir un handle a LSASS, hablar por el puerto 88), tendrás que **cambiar el comportamiento**, no disfrazarlo.

## Ejemplo real: Kerberoasting en Elastic

Elastic es de los pocos vendors que publica sus reglas. Su detección de Kerberoasting con **Bifrost** combina las dos filosofías:

```text
// FRÁGIL — argumentos de línea de comandos de la herramienta
event.category:process and event.type:start and
process.args:("-action" and ("-kerberoast" or askhash or asktgs or asktgt or s4u ...))
```

Se evade recompilando la herramienta con los argumentos renombrados (`-action` → `-dothis`). Por eso Elastic la **complementa** con una robusta:

```text
// ROBUSTA — comportamiento de red inherente al ataque
network where event.type == "start" and network.direction == "outgoing" and
 destination.port == 88 and source.port >= 49152 and
 process.executable != "C:\\Windows\\System32\\lsass.exe" and
 not process.name in ("chrome.exe","msedge.exe","firefox.exe", ...)
```

Aunque renombres la herramienta, <mark style="background: #FFB86CA6;">hablar por el puerto 88 desde un proceso que no es `lsass.exe` sigue disparando</mark>. Pero fíjate en la **lista de exenciones**: si renombras tu binario a `opera.exe` (que está exento) *y* cambias los argumentos, evades ambas. Cada exención que un ingeniero añade para bajar falsos positivos es un [[03 - Tipos de bypass y la cadena de evasión|logical bypass]] regalado. [[28 - Kerberoasting|Ver el ataque en detalle]].

# La pirámide del dolor

Modelo de David Bianco (2013, plenamente vigente): cuánto **duele** al atacante que le quemes cada tipo de indicador.

```mermaid
flowchart TD
  A["TTPs — comportamiento (¡difícil!)"] --> B[Herramientas]
  B --> C["Artefactos de red/host"]
  C --> D[Nombres de dominio]
  D --> E[Direcciones IP]
  E --> F["Hashes (trivial)"]
```

Cambiar un hash o una IP no te cuesta nada (base de las detecciones frágiles); cambiar tu **TTP** —cómo inyectas, cómo mueves lateralmente— es caro y por eso las detecciones robustas apuntan ahí. <mark style="background: #8000E1A6;">Toda esta área trabaja en la cima de la pirámide: modificar el *comportamiento observable*, no solo los indicadores baratos</mark>.

# Dónde vive la lógica

- **En el agente/sensor**: permite **prevención** inmediata (bloquear la llamada) pero no puede razonar situaciones complejas.
- **En el backend**: soporta un set enorme de reglas pero introduce **delay** en la respuesta — y depende del canal agente→servidor, que es atacable.

Esa asimetría explica por qué muchas alertas *no* bloquean: disparan y esperan intervención humana. Si el alert salta a las 3 AM de un sábado, tienes ventana. Aun así, contra un SOC maduro, **cualquier** detección es cara: una vez te ven, te cazan.

# De la regla al veredicto: la agregación

Una regla por sí sola casi nunca genera una alerta de severidad alta. <mark style="background: #ADCCFFA6;">Los EDR modernos **agregan**: cada señal débil suma a una puntuación de riesgo por proceso, por host y por usuario, dentro de una ventana temporal</mark>, y la alerta se dispara cuando la suma cruza un umbral. Es el mismo modelo que el *anomaly scoring* del [[09 - WAF por dentro - motores, reglas y anomaly scoring|CRS en el mundo web]], aplicado al endpoint.

Entender esto cambia tres cosas de tu forma de operar:

1. **Ninguna acción individual te quema; la acumulación sí.** Un proceso con memoria no respaldada *y* una pila rara *y* una conexión a un dominio sin categoría es una alerta. Cada una por separado, probablemente no.
2. <mark style="background: #FFB86CA6;">**El tiempo recicla el estado.**</mark> Las ventanas de correlación son finitas. Esperar entre acciones caras no es cobardía: es la única técnica que no cuesta nada y que funciona contra todos los productos. Es el fundamento del presupuesto de riesgo de la [[03 - Tipos de bypass y la cadena de evasión|nota siguiente]].
3. **El proceso es la unidad de puntuación.** Acumular huella en un proceso y seguir trabajando ahí es peor que repartirla — y es precisamente el coste que se paga al ejecutar todo *in-process* con [[25 - Inyección moderna y EDR blinding|BOF]].

También explica por qué la respuesta no es binaria: antes de bloquear, muchos productos suben el nivel de instrumentación de ese proceso (más sensores, muestreo de memoria, envío de la pila al backend). <mark style="background: #FF5582A6;">Que no te hayan bloqueado no significa que no te estén mirando más de cerca</mark>.

> [!info]+ Detection-as-code moderno
> Hoy la detección se versiona como código: **Sigma** (formato agnóstico), las [reglas de Elastic](https://github.com/elastic/detection-rules), mapeadas a **[MITRE ATT&CK](https://attack.mitre.org)**. Para validar coberturas (y para tu propio lab) están **Atomic Red Team** y el **MITRE ATT&CK Evaluations** — la mejor referencia pública de qué detecta cada EDR comercial. Consúltalos para saber a qué te enfrentas antes de un engagement.

Fuentes: Matt Hand, *Evading EDR* cap. 1 · [Elastic detection-rules](https://github.com/elastic/detection-rules) · [Pyramid of Pain — D. Bianco](https://detect-respond.blogspot.com/2013/03/the-pyramid-of-pain.html) · [Sigma](https://github.com/SigmaHQ/sigma) · [Atomic Red Team](https://github.com/redcanaryco/atomic-red-team).

> [!example]+ Proyecto del catálogo
> Una detección bien construida puede no llegar nunca al SIEM: el [[33 - Medidor de cobertura de telemetría en la nube]] mide, acción por acción, qué eventos del plano de control llegan de verdad y con cuánto retraso, en vez de confiar en la media documentada.
