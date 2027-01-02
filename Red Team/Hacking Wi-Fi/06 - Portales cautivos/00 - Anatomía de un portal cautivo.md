---
tags:
  - Wi-Fi/Portales-Cautivos
  - Pentesting/Enumeracion
  - Tipo/Introduccion
Descripción: "Dónde vive de verdad el control de acceso de un portal cautivo, por qué casi siempre es la MAC, y el mapa de las seis familias de bypass"
Fecha de actualización: 2026-12-16
Nota previa: 
Nota siguiente: "[[01 - Reconocimiento del jardín vallado]]"
Area: "[[Portales cautivos.base|Portales cautivos]]"
---

Un portal cautivo no es una página web: <mark style="background: #ADCCFFA6;">es una regla de cortafuegos con una página web delante</mark>. El formulario que ve el usuario sólo sirve para que algo, en otro sitio, añada su dirección a una lista de permitidos. Atacar el portal es casi siempre atacar esa lista, no el formulario.

Confundir las dos cosas es por lo que mucha gente pierde horas buscando SQLi en un login que no decide nada.

# Dónde está el control

```mermaid
graph TD
    A["Cliente se asocia<br/>(red abierta u OWE)"] --> B["Recibe IP por DHCP"]
    B --> C{"¿Su MAC está en<br/>la lista de permitidos?"}
    C -->|No| D["Todo el tráfico se<br/>redirige al portal"]
    C -->|Sí| E["Tráfico libre<br/>hacia Internet"]
    D --> F["El usuario se autentica"]
    F --> G["El NAS añade su MAC<br/>a la lista"]
    G --> E
```

<mark style="background: #FFB86CA6;">El identificador de la sesión autorizada es, en el 90 % de los despliegues, la **dirección MAC**</mark>, a veces con la IP como refuerzo. Eso tiene una consecuencia inmediata: la autorización no está ligada a ninguna credencial ni a ninguna clave, sino a un identificador de capa 2 que cualquiera puede copiar.

| Modelo de control | Dónde se aplica | Qué identifica la sesión |
| ----------------- | --------------- | ------------------------ |
| **UAM / portal externo** | El NAS (AP o controlador) | MAC, a veces MAC + IP |
| RADIUS con *Change of Authorization* | El NAS, ordenado por el RADIUS | MAC + atributos de sesión |
| Portal del propio router doméstico | `iptables` del router | MAC o IP |
| 802.1X con *guest VLAN* | El conmutador | Puerto + MAC |

La familia UAM (*Universal Access Method*) es la habitual en hoteles, aeropuertos y cafeterías: el AP redirige a un portal, el portal habla con un RADIUS y éste ordena al NAS que abra el paso. <mark style="background: #8000E1A6;">El portal y el que aplica la regla son procesos distintos, en máquinas distintas, y la confianza entre ambos es el punto débil del diseño</mark>.

# El jardín vallado

Ningún portal puede bloquear *todo* antes de autenticar, porque entonces el portal mismo sería inalcanzable. Siempre hay un conjunto de destinos permitidos —el **walled garden**— y ahí está la superficie:

| Siempre permitido | Por qué |
| ----------------- | ------- |
| **DNS (53/udp)** | Hace falta para resolver el nombre del portal |
| El host del portal (80/443) | Obvio |
| Pasarelas de pago | Si el acceso es de pago |
| URL de detección de portal cautivo | Para que el cliente sepa que hay portal |
| A veces: NTP, el DNS del operador, CDN del portal | Descuido de configuración |

<mark style="background: #FF5582A6;">El DNS permitido sin restricción es el agujero estructural</mark>: no se puede cerrar sin romper el portal, y permite sacar datos arbitrarios a un servidor controlado por el atacante. Es la base del túnel DNS → [[04 - Túneles sobre lo que el portal deja pasar]].

# Las seis familias de bypass

```mermaid
graph LR
    A["Bypass de portal"] --> B["1· Suplantar a<br/>alguien autorizado"]
    A --> C["2· Tunelizar por<br/>lo permitido"]
    A --> D["3· Romper la<br/>aplicación del portal"]
    A --> E["4· Secuestrar la<br/>sesión de un cliente"]
    A --> F["5· Montar tu propio<br/>portal (evil twin)"]
    A --> G["6· Abusar de la lógica<br/>del propio NAS"]
```

| Familia | Esfuerzo | Fiabilidad | Nota |
| ------- | -------- | ---------- | ---- |
| **1 · Suplantación de MAC** | Muy bajo | **Alta** | [[02 - Suplantación de MAC de un cliente autorizado]] |
| **2 · Túneles DNS/ICMP** | Medio | Alta, lento | [[04 - Túneles sobre lo que el portal deja pasar]] |
| **3 · Ataque a la aplicación** | Variable | Variable | [[05 - Ataques directos a la aplicación del portal]] |
| **4 · Secuestro de cliente** | Medio | Media; ruidoso | [[03 - Secuestro de la sesión de un cliente]] |
| **5 · Evil twin** | Alto | Alta, pero cambia el objetivo | [[06 - Evil twin contra una red con portal]] |
| **6 · Lógica del NAS** | Bajo | Baja, pero gratis probar | Ver abajo |

<mark style="background: #FFB8EBA6;">La familia 1 es la primera que hay que probar siempre</mark>, porque cuesta dos comandos y funciona en la mayoría de los despliegues comerciales. Las demás sólo tienen sentido cuando ésa falla.

# Familia 6: lo que se prueba en cinco minutos

Antes de montar nada, conviene agotar los fallos de lógica. Son gratis y a veces resuelven el problema:

| Prueba | Qué revela |
| ------ | ---------- |
| Navegar directamente a una **IP** en vez de un nombre | Si el filtro es por DNS y no por IP |
| Cambiar la MAC y pedir IP de nuevo | Si la sesión se cuenta por MAC sin más |
| Probar IPv6 | <mark style="background: #FF5582A6;">Si el portal sólo filtra IPv4</mark> |
| Enviar tráfico a puertos no-HTTP | Si sólo se intercepta el 80/443 |
| Usar un DNS externo (`@1.1.1.1`) | Si el 53 está abierto hacia fuera |
| Pedir una segunda IP por DHCP | Si hay límite de sesiones y es eludible |

La tercera es la más rentable de todas y la que más se pasa por alto: <mark style="background: #8000E1A6;">muchos portales se implementaron antes de que IPv6 fuera habitual y sólo aplican reglas sobre IPv4</mark>. Si la red reparte direcciones IPv6 y hay conectividad nativa, el portal no está interceptando nada.

```shell-session
$ ip -6 addr show dev wlan0
$ ping6 -c 3 2606:4700:4700::1111
$ curl -6 -s https://ifconfig.co
```

Si eso responde sin haber tocado el portal, el bypass está hecho y el hallazgo escrito.

# Lo que este sub-tema no cubre

Hay dos cosas que se confunden con esto y están en otro sitio:

- **Montar** un portal para hacer phishing es el ataque contrario: ahí el portal es tuyo → [[07 - Portales hostiles y entrega de carga]].
- **Tunelizar como evasión de perímetro** en general (egress filtering, C2 por DNS) es una disciplina propia → [[03 - Egress filtering - por dónde se sale]]. Aquí sólo se cubre lo específico del portal.

El reconocimiento inicial de la red de invitados, y el salto desde ella hacia la red corporativa, están en [[02 - Redes guest y portales cautivos]].

# Cómo se recorre

1. **Mapear el jardín vallado**: [[01 - Reconocimiento del jardín vallado]].
2. **Probar lo barato**: suplantación de MAC, [[02 - Suplantación de MAC de un cliente autorizado]].
3. **Si hay que insistir**: [[03 - Secuestro de la sesión de un cliente]] y [[04 - Túneles sobre lo que el portal deja pasar]].
4. **Si el portal es una aplicación web mal hecha**: [[05 - Ataques directos a la aplicación del portal]].
5. **Lo que se ve y con qué se hace**: [[07 - Detección y evasión en redes con portal]], [[08 - Arsenal del bypass de portales]].
6. **El procedimiento completo, para usarlo en campo**: [[09 - Playbook del bypass de portales cautivos]].

> [!info]+ Fuentes de esta nota
> El modelo UAM y la separación entre portal y NAS están descritos en la documentación de CoovaChilli y en el [RFC 8910](https://www.rfc-editor.org/rfc/rfc8910.html) (*Captive-Portal Identification in DHCP and RA*) y el [RFC 8908](https://www.rfc-editor.org/rfc/rfc8908.html) (*Captive Portal API*), que son el intento del IETF de estandarizar lo que hasta entonces era un apaño por fabricante. *Change of Authorization* de RADIUS: [RFC 5176](https://www.rfc-editor.org/rfc/rfc5176.html).
