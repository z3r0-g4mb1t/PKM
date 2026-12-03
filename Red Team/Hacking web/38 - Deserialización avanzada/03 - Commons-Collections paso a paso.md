---
tags:
  - Web/Red-Team
  - Deserializacion
Descripción: "La cadena de gadgets canónica de Java desmontada: Transformers, los kick-off de CC1/CC5/CC6/CC7 y por qué cada uno depende de una versión de librería y de JDK"
Fecha de actualización: 2026-12-03
Nota previa: "[[02 - URLDNS - la sonda ciega de deserialización Java]]"
Nota siguiente: "[[04 - TemplatesImpl y la ejecución de bytecode]]"
Area: "[[Deserialización avanzada.base|Deserialización avanzada]]"
---
---

Apache Commons-Collections (CC) es la cadena de gadgets por antonomasia: es una dependencia transitiva de medio ecosistema Java, así que está en el `classpath` de innumerables aplicaciones sin que nadie la haya puesto a propósito. Desmontarla pieza a pieza enseña el patrón que se repite en todas las demás cadenas, y explica <mark style="background: #FF5582A6;">por qué tener CC en el `classpath` no garantiza que la cadena funcione: depende de la versión de la librería y de la del JDK</mark>.

# Los bloques de construcción

CC trae un interfaz `Transformer` con una sola operación: `Object transform(Object input)`. La cadena abusa de cuatro implementaciones:

- `ConstantTransformer(x)` — ignora la entrada y devuelve siempre `x`. Sirve para **sembrar** un objeto conocido (p. ej. `Runtime.class`).
- `InvokerTransformer(método, tipos, args)` — invoca por **reflexión** el método indicado sobre el objeto que recibe. Es el gadget peligroso: convierte datos en una llamada arbitraria.
- `ChainedTransformer({t1, t2, …})` — aplica los transformers en secuencia, pasando la salida de uno como entrada del siguiente.
- `InstantiateTransformer` — instancia una clase (la vía al sink de bytecode, ver [[04 - TemplatesImpl y la ejecución de bytecode]]).

# El sink: `Runtime.exec` por reflexión

Con esas piezas se construye la llamada `Runtime.getRuntime().exec("...")` sin escribirla, solo encadenando reflexión:

```java
Transformer[] chain = {
  new ConstantTransformer(Runtime.class),
  new InvokerTransformer("getMethod",
      new Class[]{ String.class, Class[].class },
      new Object[]{ "getRuntime", new Class[0] }),
  new InvokerTransformer("invoke",
      new Class[]{ Object.class, Object[].class },
      new Object[]{ null, new Object[0] }),
  new InvokerTransformer("exec",
      new Class[]{ String.class },
      new Object[]{ "touch /tmp/pwned" })
};
```

<mark style="background: #8000E1A6;">Cada `InvokerTransformer` ejecuta un paso de `Runtime.class.getMethod("getRuntime").invoke(null).exec(cmd)` por reflexión</mark>. El `ConstantTransformer` inicial es necesario porque la reflexión sobre `Runtime` directamente no es serializable, pero su `Class` sí.

# El disparador: de `readObject` al `transform`

Falta conectar la deserialización con `ChainedTransformer.transform()`. Aquí entran `LazyMap`/`TransformedMap`, que llaman al transformer cuando se accede a una clave, y `TiedMapEntry`, cuyo `getValue()`/`hashCode()` acaba invocando `LazyMap.get()`. El **kick-off** —qué hook de deserialización arranca todo esto— es lo que distingue cada variante de la cadena:

| Cadena | Kick-off | Sink | Requisitos |
| --- | --- | --- | --- |
| **CC1** | `AnnotationInvocationHandler.readObject` itera un `Map` → `LazyMap.get` | `Runtime.exec` | CC 3.1–3.2.1 · **JDK ≤ 8u71** |
| **CC3** | `AnnotationInvocationHandler` | `TemplatesImpl` (bytecode) | CC 3.1–3.2.1 · JDK ≤ 8u71 · evade blacklist de `exec` |
| **CC5** | `BadAttributeValueExpException.readObject` → `toString` → `TiedMapEntry` | `Runtime.exec` | CC 3.1–3.2.1 · **cualquier JDK** |
| **CC6** | `HashSet`/`HashMap` → `TiedMapEntry.hashCode` → `LazyMap.get` | `Runtime.exec` | CC 3.1–3.2.1 · **cualquier JDK** (la más portable) |
| **CC7** | `Hashtable.readObject` → `equals` → `LazyMap` | `Runtime.exec` | CC 3.1–3.2.1 |
| **CC2 / CC4** | `PriorityQueue` → `TransformingComparator` | `TemplatesImpl` | **commons-collections4** 4.0 |

# Las dos dependencias que deciden si funciona

**La versión del JDK.** CC1 (y CC3) arrancan en `sun.reflect.annotation.AnnotationInvocationHandler`. En <mark style="background: #FFB8EBA6;">JDK 8u72 ese `readObject` cambió</mark> y dejó de ser utilizable como kick-off, así que CC1/CC3 **mueren en JDK > 8u71**. CC5, CC6 y CC7 nacieron justo para no depender de esa clase: usan kick-offs del propio JRE (`BadAttributeValueExpException`, `HashSet`, `Hashtable`) que no cambiaron, y por eso funcionan en cualquier JDK. <mark style="background: #FFB86CA6;">CC6 es la primera opción práctica: es la más portable entre versiones de JDK</mark>.

**La versión de la librería.** Todas las cadenas CC "3.x" necesitan `commons-collections` entre 3.1 y 3.2.1. La versión **3.2.2** (noviembre de 2015) marcó `InvokerTransformer` y compañía como **no deserializables por defecto** (hay que activar `org.apache.commons.collections.enableUnsafeSerialization` para revertirlo). Así que encontrar CC en el `classpath` no basta: si es 3.2.2+, estas cadenas están muertas salvo mala configuración. CC2/CC4 viven en el paquete distinto `org.apache.commons.collections4` (artefacto `commons-collections4`), que no recibió esa mitigación igual.

> [!warning]+ Por qué elegir bien la cadena es la mitad del trabajo
> Disparar `CommonsCollections1` contra un servidor con JDK 11 falla aunque CC esté presente, y parece un falso negativo. El flujo correcto: confirmar alcance con [[02 - URLDNS - la sonda ciega de deserialización Java|URLDNS]], enumerar `classpath` y versiones con GadgetProbe (ver [[07 - ysoserial y GadgetProbe por dentro]]), y recién entonces elegir CC6 (portable) o CC3 (si `exec` está bloqueado y quieres el sink de bytecode).

> [!info]+ Fuentes
> Dependencias por cadena: tabla oficial de [frohoff/ysoserial](https://github.com/frohoff/ysoserial) (`commons-collections:3.1`). El fallo en JDK > 8u72: [«CommonCollections deserialization payloads failing on > JRE 8u72», The Grey Corner, 2016](https://thegreycorner.com/2016/05/01/commoncollections-deserialization.html). Clases por cadena: [PayloadsAllTheThings — Java Deserialization](https://swisskyrepo.github.io/PayloadsAllTheThings/Insecure%20Deserialization/Java/). Mitigación 3.2.2: notas de versión de [Apache Commons Collections](https://commons.apache.org/proper/commons-collections/release_3_2_2.html).
