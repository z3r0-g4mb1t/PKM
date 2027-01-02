---
tags:
  - Web/Red-Team
  - Deserializacion
  - Tipo/Introduccion
Descripción: "Cómo serializa Java, el formato que delata un objeto en el tráfico y los hooks que ObjectInputStream ejecuta solo al reconstruirlo"
Fecha de actualización: 2026-12-03
Nota previa: ""
Nota siguiente: "[[01 - El modelo de gadget chain - de readObject a RCE]]"
Area: "[[Deserialización avanzada.base|Deserialización avanzada]]"
---

Java es el caso canónico de la deserialización insegura —el que dio nombre al *Java Deserialization Apocalypse* de 2015— y, curiosamente, el que **HTB no cubre en ningún módulo** (su path salta de PHP/Python a .NET). Esta carpeta lo desarrolla de cero. El punto de partida es entender exactamente qué hace la máquina al deserializar, porque todo el ataque se apoya en un comportamiento que la mayoría de desarrolladores desconoce: <mark style="background: #ADCCFFA6;">reconstruir un objeto serializado ejecuta código de ese objeto, automáticamente, antes de que la aplicación lo use</mark>.

Este sub-tema es el hermano compilado de [[00 - Serialización y deserialización - el formato por dentro|la deserialización en PHP/Python]]: el modelo mental (objeto → comportamiento → gadget chain) es el mismo, pero en Java y .NET el ataque pasa por **bytecode y decompilación**, no por texto legible.

# Qué serializa Java y cómo

La serialización convierte un **grafo de objetos** (un objeto y todo lo que referencia) en una secuencia de bytes, y la deserialización lo reconstruye. Las dos APIs son `ObjectOutputStream.writeObject(obj)` y `ObjectInputStream.readObject()`. <mark style="background: #FF5582A6;">`ObjectInputStream.readObject()` alimentado con bytes del atacante es el sink de todo el tema</mark>.

Es *opt-in*: una clase solo se puede serializar si implementa la interfaz marcadora `java.io.Serializable` (no tiene métodos; es una etiqueta). Detalles que importan para leer un stream:

- Los campos `transient` y `static` **no** se serializan.
- `serialVersionUID` identifica la versión de la clase; si no casa al deserializar, salta `InvalidClassException`.
- `Externalizable` es la variante manual: la clase controla su formato con `writeExternal`/`readExternal`.

# El formato por dentro — la señal que lo delata

Todo stream de serialización Java empieza por dos valores fijos: `STREAM_MAGIC` (`0xACED`) y `STREAM_VERSION` (`0x0005`). Es decir, los primeros cuatro bytes son siempre **`AC ED 00 05`**.

```text
AC ED 00 05 ...        → bytes crudos
rO0AB...               → esos mismos bytes en Base64
H4sIAAAA...            → un stream Java comprimido con gzip (se ve envuelto así a menudo)
```

<mark style="background: #FFB86CA6;">Ver `rO0AB` al principio de una cookie, un campo oculto, un parámetro o una cabecera es la huella de un objeto Java serializado</mark> y, casi siempre, de un `readObject` esperándolo al otro lado. El reconocimiento del formato en el tráfico es común a todos los lenguajes y se trata en [[02 - Identificar datos serializados y sus sinks]]; aquí basta quedarse con `AC ED` / `rO0`.

# Los hooks que se ejecutan solos

Al reconstruir un objeto, `ObjectInputStream` no se limita a rellenar campos: invoca una serie de métodos de ciclo de vida **si la clase los define**. Son los "magic methods" de Java, y son las puertas por donde entra el ataque:

| Hook | Cuándo se dispara | Papel en el ataque |
| --- | --- | --- |
| `private void readObject(ObjectInputStream)` | Durante la reconstrucción de esa clase | El *kick-off* más común; aquí empieza casi toda cadena |
| `Object readResolve()` | Tras reconstruir, para sustituir la instancia | Otro punto de entrada frecuente |
| `void readObjectNoData()` | Si faltan datos del supertipo | Menos usado |
| `void validateObject()` | Vía `ObjectInputValidation` registrado | Puede disparar lógica |
| `void readExternal(ObjectInput)` | En clases `Externalizable` | Control total del parseo |

<mark style="background: #8000E1A6;">La clave es *cuándo*: estos métodos corren como parte de `readObject()`, antes de que tu código reciba el objeto y pueda inspeccionarlo</mark>. Por eso la defensa intuitiva —"deserializo y, si el tipo no me gusta, lo descarto"— no sirve: cuando compruebas el tipo, los hooks ya se ejecutaron.

# resolveClass — dónde se decide qué clase nace

Antes de instanciar, `ObjectInputStream` llama a `resolveClass(ObjectStreamClass desc)` para convertir el **nombre de clase** que viaja en el stream en un objeto `Class` real, cargándolo del `classpath`. Dos consecuencias:

- El atacante **elige las clases que se instancian** escribiendo sus nombres en el stream; el límite es lo que haya en el `classpath` (de ahí la importancia de enumerarlo, ver [[07 - ysoserial y GadgetProbe por dentro]]).
- `resolveClass` es el **punto de intercepción** de la defensa: sobrescribirlo (*look-ahead deserialization*) o instalar un `ObjectInputFilter` permite rechazar clases no esperadas antes de instanciarlas. Es el fundamento de [[08 - Defensa en Java - ObjectInputFilter, JEP 290 y sus límites]].

# Dónde vive el sink en el mundo real

`ObjectInputStream` no suele estar en un endpoint HTTP obvio; está enterrado en protocolos y middleware. Los sitios donde un pentester lo encuentra:

- **RMI, JMX, IIOP** — protocolos Java que mueven objetos serializados por diseño (puertos 1099, 1098, etc.).
- **Sesiones HTTP y cachés** que serializan el estado a disco o a un almacén distribuido.
- **Colas de mensajes (JMS)**, cabeceras y cookies que llevan estado serializado.
- **Protocolos propietarios de servidores de aplicaciones**: T3 de WebLogic, el puerto de administración de JBoss/WildFly, etc. — históricamente una mina de RCE preautenticada. El detalle operativo de cada uno —puertos, rutas de invocador y las CVE encadenables— en [[03 - Servidores de aplicaciones Java legacy]].

> [!important]+ El marcador que hay que memorizar
> `AC ED 00 05` en hex, `rO0` en Base64 (y a menudo envuelto en gzip, `H4sI`). Si eso viaja entre cliente y servidor y lo modificas y el comportamiento cambia, hay caso. La confirmación sin gadgets la da [[02 - URLDNS - la sonda ciega de deserialización Java|URLDNS]], y el orden completo del trabajo a partir de ahí —runtime, sink, formatter, gadget— está en [[18 - Playbook de deserialización avanzada]].

> [!info]+ Fuentes
> Formato y hooks: [Java Object Serialization Specification (Oracle)](https://docs.oracle.com/en/java/javase/21/docs/specs/serialization/index.html), secciones *Stream Elements* y *The ObjectInputStream Class*. Historia y modelo de ataque: [«Marshalling Pickles», Frohoff & Lawrence, AppSecCali 2015](https://frohoff.github.io/appseccali-marshalling-pickles/).
