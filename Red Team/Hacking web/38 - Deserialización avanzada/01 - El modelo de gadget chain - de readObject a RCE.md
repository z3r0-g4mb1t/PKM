---
tags:
  - Web/Red-Team
  - Deserializacion
Descripción: "Por qué se inyecta un grafo de objetos y no código: anatomía kick-off → cadena → sink y las dos familias de sink en Java"
Fecha de actualización: 2026-12-03
Nota previa: "[[00 - Serialización en Java y el flujo readObject]]"
Nota siguiente: "[[02 - URLDNS - la sonda ciega de deserialización Java]]"
Area: "[[Deserialización avanzada.base|Deserialización avanzada]]"
---
---

Tener un `readObject()` alcanzable no basta para ejecutar comandos: el hook de la clase objetivo rara vez hace algo útil por sí solo. El salto de "puedo deserializar" a RCE es la **cadena de gadgets**, y entenderla por dentro es lo que separa a quien lanza `ysoserial` a ciegas de quien sabe por qué una cadena funciona y otra no.

# La idea central: se inyecta un objeto, no código

El atacante no manda bytecode ni un comando. Manda un **grafo de objetos** cuyas clases ya están en el `classpath` del servidor, elegido para que, al reconstruirse, la combinación de sus métodos de ciclo de vida acabe llamando a algo peligroso. <mark style="background: #8000E1A6;">El código ya está en la aplicación o en sus dependencias; el atacante solo aporta el objeto que lo despierta en el orden correcto</mark>. Esta indirección es la que hace el tema contraintuitivo: no hace falta que el servidor tenga un `eval`, basta con que tenga las clases adecuadas.

Un <mark style="background: #ADCCFFA6;">**gadget** es una clase presente en el `classpath` cuyo comportamiento, al deserializarse o al ser invocada por otro gadget, resulta aprovechable</mark>. Una **cadena de gadgets** los encadena para ir desde la entrada hasta un sink.

# Anatomía de una cadena

```mermaid
flowchart LR
  A["readObject()<br/>ObjectInputStream"] --> B["Kick-off gadget<br/>(HashMap, PriorityQueue,<br/>BadAttributeValueExpException…)"]
  B --> C["Cadena intermedia<br/>(TiedMapEntry, LazyMap,<br/>ChainedTransformer…)"]
  C --> D["Sink<br/>(Runtime.exec /<br/>TemplatesImpl→defineClass)"]
```

- **Kick-off gadget.** La clase que entra por `readObject` y arranca la cadena. Debe tener un hook (`readObject`, `readResolve`, `hashCode`, `equals`, `compareTo`, `toString`…) que el proceso de deserialización invoque y que a su vez llame a otro objeto del grafo. Los clásicos: `java.util.HashMap` (su `readObject` recalcula hashes → llama a `hashCode()` de las claves), `PriorityQueue` (invoca `compare`), `javax.management.BadAttributeValueExpException` (llama a `toString()` del valor), `sun.reflect.annotation.AnnotationInvocationHandler`.
- **Cadena intermedia.** Clases cuyos métodos "normales" se van invocando en cascada. El ejemplo canónico de Commons-Collections encadena `TiedMapEntry.getValue()` → `LazyMap.get()` → `ChainedTransformer.transform()`, que aplica una lista de transformaciones una tras otra.
- **Sink.** La llamada que produce el impacto. En Java hay dos familias, y elegir bien es la mitad del trabajo.

# Las dos familias de sink

| Sink | Mecanismo | Ventaja | Inconveniente |
| --- | --- | --- | --- |
| **`Runtime.getRuntime().exec()`** | Reflexión vía `InvokerTransformer` invoca el método por nombre | Directo, un comando y listo | Ruidoso: `Runtime.exec` es lo primero que miran blacklists y EDR; sin shell no hay pipes/redirecciones |
| **`TemplatesImpl` → `defineClass()`** | Carga **bytecode arbitrario** del propio payload y lo instancia | Ejecuta Java puro, sin `Runtime.exec`; evade blacklists de comandos; control total dentro de la JVM | Más complejo de construir; depende de clases de `com.sun...xalan` (ver [[04 - TemplatesImpl y la ejecución de bytecode]]) |

<mark style="background: #FFB86CA6;">La reflexión es el pegamento</mark>: `org.apache.commons.collections.functors.InvokerTransformer` recibe un nombre de método y unos argumentos y los invoca por reflexión sobre el objeto que le pasen. Con eso, una cadena puramente de datos puede acabar ejecutando `Runtime.getRuntime().exec("...")` sin que ninguna clase "quisiera" hacerlo.

# Propiedades que hay que interiorizar

- **Síncrono y temprano.** La cadena se dispara **durante** `readObject()`, antes de que corra la lógica de la aplicación. No depende de que el servidor "use" el objeto.
- **El bug no está en tu clase.** Lo vulnerable es la combinación `ObjectInputStream` + `classpath`. Por eso no se "parchea la clase": se restringe qué se puede deserializar (ver [[08 - Defensa en Java - ObjectInputFilter, JEP 290 y sus límites]]).
- **Depende de versiones.** Que una cadena funcione depende de la versión de la librería gadget (p. ej. `commons-collections` 3.1 vs 3.2.1 vs 4.x) **y** de la versión de la JVM. La misma app con otro JDK puede matar una cadena y habilitar otra. Esto es lo que organiza [[03 - Commons-Collections paso a paso]].

> [!warning]+ Por qué "deserializar a una clase concreta" no protege
> Algunos creen que `if (!(obj instanceof MiClase)) reject` mitiga. No: para cuando tienes el `obj` y compruebas su tipo, `readObject` ya reconstruyó todo el grafo del atacante y **ya disparó la cadena**. El control tiene que estar en `resolveClass`/`ObjectInputFilter`, antes de instanciar.

> [!info]+ Fuentes
> Modelo de kick-off/chain/sink: [«Marshalling Pickles», Frohoff & Lawrence, AppSecCali 2015](https://frohoff.github.io/appseccali-marshalling-pickles/) y el código de [frohoff/ysoserial](https://github.com/frohoff/ysoserial) (paquete `payloads`). Referencia viva de clasificación por sink: [GitHub Security Lab — unsafe deserialization CodeQL queries](https://github.com/github/codeql).
