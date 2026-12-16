---
tags:
  - Web/Red-Team
  - Jenkins
  - Pentesting/Explotacion
  - Tipo/Deteccion
Descripción: "El log de auditoría que Jenkins no trae de serie, lo que sí queda registrado de cada acción y por qué un pipeline es el mejor escondite"
Fecha de actualización: 2026-12-14
Nota previa: "[[01 - Ataques a Jenkins]]"
Nota siguiente: "[[03 - Arsenal de herramientas para Jenkins]]"
Area: "[[Common Applications.base|Common Applications]]"
---

La situación de partida es distinta a la de [[02 - Detección y evasión en Tomcat|Tomcat]]: <mark style="background: #FF5582A6;">Jenkins **no registra** quién hace qué, de serie</mark>. El registro de auditoría es un plugin opcional (*Audit Trail*), y en la mayoría de las instancias no está instalado. Eso cambia el equilibrio por completo, y también explica por qué tantos compromisos de CI/CD se descubren meses después.

# Lo que sí queda, sin plugins

| Fuente | Qué contiene |
| - | - |
| `jenkins.log` / `journalctl -u jenkins` | Arranque, errores, excepciones de plugins |
| El log de cada *build* (`builds/<n>/log`) | <mark style="background: #FFB86CA6;">La salida completa de lo que ejecutó el trabajo</mark> |
| `jobs/<nombre>/config.xml` | La configuración **actual**, con su `<command>` o script de pipeline |
| `config.xml` en la raíz | Matriz de permisos y configuración global |
| El log del proxy inverso o del balanceador | Las peticiones HTTP, si hay uno delante |
| Telemetría de proceso del host | Procesos hijo de la JVM |

> [!important]+
> Hay una asimetría importante aquí: <mark style="background: #8000E1A6;">el log de un *build* guarda la salida de los comandos, pero la consola de scripts no guarda nada</mark>. Un Groovy ejecutado en `/script` deja, como mucho, una línea en `jenkins.log` si lanzó una excepción. La consola de scripts es, de hecho, la acción administrativa menos auditada de todo el producto.
>
> Lo que sí lo delata es la capa de abajo: cualquier comando ejecutado desde Groovy crea un proceso hijo de la JVM, y esa es la detección que no se evade.

# Las detecciones que de verdad funcionan

## Procesos hijo de la JVM de Jenkins

Igual que en Tomcat, pero con un matiz que la hace más difícil: <mark style="background: #FFB8EBA6;">Jenkins **sí** lanza intérpretes de comandos en su operación normal</mark>, porque eso es exactamente lo que hace un pipeline con un paso `sh` o `bat`.

La regla ingenua "proceso java lanza bash → alerta" genera cientos de falsos positivos al día. Las que funcionan son más finas:

- Un proceso hijo **fuera de la ventana de los builds** conocidos (correlacionando con la cola de trabajos).
- Un hijo cuyo comando no se parece a ningún paso de ningún `config.xml` del servidor.
- Un hijo que abre una **conexión de red saliente** a una IP que no es ningún artefacto conocido.
- Un hijo que es `java` ejecutando algo descargado, o un binario en `/tmp`.

## Cambios en la configuración de trabajos

`jobs/<nombre>/config.xml` guarda la configuración actual, no el histórico — pero Jenkins mantiene un *Job Config History* si el plugin correspondiente está instalado, y en cualquier caso el fichero tiene marca de tiempo de modificación.

<mark style="background: #FF5582A6;">Un `config.xml` modificado fuera de un cambio registrado en el control de versiones es un indicador de altísima fidelidad</mark>: en una organización madura, la configuración de los pipelines se gestiona como código, y una edición directa en el servidor no debería ocurrir nunca.

## Uso del almacén de credenciales

Cada vez que un build usa una credencial, el plugin registra en el log del build que la inyectó (con el valor enmascarado como `****`). Una credencial que aparece usada por un trabajo que normalmente no la usa es una señal fuerte.

## Autenticación y el CLI

- Un pico de peticiones a `/login` con 401, igual que en cualquier aplicación.
- <mark style="background: #FFB86CA6;">Peticiones al endpoint del CLI (`/cli`) desde una IP que no es de administración</mark>, que es la firma de CVE-2024-23897 y de cualquier intento con el cliente de línea de comandos.
- Creación de un **token de API** para un usuario: queda en el `config.xml` de ese usuario y es un mecanismo de persistencia clásico, porque sobrevive al cambio de contraseña.

# Dónde sí hay margen

> [!warning]+
> A diferencia de Tomcat, en Jenkins sí existe un escondite real, y conviene conocerlo por el lado defensivo: <mark style="background: #8000E1A6;">un paso añadido a un pipeline existente es indistinguible de la actividad legítima</mark>. El trabajo se ejecuta a su hora habitual, con su usuario habitual, lanzando los procesos que siempre lanza, y el log del build es el que nadie lee porque siempre dice lo mismo.
>
> Eso es exactamente lo que hacen los compromisos de cadena de suministro, y es la razón de que la configuración de pipelines deba vivir en control de versiones (`Jenkinsfile` en el repositorio, no editable desde la interfaz) y de que los permisos `Job/Configure` deban estar tan restringidos como `Overall/Administer`.
>
> En un engagement, usar esa vía exige documentarla con precisión milimétrica: qué trabajo, qué paso, a qué hora, y revertido cuándo. Un paso de pipeline olvidado en un servidor de CI de un cliente es un incidente que has creado tú.

# La lista para el defensor

> [!important]+
> Por orden de rendimiento, y todas implementables con lo que ya hay:
>
> 1. **Instalar el plugin *Audit Trail*** y enviarlo al SIEM. Es el primer paso y casi nadie lo da: sin él, no hay forma de saber quién hizo qué.
> 2. **Alerta por acceso a `/script`**, con cualquier código de respuesta. Es una acción administrativa que debería ocurrir casi nunca.
> 3. **Alerta por modificación de cualquier `config.xml`** fuera de un despliegue de configuración-como-código.
> 4. **Alerta por creación de tokens de API** y por alta de usuarios.
> 5. **Revisar la matriz de permisos de `Anonymous` y `Authenticated`** — no es detección, es cerrar la puerta por la que se entra en [[00 - Descubrimiento y enumeración de Jenkins|la mayoría de los casos]].
> 6. **Jenkins no corre como `root` ni como `SYSTEM`.** Tampoco es detección, pero convierte un compromiso total en uno acotado.
>
> <mark style="background: #ADCCFFA6;">Las dos últimas valen más que las cuatro primeras</mark>, y son las que se encuentran sin hacer en casi todos los entornos.

Las herramientas de cada fase, en [[03 - Arsenal de herramientas para Jenkins]].

> [!info]+ Fuentes
> - [Jenkins — Audit Trail plugin](https://plugins.jenkins.io/audit-trail/) (el registro de auditoría es opcional y no viene instalado) · [Job Config History plugin](https://plugins.jenkins.io/jobConfigHistory/) · [Logging](https://www.jenkins.io/doc/book/system-administration/viewing-logs/) · [Script Console](https://www.jenkins.io/doc/book/managing/script-console/) · [Managing Security](https://www.jenkins.io/doc/book/security/managing-security/) (matriz de permisos y recomendaciones).
> - [Jenkins — Pipeline as code / `Jenkinsfile`](https://www.jenkins.io/doc/book/pipeline/jenkinsfile/) para la recomendación de gestionar la configuración en control de versiones.
> - Consultado 2026-12-14.
