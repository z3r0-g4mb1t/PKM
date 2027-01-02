---
tags:
  - Wi-Fi/Portales-Cautivos
  - Evasion
  - Tipo/Deteccion
Descripción: "Qué registra un portal de cada cliente no autenticado, por qué el bypass por MAC es casi invisible y cuál de los ataques enciende todas las alarmas"
Fecha de actualización: 2026-12-16
Nota previa: "[[06 - Evil twin contra una red con portal]]"
Nota siguiente: "[[08 - Arsenal del bypass de portales]]"
Area: "[[Portales cautivos.base|Portales cautivos]]"
---

Un portal cautivo registra más de lo que parece: por diseño tiene que ver **todo** el tráfico de los clientes no autenticados, porque es quien lo intercepta. <mark style="background: #ADCCFFA6;">La cuestión no es si queda registro, sino si alguien lo mira</mark>, y la respuesta depende por completo del tipo de despliegue.

# Qué registra cada despliegue

| Despliegue | Qué guarda | ¿Lo revisa alguien? |
| ---------- | ---------- | ------------------- |
| Router de una cafetería | Casi nada; log circular en RAM | **No** |
| Appliance de hotel | Sesiones, MAC, consumo | Sólo si hay una queja |
| Controlador corporativo (Aruba, Meraki, Cisco) | Todo, con retención | **Sí**: va al SIEM |
| Portal con RADIUS + *accounting* | Inicio, fin, bytes, MAC, IP por sesión | Sí |

<mark style="background: #FFB86CA6;">Esa tabla es la que decide el perfil de ruido aceptable</mark>. Lo que es invisible en una cafetería es un ticket abierto en una red corporativa quince minutos después.

# Ruido por familia de ataque

```mermaid
graph TD
    A["Bypass de portal"] --> B["MAC de cliente ausente<br/>🟢 Casi invisible"]
    A --> C["MAC de cliente presente<br/>🟡 Bucle de reasociación"]
    A --> D["Túnel DNS<br/>🟠 Volumen anómalo"]
    A --> E["ARP poisoning<br/>🔴 Rompe a un usuario real"]
    A --> F["Ataque a la aplicación<br/>🔴 Logs del servidor web"]
    A --> G["Evil twin<br/>🔴 WIDS, si lo hay"]
```

| Ataque | Señal principal | Dónde aparece |
| ------ | --------------- | ------------- |
| **MAC de ausente** | Una sesión que "revive" tras desconectarse | Accounting de RADIUS, si se correlaciona |
| **MAC de presente** | Reasociaciones repetidas del mismo cliente | Logs del AP; quejas del usuario |
| **Túnel DNS** | <mark style="background: #FF5582A6;">Miles de consultas a un dominio desde un no autenticado</mark> | Log del resolvedor del portal |
| **Túnel ICMP** | ICMP con carga grande y sostenida hacia un host | Netflow, si existe |
| **ARP poisoning** | Respuestas ARP contradictorias; DAI si está activo | Conmutador, EDR del afectado |
| **Ataque a la app** | Peticiones malformadas, 500, rutas inexistentes | Log del servidor web del portal |
| **Evil twin** | SSID autorizado con BSSID desconocido | WIPS → [[10 - Detección y evasión del evil twin]] |

# Por qué la suplantación de MAC es tan limpia

No genera ninguna señal nueva: una MAC autorizada enviando tráfico es exactamente lo que el portal espera ver. <mark style="background: #8000E1A6;">La única anomalía posible es temporal —la sesión de un dispositivo que se fue sigue activa— y detectarla exige correlacionar la presencia física con la actividad de red</mark>, que casi ningún despliegue hace.

Lo que sí deja rastro, y hay que evitar:

| Error | Qué produce |
| ----- | ----------- |
| Copiar la MAC de un cliente **presente** | Bucle de expulsión mutua; muy visible |
| Pedir la misma IP que el dueño original | Conflicto de IP; el SO del afectado avisa |
| Cambiar de MAC muchas veces seguidas | Ráfaga de asociaciones desde una posición |
| Dejar el `hostname` del DHCP por defecto | `kali` en la lista de clientes del AP |

La última es el descuido clásico y se arregla en una línea:

```shell-session
$ sudo dhclient -v -H "iPhone-de-Ana" wlan0
```

Y para que la MAC no destaque, conviene además fijar el `client-id` de DHCP en vez de dejar que se derive de la MAC real:

```shell-session
$ sudo dhclient -v -i wlan0 -I "$(printf '\x01')$(printf '\x3c\x22\xfb\xa1\xb2\xc3')" wlan0
```

# Evasión del túnel DNS

Es el ataque con la firma más fuerte, y hay margen real de reducirla:

| Medida | Coste |
| ------ | ----- |
| Forzar `-Ttxt` en vez de `NULL`/`PRIVATE` | <mark style="background: #FFB8EBA6;">Menos de la mitad de ancho de banda</mark> |
| Dominio corto y plausible | Ninguno; mejora además el rendimiento |
| Bajar la tasa de *ping* con `-I` | Más latencia |
| No tunelizar nada voluminoso | Disciplina |
| Usar un resolvedor externo directamente | Salta el log del portal |

La última es la más eficaz y depende del reconocimiento: <mark style="background: #FF5582A6;">si el 53 está abierto hacia cualquier host, las consultas no pasan por el resolvedor del portal y no quedan en su registro</mark>. El detalle está en [[04 - Túneles sobre lo que el portal deja pasar]].

El tipo `NULL` merece insistencia: no tiene uso legítimo en una red de cliente, así que una sola consulta basta para una regla de detección. Cambiarlo es la primera medida, aunque cueste rendimiento.

# Lo que el defensor debería hacer

| Medida | Qué cierra | Coste de implantación |
| ------ | ---------- | --------------------- |
| **Resolver sólo el dominio del portal** | La familia de túneles DNS | Bajo |
| Caducar la sesión al desasociarse el cliente | La MAC de ausente | Bajo |
| Vincular sesión a MAC **+** IP | Parte de la suplantación | Bajo |
| **Aislamiento de clientes** en el AP | ARP poisoning y escucha interna | Bajo |
| **OWE** en la red de invitados | Escucha pasiva del aire | Medio |
| Portal **sólo por HTTPS** | Robo de cookie, y el clon | Medio |
| Limitar la tasa de DNS por cliente no autenticado | El túnel, aunque funcione | Medio |
| **Aislar la VLAN de invitados** de verdad | <mark style="background: #FFB86CA6;">El impacto real de todo lo anterior</mark> | Variable |
| WIPS con contención de rogues | El evil twin | Alto |

<mark style="background: #8000E1A6;">La octava es la única que convierte un hallazgo crítico en uno anecdótico</mark>. Si la red de invitados está realmente aislada —sin ruta hacia la corporativa, sin compartir el controlador, sin el AP en ambas VLAN sin segmentación— entonces saltarse el portal sólo da Internet gratis, que es un problema comercial y no de seguridad.

Ése es el orden correcto de las recomendaciones en el informe: **primero el aislamiento, después el portal**. Un portal inexpugnable sobre una red plana sigue siendo un riesgo crítico; un portal débil sobre una red bien segmentada no lo es.

# Lo que hay que escribir aunque no se pida

| Observación | Por qué va en el informe |
| ----------- | ------------------------ |
| El portal sólo identifica por MAC | Es la causa raíz de la mitad del repertorio |
| El DNS resuelve cualquier dominio sin autenticar | Canal de salida permanente |
| No hay aislamiento de clientes | Los invitados se atacan entre sí |
| El portal va por HTTP | Clonable y con cookie en claro |
| Las sesiones no caducan | Heredables indefinidamente |
| IPv6 sin filtrar | Bypass completo, severidad alta |

La última se omite casi siempre y es de las más graves: <mark style="background: #FF5582A6;">un control de acceso que sólo cubre IPv4 no es un control de acceso</mark>. Comprobarlo cuesta tres comandos → [[01 - Reconocimiento del jardín vallado]], y el reparto de ruido por familia está convertido en procedimiento en [[09 - Playbook del bypass de portales cautivos]].

> [!info]+ Fuentes de esta nota
> Opciones `-H`, `-i` e `-I` de `dhclient`, verificadas contra su página de manual. Tipos de consulta de `iodine` y su efecto en el rendimiento, del [README de `yarrick/iodine`](https://github.com/yarrick/iodine). *Accounting* de RADIUS y los atributos de sesión: [RFC 2866](https://www.rfc-editor.org/rfc/rfc2866.html). La utilidad del tipo `NULL` como firma de detección se deduce de que el [registro de tipos de recurso DNS de IANA](https://www.iana.org/assignments/dns-parameters/dns-parameters.xhtml) lo marca como obsoleto para uso general.
