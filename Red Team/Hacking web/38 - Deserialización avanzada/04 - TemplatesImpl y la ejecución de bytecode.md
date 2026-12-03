---
tags:
  - Web/Red-Team
  - Deserializacion
Descripción: "El sink que carga bytecode arbitrario en vez de llamar a Runtime.exec, cómo defineClass lo instancia y por qué JPMS no siempre lo mata"
Fecha de actualización: 2026-12-03
Nota previa: "[[03 - Commons-Collections paso a paso]]"
Nota siguiente: "[[05 - JNDI injection y la familia Log4Shell]]"
Area: "[[Deserialización avanzada.base|Deserialización avanzada]]"
---
---

`Runtime.exec` es el sink ruidoso: lo vigila cualquier blacklist y no da un shell real (sin pipes ni redirecciones). El sink que usa un atacante serio es **`TemplatesImpl`**, porque <mark style="background: #FFB86CA6;">no ejecuta un comando: carga e instancia bytecode Java arbitrario dentro del proceso</mark>. Es Java puro ejecutándose en la JVM, con control total y sin la firma `exec`.

# Qué es `TemplatesImpl` y por qué ejecuta bytecode

`com.sun.org.apache.xalan.internal.xsltc.trax.TemplatesImpl` es una clase interna del motor XSLT del JDK. Guarda las plantillas XSLT **ya compiladas a bytecode** en un campo privado `_bytecodes` (un `byte[][]`). Cuando alguien pide una transformación, la clase tiene que convertir ese bytecode en clases vivas:

```text
TemplatesImpl.newTransformer()            // o getOutputProperties()
  └─ defineTransletClasses()
       └─ TransletClassLoader.defineClass(_bytecodes[i])   // ← carga la clase
            └─ newInstance()                                // ← instancia → corre su código
```

<mark style="background: #8000E1A6;">`defineClass()` convierte bytes controlados por el atacante en una clase cargada, y acto seguido la instancia</mark>. La clase maliciosa extiende `AbstractTranslet` (requisito para que el `ClassLoader` la acepte) y pone su `payload` en el constructor o en un bloque `static`, que corre en el momento de instanciarse. A partir de ahí, lo que quieras: `Runtime.exec`, abrir un socket, escribir un webshell, lo que sea — pero sin que aparezca `exec` en la cadena serializada.

# Cómo se alcanza el `newTransformer()`

`TemplatesImpl` no se deserializa y se dispara solo; hace falta un gadget que llame a su `newTransformer()`/`getOutputProperties()`. Los caminos habituales:

- **CC3** (Commons-Collections) usa `InstantiateTransformer` para construir un `TrAXFilter`, cuyo constructor llama a `newTransformer()`. Es la variante de CC con sink de bytecode (ver [[03 - Commons-Collections paso a paso]]).
- **CC2/CC4** con `commons-collections4` llegan vía `TransformingComparator` + `PriorityQueue`.
- **`BeanComparator`** de `commons-beanutils` (muy presente, incluso sin Commons-Collections) invoca el getter `outputProperties` → `getOutputProperties()`. Es la razón de que `commons-beanutils` por sí solo baste para RCE.
- **Spring** (`org.springframework.beans`) y otras librerías exponen `TemplatesImpl` a través de sus propios mecanismos de propiedades.

Los campos privados (`_name`, `_tfactory`, `_bytecodes`, `_class`) se rellenan por reflexión al construir el `payload`; `ysoserial` lo hace con su utilidad `Gadgets.createTemplatesImpl()`.

# JPMS: por qué no siempre lo mata

Desde Java 9, el sistema de módulos (JPMS) encapsula el JDK: `com.sun.org.apache.xalan.internal` vive en el módulo `java.xml` y su paquete **no está exportado**, así que la reflexión sobre los campos privados de `TemplatesImpl` lanza `InaccessibleObjectException` salvo que la app arranque con `--add-opens java.xml/...`. Eso debería haber matado el gadget en JDK moderno.

<mark style="background: #FF5582A6;">Pero no lo mata en la práctica</mark>, y aquí está el matiz que se escapa en las guías: si la aplicación **incluye su propia copia de Xalan** —muy común en servidores de aplicaciones que la empaquetan *shaded*, como WildFly— esa copia vive en el paquete `org.apache.xalan.xsltc.trax.TemplatesImpl`, es una clase normal del `classpath` y **no está bajo la protección de JPMS**. El gadget vuelve a funcionar contra JDK 17/21.

> [!info]+ Estado 2026 — la investigación no se ha detenido
> En marzo de 2026, Atredis Partners confirmó 17 cadenas de gadgets Java en dos días usando un agente de IA, de las cuales 6 serían nuevas, incluida una que **evade los límites de JPMS en JDK 21** a través de una librería Xalan *shaded* en WildFly. La conclusión operativa: no asumir que "JDK 17+ con módulos" implica inmune; comprobar si la app lleva su propio Xalan u otra librería con un `TemplatesImpl` fuera del módulo del JDK. Fuente: [Waratek, *AI Broke the Deserialization Threat Model*, 2026](https://waratek.com/blogs/ai-java-deserialization-gadget-chains/).

> [!warning]+ Cuándo elegir bytecode y no `exec`
> Prefiere `TemplatesImpl` cuando: hay una blacklist de comandos o un EDR que caza `Runtime.exec`; necesitas algo más que un comando (persistencia en memoria, un socket, leer memoria del proceso); o el host no tiene shell útil. El coste es un `payload` más grande y la dependencia de que haya un gadget que llame a `newTransformer`.

> [!info]+ Fuentes
> Mecánica de `defineClass`: código de [`ysoserial` `Gadgets.createTemplatesImpl`](https://github.com/frohoff/ysoserial/blob/master/src/main/java/ysoserial/payloads/util/Gadgets.java). JPMS y Xalan *shaded*: [Waratek 2026](https://waratek.com/blogs/ai-java-deserialization-gadget-chains/). `BeanComparator`/`commons-beanutils`: [PayloadsAllTheThings — Java Deserialization](https://swisskyrepo.github.io/PayloadsAllTheThings/Insecure%20Deserialization/Java/).
