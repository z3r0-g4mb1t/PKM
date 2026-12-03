---
tags:
  - Web/Red-Team
  - Deserializacion
  - Tipo/Defensa
Descripción: "Cómo se defiende Java la deserialización (look-ahead, JEP 290/415, allow-lists) y por qué el default abierto y la cobertura solo de ObjectInputStream dejan huecos explotables"
Fecha de actualización: 2026-12-03
Nota previa: "[[07 - ysoserial y GadgetProbe por dentro]]"
Nota siguiente: "[[09 - Serialización en .NET - formatters y decompilación]]"
Area: "[[Deserialización avanzada.base|Deserialización avanzada]]"
---
---

Entender la defensa no es solo para el informe: es lo que le dice al atacante **dónde falla**. Las mitigaciones de deserialización en Java tienen dos agujeros estructurales —el default abierto y la cobertura parcial— que un AppSec senior sabe mirar antes de descartar un objetivo como "ya parcheado".

# Look-ahead deserialization: el patrón base

La idea raíz es interceptar `resolveClass` (ver [[00 - Serialización en Java y el flujo readObject]]) para **validar la clase antes de instanciarla**. Históricamente se hacía a mano o con librerías:

- `org.apache.commons.io.serialization.ValidatingObjectInputStream` (Commons-IO) — allow/deny por patrón.
- `SerialKiller`, `NotSoSerial`, el agente de Contrast — subclases o agentes que aplican listas.

Todas comparten el principio correcto: <mark style="background: #ADCCFFA6;">decidir qué clases se pueden deserializar **antes** de reconstruir el grafo</mark>. El JDK acabó estandarizando esto en JEP 290.

# JEP 290: los filtros de serialización

JEP 290 (Java 9, **backport a Java 8 en 8u121** y a 7/6) introdujo `ObjectInputFilter`: un filtro que recibe cada clase (y métricas del stream) y responde `ALLOWED`, `REJECTED` o `UNDECIDED`. Se configura de tres formas, por orden de precedencia:

```text
jdk.serialFilter  (propiedad de sistema)   → supersede a…
jdk.serialFilter  (propiedad de seguridad, java.security)
setObjectInputFilter(...)                  (por stream, en código)
```

Sintaxis de patrón: allow explícito (`com.example.*;java.base/*`), deny (`!*` al final rechaza todo lo no permitido) y **límites** numéricos que frenan las bombas de deserialización: `maxdepth`, `maxrefs`, `maxbytes`, `maxarray`.

```text
jdk.serialFilter=com.miapp.model.*;java.util.*;!*
```

<mark style="background: #FF5582A6;">El agujero número uno: el default es "sin filtro"</mark>. Oracle documenta que no hay filtro habilitado ni configurado por defecto; la filtración **no ocurre** salvo que alguien declare la propiedad o llame a `setObjectInputFilter`. Es decir, una JVM recién instalada deserializa cualquier cosa. En un objetivo, no asumir que hay filtro: comprobarlo.

**JEP 415** (Java 17) añadió un *filter factory*: filtros por contexto, compuestos dinámicamente, vía `ObjectInputFilter.Config.setSerialFilterFactory(...)`. Resuelve el caso de bibliotecas que necesitan filtros distintos por stream, pero no cambia el default.

# Los dos límites que el atacante explota

**1 · Solo cubre `ObjectInputStream`.** JEP 290 filtra la deserialización nativa. **No toca** Jackson, Fastjson, XStream, SnakeYAML, Kryo ni ningún framework que instancie por su cuenta (ver [[06 - Formatos no nativos - Jackson, Fastjson, XStream y SnakeYAML]]). <mark style="background: #FFB86CA6;">Un equipo puede tener un `jdk.serialFilter` perfecto y seguir siendo RCE vía un `ObjectMapper` con default typing</mark>. Este es el error de cobertura que más se ve en la práctica.

**2 · Las blacklists caducan.** Un filtro de **denegación** (`!org.apache.commons.collections.**`) bloquea cadenas conocidas, pero una cadena nueva en una librería **permitida** lo atraviesa. Con el descubrimiento de cadenas acelerándose por IA (ver [[07 - ysoserial y GadgetProbe por dentro]]), la blacklist siempre va por detrás. Por eso la recomendación profesional es **allow-list** (`permitir solo lo mío; !*`), no blacklist.

# La jerarquía real de defensa

> [!success]+ De lo que funciona a lo que no
> 1. **No deserializar datos no confiables con serialización nativa.** La única defensa completa. Migrar a JSON/Protobuf **sin** *type handling* polimórfico.
> 2. Si hay que mantener Java serialization: **allow-list** (`ObjectInputFilter` con `!*`) en **cada** punto de entrada (RMI, JMX, HTTP, colas), no solo en el obvio.
> 3. Endurecer librerías: `commons-collections` ≥ **3.2.2** (hace `InvokerTransformer` no serializable por defecto), Jackson con `activateDefaultTyping(validator)`, XStream ≥ 1.4.18, SnakeYAML con `SafeConstructor`.
> 4. Inventariar qué **gadgets** alcanzables hay en el `classpath` desde un `readObject` — reducir la superficie quitando librerías gadget-capaces.

> [!warning]+ Lo que NO es defensa
> - Comprobar el tipo *después* de deserializar (el grafo ya se reconstruyó y la cadena ya disparó).
> - Cifrar/firmar el blob sin más: protege la integridad, pero si la clave se filtra (git history, `machineKey`, `APP_KEY`) vuelve a ser RCE. Es mitigación de autenticidad, no de deserialización.
> - Un filtro de blacklist como única barrera.

> [!info]+ Fuentes
> [JEP 290: Filter Incoming Serialization Data (OpenJDK)](https://openjdk.org/jeps/290), [JEP 415: Context-Specific Deserialization Filters](https://openjdk.org/jeps/415) y [Serialization Filtering — Oracle Java 21 Core Libraries](https://docs.oracle.com/en/java/javase/21/core/java-serialization-filters.html) (default sin filtro). Límites y estado 2026: [«Serialization Is Still Java's Biggest Attack Surface», Java Code Geeks, 2026](https://www.javacodegeeks.com/2026/05/serialization-is-still-javas-biggest-attack-surface-what-jep-290-actually-did-and-what-it-didnt.html).
