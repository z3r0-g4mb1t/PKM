---
tags:
  - Web/Red-Team
  - Splunk
  - Pentesting/Explotacion
  - Tipo/Deteccion
Descripción: "La ironía operativa: Splunk se indexa a sí mismo en _internal y _audit, así que atacarlo genera los eventos que el SOC ya está mirando"
Fecha de actualización: 2026-12-14
Nota previa: "[[01 - Ataques a Splunk]]"
Nota siguiente: "[[03 - Arsenal de herramientas para Splunk]]"
Area: "[[Common Applications.base|Common Applications]]"
---

Splunk tiene una propiedad que ninguna de las otras aplicaciones de este tema comparte: <mark style="background: #FF5582A6;">se indexa a sí mismo</mark>. Toda su actividad —búsquedas, cambios de configuración, autenticaciones, instalación de aplicaciones— entra en índices internos que están ahí por defecto, consultables, y que el SOC ya tiene delante.

Atacar el SIEM es, literalmente, generar eventos en el SIEM.

# Los índices internos

| Índice | Qué registra |
| - | - |
| `_internal` | Los logs del propio Splunk: `splunkd.log`, `audit`, acceso web |
| `_audit` | <mark style="background: #FFB86CA6;">Auditoría: quién buscó qué, quién cambió qué configuración, logins</mark> |
| `_introspection` | Uso de recursos: CPU, memoria, E/S por proceso |
| `_telemetry` | Telemetría de uso de la instalación |

Las consultas que un analista lanza sobre esto son triviales de escribir y están en toda la documentación:

```text
index=_audit action=login_attempt info=failed | stats count by user, src
index=_audit action=search | search search="*| rest*" OR search="*outputlookup*"
index=_internal sourcetype=splunkd_access uri_path="/modules/messaging/*"
index=_internal source=*splunkd.log* component=ApplicationUpdater OR component=InstalledApps
```

> [!danger]+
> La segunda línea es la que conviene interiorizar: <mark style="background: #8000E1A6;">`_audit` guarda el **texto completo** de cada búsqueda ejecutada, con su usuario y su marca de tiempo</mark>. Un `| rest /services/saved/searches` para enumerar las detecciones queda registrado como ese texto exacto, atribuido a tu sesión.
>
> Dicho de otro modo: la consulta con la que averiguas qué detecta el SOC es, ella misma, un evento de detección. No hay forma de leer las reglas sin dejar constancia de que las leíste.

# La detección, por fase

## Autenticación

`index=_audit action=login_attempt info=failed` con un recuento por usuario y origen. Igual que en cualquier aplicación, pero aquí el analista no tiene que configurar nada: el dato ya está indexado y el panel suele venir hecho.

<mark style="background: #FFB8EBA6;">La excepción es el caso de la licencia Free</mark>: sin autenticación no hay eventos de login, así que un acceso a un Splunk Free no genera **ninguna** alerta de autenticación. Es coherente, y es otra razón por la que esas instancias se comprometen sin que nadie se entere.

## Instalación de una aplicación

```text
index=_internal source=*splunkd.log* ("Installing app" OR component=ApplicationUpdater)
index=_audit action=edit_app
```

Queda en `splunkd.log`, en `_audit` y en el sistema de ficheros (`$SPLUNK_HOME/etc/apps/<nombre>/`). <mark style="background: #FF5582A6;">Y sigue ejecutándose</mark>: un `inputs.conf` con `interval = 10` lanza el script cada diez segundos, indefinidamente, lo que significa un proceso nuevo cada diez segundos en la telemetría del host.

Ese es el punto: el vector de la nota anterior no es sigiloso ni pretende serlo. Es **fiable**, que es otra cosa.

## Ejecución de scripts

Los *scripted inputs* aparecen en `_introspection` como procesos hijo del proceso `splunkd`, con su línea de comandos. Y en el host, la misma regla que en Tomcat y Jenkins: un intérprete cuyo padre es `splunkd`.

Aquí la asimetría juega **a favor del defensor**: a diferencia de Jenkins, <mark style="background: #ADCCFFA6;">Splunk no debería estar lanzando intérpretes de comandos de forma rutinaria</mark>. Los scripted inputs legítimos existen, pero son pocos, conocidos y fijos. Un `powershell.exe -exec bypass -w hidden` como hijo de `splunkd` no tiene lectura inocente posible.

## El deployment server

Si la aplicación se coloca en `deployment-apps`, el rastro se multiplica: cada *forwarder* registra la descarga y la activación de la aplicación nueva, y eso aparece en el `_internal` del propio Splunk desde decenas de hosts a la vez.

> [!warning]+
> <mark style="background: #FF5582A6;">Esa es la acción de mayor impacto y de mayor riesgo de todo el tema</mark>. Distribuir una aplicación a todos los *forwarders* de una organización es, operativamente, un despliegue masivo no autorizado: afecta a decenas o cientos de hosts simultáneamente, genera una oleada de eventos y, si algo sale mal, puede degradar la recogida de logs de toda la empresa.
>
> En un engagement se documenta como capacidad demostrada —"con este acceso se podría desplegar código en los N hosts listados"— y no se ejecuta sin autorización explícita y por escrito. Demostrar el acceso al `deployment-apps` y listar los clientes (`| rest /services/deployment/server/clients`) prueba el impacto sin provocarlo.

# Lo que el defensor debería tener

> [!important]+
> Lo interesante de Splunk es que las detecciones se escriben **en el propio Splunk**, así que el coste de implementarlas es casi cero:
>
> 1. **Alerta por instalación o modificación de cualquier aplicación** (`component=ApplicationUpdater`, `action=edit_app`). Un evento raro y planificado.
> 2. **Alerta por creación o cambio de *scripted inputs*** en `inputs.conf`.
> 3. **Alerta por procesos hijo de `splunkd`** que sean intérpretes, desde la telemetría del host.
> 4. **Alerta por búsquedas que contienen `| rest`, `| outputlookup` o `| script`** desde cuentas que no son de administración.
> 5. **Revisar el tipo de licencia**: una instancia en modo Free es una instancia sin autenticación. `| rest /services/licenser/groups` lo dice.
> 6. **Splunk no corre como `root` ni como `SYSTEM`**, y el 8089 no es alcanzable desde la red de usuarios.
>
> <mark style="background: #8000E1A6;">La 5 y la 6 son las que se encuentran sin hacer</mark>, y las dos son configuración, no detección: cierran la puerta en lugar de avisar de que alguien entró.

# La conclusión sobre la evasión

> [!warning]+
> No hay evasión significativa en Splunk, y conviene ser claro al respecto en lugar de prometerla. <mark style="background: #FF5582A6;">La plataforma registra su propia actividad por diseño y ese registro es su razón de ser</mark>: desactivarlo sería más ruidoso que la propia intrusión.
>
> Lo que queda es el mismo criterio que en el resto del tema: **menos acciones, mejor elegidas**. Enumerar con `| rest` lo imprescindible, no instalar una aplicación si una consulta basta, retirar lo desplegado, y documentar. Y asumir que todo lo que hagas va a estar en `_audit` con tu usuario al lado — lo cual, en un pentest declarado, es exactamente lo que se quiere: el cliente debería poder reconstruir tu actividad completa.

Las herramientas, en [[03 - Arsenal de herramientas para Splunk]].

> [!info]+ Fuentes
> - [Splunk — What Splunk logs about itself](https://docs.splunk.com/Documentation/Splunk/latest/Troubleshooting/WhatSplunklogsaboutitself) (índices `_internal`, `_audit`, `_introspection`) · [Audit Splunk activity](https://docs.splunk.com/Documentation/Splunk/latest/Security/Auditactivity) (el índice `_audit` registra búsquedas y cambios de configuración con usuario) · [Monitoring Console](https://docs.splunk.com/Documentation/Splunk/latest/DMC/DMCoverview).
> - [Splunk — Deployment server](https://docs.splunk.com/Documentation/Splunk/latest/Updating/Aboutdeploymentserver) y el endpoint [`deployment/server/clients`](https://docs.splunk.com/Documentation/Splunk/latest/RESTREF/RESTdeploy).
> - Consultado 2026-12-14.
