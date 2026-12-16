---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Enumeracion
Descripción: "Recuperar el código de un JAR para cazar SQLi, y las trampas que hacen que el código recuperado no sea el que se escribió"
Fecha de actualización: 2026-12-14
Nota previa: "[[00 - Introducción a PostgreSQL]]"
Nota siguiente: "[[02 - Búsqueda de strings en el código]]"
Area: "[[SQLi Avanzado.base|SQLi Avanzado]]"
---

En un assessment [[00 - Introducción a PostgreSQL|white-box]] de una aplicación Java compilada, el primer paso es recuperar el código fuente a partir del binario. La app objetivo, `BlueBird`, es una web Java Spring Boot empaquetada en un `JAR`. <mark style="background: #ADCCFFA6;">Decompilar el `JAR` nos devuelve un código legible donde buscar las consultas SQL vulnerables directamente</mark>, sin adivinar a ciegas.

La parte que casi nadie cuenta, y la que decide si encuentras la inyección o no, es que <mark style="background: #FF5582A6;">el código que recuperas **no es** el que escribió el desarrollador</mark>. El compilador transforma; el decompilador deshace lo que puede. Lo que queda en medio es exactamente donde se esconden las consultas concatenadas.

# Decompiladores

| Herramienta | Estado 2026 | Nota |
| - | - | - |
| Fernflower | Mantenido (JetBrains) | <mark style="background: #FFB8EBA6;">Es el decompilador **integrado en IntelliJ IDEA**</mark>; en CLI hay que compilarlo con Gradle y es sensible al JDK |
| **CFR** | Activo | Un solo JAR, sin compilar. La vía rápida |
| **Vineflower** | Activo | Sucesor de Fernflower (vía Quiltflower). Mejor salida; hay plugin para IDEA que lo sustituye |
| **jadx** | Muy activo | Acepta `.jar` y `.class` además de `.apk`/`.dex`; GUI con búsqueda global excelente |
| **Recaf** | Activo | GUI moderna y **edición** de bytecode |
| JD-GUI | Último release 2019 | Cómodo para ojear; falla con bytecode moderno |

> [!important]+
> Abrir el JAR en **IntelliJ IDEA** suele ser más rápido que decompilar por CLI: trae Fernflower integrado, indexa el proyecto entero y te da *Find Usages* y navegación por el grafo de llamadas. <mark style="background: #8000E1A6;">Para rastrear de dónde viene el parámetro que acaba en una consulta, la navegación del IDE vale más que cualquier `grep`</mark>.

## La vía rápida

```shell-session
$ java -jar cfr.jar BlueBird-0.0.1-SNAPSHOT.jar --outputdir out
$ java -jar vineflower.jar BlueBird-0.0.1-SNAPSHOT.jar out/
$ jadx -d out BlueBird-0.0.1-SNAPSHOT.jar
```

## Fernflower por CLI

Se clona un mirror ligero (el repo oficial de IntelliJ es enorme) y se compila con Gradle. <mark style="background: #FF5582A6;">Su talón de Aquiles es la versión de JDK</mark>: si la del sistema no coincide con la que espera (JDK 17), el build falla con `invalid source release: 17`. Se resuelve instalando `openjdk-17-jdk` y fijándolo con `update-java-alternatives --set java-1.17.0-openjdk-amd64` (el nombre exacto, con `--list`):

```shell-session
$ git clone https://github.com/fesh0r/fernflower.git
$ cd fernflower && ./gradlew build
$ java -jar build/libs/fernflower.jar BlueBird-0.0.1-SNAPSHOT.jar out
```

Fernflower produce **otro JAR** con los `.java` dentro, que hay que extraer:

```shell-session
$ cd out && jar -xf BlueBird-0.0.1-SNAPSHOT.jar
```

# La trampa que arruina la búsqueda: concatenación de cadenas

Este es el punto crítico y el que convierte una revisión white-box en una pérdida de tiempo si no se conoce.

Hasta Java 8, `"SELECT * FROM users WHERE name = '" + nombre + "'"` se compilaba a una cadena de llamadas a `StringBuilder.append()`, y cualquier decompilador la reconstruía como el `+` original. <mark style="background: #FFB86CA6;">Desde Java 9 (JEP 280), `javac` emite en su lugar un `invokedynamic` a `StringConcatFactory.makeConcatWithConstants`</mark>, con la parte literal de la cadena guardada como una *receta* en la que cada argumento es un `\u0001`.

Consecuencia directa:

```java
// Lo que escribió el desarrollador
String q = "SELECT * FROM users WHERE name = '" + nombre + "'";

// Lo que puede devolverte un decompilador que no reconstruye el indy
String q = (String)StringConcatFactory.makeConcatWithConstants(
    ..., "SELECT * FROM users WHERE name = '\u0001'").invokeExact(nombre);
```

> [!danger]+
> <mark style="background: #FF5582A6;">Si buscas consultas concatenadas con `grep '" +'`, en un JAR compilado con Java 9 o posterior no encuentras ninguna</mark> — y concluyes que la aplicación usa consultas parametrizadas cuando no es así. Es un falso negativo silencioso y total.
>
> Dos mitigaciones: (1) usar un decompilador que reconstruya el `invokedynamic` a `+` — CFR y Vineflower lo hacen bien, los más antiguos no; (2) buscar **siempre** por el literal SQL (`SELECT`, `WHERE`, `FROM`) y no por el operador de concatenación. El literal sobrevive a cualquier transformación del compilador porque está en el *pool* de constantes.

Otras transformaciones que cambian lo que ves respecto a lo que se escribió: los genéricos pierden su tipo (*type erasure*) y aparecen como `Object` con casts; un `switch` sobre cadenas se convierte en dos `switch` encadenados sobre `hashCode()`; las lambdas se vuelven métodos sintéticos `lambda$metodo$0`; y los bucles `for-each` se expanden a iteradores explícitos. <mark style="background: #FFB8EBA6;">Nada de esto impide el análisis, pero sí rompe cualquier búsqueda basada en la forma del código</mark> en lugar de en su contenido.

# La estructura de un Spring Boot fat-JAR

```text
BOOT-INF/
├── classes/
│   ├── application.properties          <- configuración y credenciales
│   └── com/bmdyy/bluebird/
│       ├── controller/                 <- endpoints: aquí están las queries
│       ├── repository/                 <- @Query de Spring Data JPA
│       ├── model/                      <- entidades
│       └── security/                   <- JWT y configuración de seguridad
└── lib/                                <- dependencias .jar
META-INF/maven/<groupId>/<artifactId>/pom.properties
```

> [!important]+
> <mark style="background: #FFB86CA6;">`application.properties` es el primer fichero a leer</mark>: cadena de conexión (host, usuario, **contraseña**), claves JWT y otros secretos. Después, `controller/` y `repository/`.
>
> `repository/` merece una mirada específica en Spring: las anotaciones `@Query` con `nativeQuery = true` y SpEL interpolado (`?#{...}`) son una fuente de SQLi que no parece concatenación a primera vista, porque la consulta está en una anotación y no en el cuerpo del método.

## Inventario de dependencias

`BOOT-INF/lib/` lista las versiones exactas de cada librería, y `META-INF/maven/*/pom.properties` da el `groupId:artifactId:version` del propio artefacto. Eso es un SBOM aproximado, y es accionable:

```shell-session
$ unzip -l app.jar | grep 'BOOT-INF/lib' | awk '{print $4}' | sed 's|BOOT-INF/lib/||'
$ syft app.jar -o cyclonedx-json > sbom.json && grype sbom:sbom.json
```

<mark style="background: #8000E1A6;">Una dependencia vieja es a menudo un hallazgo mayor que la SQLi que fuiste a buscar</mark>: un `spring-core` o un `jackson-databind` desactualizado es RCE directa con exploit público.

En JARs de Spring Boot 2.3+ con capas, `java -Djarmode=layertools -jar app.jar extract` separa dependencias de código propio sin decompilar nada.

# Los límites

> [!warning]+
> **Ofuscación.** Con ProGuard o similar, los nombres pasan a `a.b.c` y los métodos a `a()`. El análisis sigue siendo posible —los literales SQL y las llamadas a la API de JDBC no se pueden ofuscar— pero se pierde la semántica de los nombres. El renombrado asistido de IntelliJ o Recaf permite ir reconstruyendo significado a mano.
>
> **Imágenes nativas de GraalVM.** Spring Boot 3 compila opcionalmente a binario nativo. <mark style="background: #FF5582A6;">Ahí no hay bytecode y no hay nada que decompilar a Java</mark>: el análisis pasa a ser ingeniería inversa de binarios (Ghidra, IDA) y los literales SQL se buscan con `strings`. Si el objetivo no trae un `.jar` sino un ELF, el flujo de esta nota entero no aplica.
>
> **`.war` y `.ear`.** Se desempaquetan igual con `jar -xf`; el código vive en `WEB-INF/classes/` y las dependencias en `WEB-INF/lib/`.

Con el código extraído, el paso siguiente es buscar los patrones peligrosos de forma sistemática: [[02 - Búsqueda de strings en el código]].

> [!info]+ Fuentes
> - [JEP 280: Indify String Concatenation](https://openjdk.org/jeps/280) (OpenJDK) para el cambio de `StringBuilder` a `invokedynamic` en JDK 9; [CFR — Java 9 String concatenation](https://www.benf.org/other/cfr/java9stringconcat.html) para cómo se ve en la salida decompilada y la receta con `\u0001`.
> - Decompilador integrado en IntelliJ IDEA (Fernflower): [JetBrains — Bytecode decompiler](https://www.jetbrains.com/help/idea/decompiler.html). [Vineflower](https://github.com/Vineflower/vineflower) · [CFR](https://github.com/leibnitz27/cfr) · [jadx](https://github.com/skylot/jadx) (formatos de entrada, incluido `.jar`, verificados en su `README.md`) · [Fernflower / mirror de fesh0r](https://github.com/fesh0r/fernflower).
> - [Spring Boot — The Executable Jar Format](https://docs.spring.io/spring-boot/specification/executable-jar/index.html) para `BOOT-INF/classes` y `BOOT-INF/lib`, y [Layered Jars / layertools](https://docs.spring.io/spring-boot/specification/executable-jar/appendix.html).
> - Consultado 2026-12-14.
