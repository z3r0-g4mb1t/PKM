---
tags:
  - Web/Red-Team
  - Tomcat
  - Pentesting/Explotacion
  - Tipo/Deteccion
Descripción: "Qué registra Tomcat de cada fase del ataque, qué detecta el defensor con esos datos y qué margen real de evasión queda"
Fecha de actualización: 2026-12-14
Nota previa: "[[01 - Ataques a Tomcat]]"
Nota siguiente: "[[03 - Arsenal de herramientas para Tomcat]]"
Area: "[[Common Applications.base|Common Applications]]"
---

Tomcat es ruidoso por diseño: registra accesos, despliegues y errores en ficheros distintos, y el despliegue de una aplicación deja un rastro que no se puede borrar sin tocar el disco. <mark style="background: #ADCCFFA6;">Entender ese rastro sirve a los dos lados</mark>: al defensor le da la detección, y al operador le dice qué se puede evadir y qué no — que es, sobre todo, lo segundo.

# Dónde queda cada cosa

| Fichero en `logs/` | Qué registra |
| - | - |
| `localhost_access_log.<fecha>.txt` | Cada petición: IP, método, ruta, código, bytes |
| `catalina.out` / `catalina.<fecha>.log` | <mark style="background: #FF5582A6;">Arranque, despliegues, *undeploys* y excepciones</mark> |
| `manager.<fecha>.log` | Operaciones del manager, con el usuario que las hizo |
| `host-manager.<fecha>.log` | Alta y baja de hosts virtuales |
| `localhost.<fecha>.log` | Errores de la aplicación |

El fichero que decide todo es `manager.log`: <mark style="background: #FFB86CA6;">registra cada despliegue con el nombre de usuario autenticado y la aplicación desplegada</mark>, lo que convierte un `.war` subido en un evento con autor, hora y nombre.

# La detección, por fase

## Fuerza bruta del manager

Patrón en `localhost_access_log`: decenas o cientos de `GET /manager/html` con código **401** desde una misma IP en pocos segundos. Es la detección más trivial que existe, y por eso casi todos los SIEM la tienen.

```text
10.10.14.15 - tomcat [14/Dec/2026:11:02:13] "GET /manager/html HTTP/1.1" 401 2473
10.10.14.15 - admin  [14/Dec/2026:11:02:13] "GET /manager/html HTTP/1.1" 401 2473
```

<mark style="background: #8000E1A6;">Fíjate en que el usuario probado aparece en el log</mark> (tercer campo del formato combinado): el defensor no solo ve que hubo fuerza bruta, sino exactamente qué usuarios se intentaron, lo que distingue un escáner genérico de alguien con una lista dirigida.

**Margen de evasión**: muy poco. El código 401 es inevitable, la autenticación es Basic y no hay forma de probar una credencial sin generar una petición. Lo único que se puede modular es el **ritmo** (un intento cada varios minutos cae por debajo de la mayoría de umbrales) y el **orden** (probar primero los cinco pares que de verdad funcionan, en lugar de un diccionario de mil). Reducir de mil intentos a cinco no es una técnica de evasión: es hacer el trabajo con criterio, y tiene el mismo efecto.

## Despliegue de una aplicación

En `catalina.out` y `manager.log`:

```text
INFO [http-nio-8080-exec-7] o.a.c.startup.HostConfig.deployWAR Deploying web application archive [/opt/tomcat/webapps/backup.war]
INFO [http-nio-8080-exec-7] o.a.c.startup.HostConfig.deployWAR Deployment of web application archive [backup.war] has finished in [412] ms
```

Además queda en disco: el `.war` en `webapps/`, el directorio extraído junto a él, y las clases compiladas de cualquier JSP bajo `work/Catalina/localhost/<app>/`.

> [!danger]+
> <mark style="background: #FF5582A6;">El *undeploy* desde el manager no borra el directorio `work/`</mark>. Las clases Java compiladas a partir de la JSP se quedan ahí, con su nombre derivado del fichero original (`cmd_jsp.java` y `cmd_jsp.class`), y son evidencia directa y legible del código que se ejecutó. En un engagement con entregable forense, eso es exactamente lo que el cliente va a encontrar.
>
> Quien limpia de verdad borra las tres cosas: el `.war`, el directorio desplegado y el correspondiente bajo `work/`. Y lo documenta, porque borrar rastro en el sistema de un cliente sin registrarlo en el informe es un problema distinto.

## Procesos hijo

La detección más fiable y la que no depende de ningún log de Tomcat: <mark style="background: #FFB86CA6;">un proceso `sh`, `bash`, `cmd.exe` o `powershell.exe` cuyo padre es el proceso `java` de Tomcat</mark>. Un contenedor de servlets no ejecuta intérpretes de comandos durante su operación normal, así que la regla tiene prácticamente cero falsos positivos y la lleva cualquier EDR de serie.

No hay evasión real para esto desde una web shell que ejecuta comandos. Las alternativas son no ejecutar comandos —leer ficheros y consultar bases de datos desde la propia JVM, sin salir a un intérprete— o aceptar que la detección va a ocurrir, que en un pentest declarado es lo normal.

## Ghostcat y el AJP

Las peticiones AJP **no pasan por `localhost_access_log`** del conector HTTP, lo que explica por qué se percibe como sigiloso. Pero sí dejan rastro:

- Los accesos quedan registrados si hay un `AccessLogValve` a nivel de `Engine` en lugar de a nivel de `Host`.
- Una petición AJP mal formada genera excepciones en `catalina.out`.
- A nivel de red es inconfundible: tráfico binario al 8009 desde una IP que no es la del proxy inverso. <mark style="background: #8000E1A6;">Si el 8009 solo debería hablar con el balanceador, cualquier otra IP es una alerta sin ambigüedad</mark>.

La defensa real no es detectar Ghostcat: es que el 8009 no sea alcanzable. Con `address="127.0.0.1"` o `secretRequired="true"` en el conector —obligatorio desde las versiones corregidas— el vector desaparece.

# Lo que el defensor debería tener

> [!important]+
> La lista corta, por orden de rendimiento:
>
> 1. **Alerta por N× 401 en `/manager/*`** desde una IP en una ventana corta. Trivial de implementar, cubre el vector número uno.
> 2. **Alerta por cualquier línea `deployWAR` o `deployDescriptor`** en `catalina.out` fuera de la ventana de despliegue autorizada. Un despliegue es un evento raro y planificado: cualquiera no planificado es un incidente.
> 3. **Proceso hijo de la JVM que sea un intérprete.** La regla de mayor valor y la que menos ruido genera.
> 4. **Escritura en `webapps/` por un proceso que no sea el instalador.** Complementa la 2 para los despliegues que no pasan por el manager.
> 5. **Conexiones al 8009 y al 8005 desde fuera de la lista blanca.**
>
> <mark style="background: #ADCCFFA6;">Las cinco se construyen con los logs que Tomcat ya escribe</mark> y con telemetría de proceso estándar. No hace falta ningún producto específico, y precisamente por eso la ausencia de estas alertas en un entorno es un hallazgo de configuración que merece ir en el informe.

# La conclusión honesta sobre la evasión

> [!warning]+
> Tomcat no es un objetivo donde la evasión sea el eje. <mark style="background: #FF5582A6;">Desplegar una aplicación es una operación administrativa registrada por diseño, con usuario y marca de tiempo</mark>, y ningún truco de codificación cambia eso.
>
> Lo que sí está en tu mano: **minimizar el número de operaciones** (cinco credenciales en vez de mil, un despliegue en vez de cuatro), **limitar el tiempo de exposición** (desplegar, obtener lo necesario, retirar) y **limpiar las tres ubicaciones**. Eso es higiene operativa, no evasión, y es lo que distingue a un operador de alguien que deja un `cmd.jsp` accesible sin autenticación en `webapps/` de un cliente durante meses.

Las herramientas de cada fase, con el criterio de cuándo usar cada una, en [[03 - Arsenal de herramientas para Tomcat]].

> [!info]+ Fuentes
> - [Apache Tomcat — Logging](https://tomcat.apache.org/tomcat-9.0-doc/logging.html) (ficheros de log y su contenido) · [Valves — `AccessLogValve`](https://tomcat.apache.org/tomcat-9.0-doc/config/valve.html) (formato combinado y niveles `Engine`/`Host`) · [Manager App HOW-TO](https://tomcat.apache.org/tomcat-9.0-doc/manager-howto.html) · [Security Considerations](https://tomcat.apache.org/tomcat-9.0-doc/security-howto.html) (recomendaciones oficiales sobre el conector AJP, el puerto de shutdown y las aplicaciones de ejemplo).
> - [Apache Tomcat — AJP Connector](https://tomcat.apache.org/tomcat-9.0-doc/config/ajp.html) para `address` y `secretRequired`.
> - Consultado 2026-12-14.
