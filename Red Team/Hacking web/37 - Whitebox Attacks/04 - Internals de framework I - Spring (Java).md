---
tags:
  - Web/Red-Team
  - Whitebox
  - Pentesting/Explotacion
Descripción: "Dónde pone Spring sus sinks reales: el data binding que abrió Spring4Shell, la inyección SpEL, los actuators expuestos y la deserialización polimórfica"
Fecha de actualización: 2026-12-03
Nota previa: "[[03 - Sinks peligrosos por lenguaje]]"
Nota siguiente: "[[05 - Internals de framework II - Django, Flask y Rails]]"
Area: "[[Whitebox Attacks.base|Whitebox Attacks]]"
---

Saber **dónde** un framework esconde sus sinks te ahorra horas de lectura. Spring (el stack web dominante en Java empresarial) concentra su superficie en cuatro sitios: el **data binding**, la **evaluación de SpEL**, los **actuators** y la **deserialización**. Conocerlos convierte "auditar una app Spring" en una lista de comprobaciones dirigidas.

# Data binding — del request al objeto (y Spring4Shell)

Spring MVC enlaza automáticamente parámetros de la petición a los campos de un bean con `@ModelAttribute`. Es el [[01 - Parameter tampering y mass assignment|mass assignment]] de Java: si el bean es la **entidad de persistencia** y no un DTO acotado, el atacante escribe campos no previstos enviándolos sin más.

Llevado al extremo, ese binding fue **Spring4Shell (CVE-2022-22965)**: el binder permitía navegar propiedades anidadas con notación de punto, incluida `class.module.classLoader...`. <mark style="background: #FFB86CA6;">Manipulando el `classLoader` de Tomcat vía parámetros de petición se podía escribir un webshell JSP</mark> en el servidor:

```http
POST / HTTP/1.1
Content-Type: application/x-www-form-urlencoded

class.module.classLoader.resources.context.parent.pipeline.first.pattern=<%webshell%>&...
```

La raíz es la misma de siempre: **binding sin lista blanca** sobre un objeto que expone `getClass()`. La defensa es `@InitBinder` con `setAllowedFields(...)`/`setDisallowedFields("class.*")` o, mejor, un DTO dedicado. En revisión: busca `@ModelAttribute`/binding directo a `@Entity`.

# SpEL injection — el motor de expresiones como sink de RCE

**SpEL** (Spring Expression Language) evalúa expresiones en runtime. Si entrada de usuario llega a un evaluador SpEL, es <mark style="background: #FFB86CA6;">RCE directo</mark>:

```java
ExpressionParser parser = new SpelExpressionParser();
parser.parseExpression(userInput).getValue();   // SINK
// payload: T(java.lang.Runtime).getRuntime().exec("id")
```

SpEL aparece en sitios no obvios: expresiones `@Value("#{...}")`, anotaciones `@PreAuthorize`/`@PostAuthorize` de Spring Security que interpolan datos, plantillas Thymeleaf con fragmentos dinámicos, y varios CVE sonados — **Spring Cloud Function (CVE-2022-22963)** vía la cabecera `spring.cloud.function.routing-expression`, y bugs en Spring Data. En código: `SpelExpressionParser`, `parseExpression`, `#{...}` con datos externos.

# Actuators — administración expuesta

Spring Boot Actuator expone endpoints de gestión bajo `/actuator`. Mal configurados (expuestos sin auth), son oro:

- `/actuator/env`, `/actuator/configprops` — <mark style="background: #FFB86CA6;">filtran secretos</mark> (credenciales, claves), y `POST /env` permitía **modificar** propiedades → cadenas a RCE.
- `/actuator/heapdump` — descarga el heap entero: tokens, sesiones, claves en memoria.
- `/actuator/jolokia`, `/actuator/mappings`, `/actuator/gateway` — vías conocidas a RCE (p. ej. Jolokia + `reloadByURL` de Logback, o Spring Cloud Gateway **CVE-2022-22947**).

En revisión: `management.endpoints.web.exposure.include=*` en `application.properties` es bandera roja inmediata — y es, de hecho, la **causa** de que estos endpoints estén accesibles: ninguno de ellos se expone sobre HTTP por defecto en Spring Boot 2.x ni 3.x. El detalle de qué expone cada rama y cómo se explota el `heapdump`, en [[00 - Spring Boot Actuator y endpoints de gestión]].

# Deserialización y parseo

- **Jackson** con *polymorphic typing* (`enableDefaultTyping()` / `@JsonTypeInfo`) + gadgets en classpath → RCE ([[Deserialización avanzada.base|deserialización avanzada]]).
- **`ObjectInputStream.readObject`** nativo → el clásico Java deser con `ysoserial`.
- **SnakeYAML** `new Yaml().load(input)` antes de 2.0 instanciaba tipos arbitrarios (`!!javax...`) → RCE.
- **XXE** en parsers XML mal configurados (`DocumentBuilderFactory` sin deshabilitar entidades) → [[14 - Introducción a XXE|XXE]].

<mark style="background: #8000E1A6;">El mapa mental de una auditoría Spring: ¿hay binding a entidades? ¿llega input a SpEL? ¿actuators expuestos? ¿deserializadores con gadgets?</mark> Cuatro preguntas que cubren el 80% de la superficie crítica.

> [!warning]+ Spring Security: el control de acceso también es código
> Los `SecurityFilterChain`/`antMatchers` se evalúan **en orden**; una regla `permitAll()` mal colocada o un patrón que no cubre una variante de ruta (`/admin` vs `/admin/`) abre bypass de autorización. Y la *method security* (`@PreAuthorize`) sólo protege si está activada y el método es interceptable (no `private`, no auto-invocación). Léelo como lo que es: lógica de autorización implementada en configuración.

> [!info]+ Fuentes
> - [Spring — CVE-2022-22965 (Spring4Shell) advisory](https://spring.io/security/cve-2022-22965)
> - [PortSwigger — Server-side template injection (SpEL)](https://portswigger.net/web-security/server-side-template-injection) · [Spring Boot Actuator docs](https://docs.spring.io/spring-boot/reference/actuator/endpoints.html)
