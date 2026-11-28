---
tags:
  - Redes
  - Protocolos
Descripción: "IPMI de 0: gestión out-of-band del hardware vía el BMC (un ordenador aparte en la placa), por qué controlarlo es controlar el servidor, y el fallo RAKP de diseño"
Fecha de actualización: 2026-11-28
Area: "[[Protocolos de red.base|Protocolos de red]]"
---
---

<mark style="background: #ADCCFFA6;">`IPMI` (*Intelligent Platform Management Interface*) es un estándar de gestión de hardware **out-of-band**</mark>: permite administrar un servidor —encenderlo, reinstalarlo, ver su pantalla— **por debajo** del sistema operativo, a través de una conexión de red directa al hardware. Funciona aunque el host esté apagado, colgado o sin SO instalado.

# El BMC: un ordenador dentro del ordenador

IPMI lo implementa el **`BMC`** (*Baseboard Management Controller*), y entender qué es el BMC es la clave: <mark style="background: #FFB86CA6;">es un microcontrolador embebido en la placa base con su **propia CPU, memoria, NIC y sistema operativo** (normalmente un Linux reducido), alimentado en *standby* siempre que la placa tenga corriente</mark>, aunque el servidor esté "apagado". Corre de forma totalmente independiente del host: tiene su propia dirección IP y su propio stack de red.

Los productos comerciales que lo exponen son omnipresentes en datacenter:

- **Dell iDRAC**, **HPE iLO**, **Supermicro IPMI/BMC**, IBM/Lenovo IMM.
- Suelen ofrecer, además del IPMI binario, una **interfaz web** (HTTPS), **consola KVM** (ver y controlar la pantalla/teclado remotos), **medios virtuales** (montar una ISO remota como si fuera un CD físico) y **Serial-over-LAN**.

# Puerto y "superficie"

- **`UDP 623`** — el servicio IPMI (sobre RMCP/ASF).
- **`TCP 443`/otros** — la interfaz web de gestión del BMC.

# Por qué es un objetivo crítico

<mark style="background: #FFB86CA6;">Controlar el BMC es controlar el hardware por debajo del SO</mark>, y de ahí el SO entero:

- **Acceso total al host**: montar una ISO por medios virtuales y arrancar de ella, resetear la contraseña del SO, leer/escribir el disco, abrir la consola KVM.
- **Persistencia extrema**: un *implante* en el firmware del BMC <mark style="background: #8000E1A6;">sobrevive al formateo y la reinstalación del SO</mark> — vive por debajo. Es de los sitios más difíciles de desalojar.
- **Casi nunca se parchea**: el firmware del BMC se olvida; arrastra vulnerabilidades históricas durante años.
- **Credenciales por defecto**: Supermicro `ADMIN/ADMIN`, Dell iDRAC `root/calvin`.
- **Fallo de diseño del propio protocolo**: IPMI 2.0 filtra un hash de contraseña **sin autenticación** (abajo).

# El fallo RAKP (de diseño, no de fabricante)

El talón de Aquiles. Para autenticar, IPMI 2.0 usa el intercambio **RAKP** (*Remote Authenticated Key-Exchange Protocol*). El problema: <mark style="background: #FF5582A6;">durante el *handshake*, y **antes** de que el cliente demuestre quién es, el BMC devuelve un **HMAC calculado sobre el hash de la contraseña** del usuario</mark>, salado con valores que el atacante conoce (porque los ha enviado él). Cualquiera que inicie el handshake con un nombre de usuario válido recibe ese HMAC y lo **crackea offline** para recuperar la contraseña. No es un bug de iDRAC o iLO: está en la **especificación IPMI 2.0** ([CVE-2013-4786](https://nvd.nist.gov/vuln/detail/CVE-2013-4786)), así que afecta a casi todos los BMC.

A eso se suma **Cipher 0**: algunos BMC aceptan el *cipher suite* `0`, que **desactiva la autenticación** por completo → acceso con cualquier contraseña.

# Relevancia ofensiva

Comprometer un IPMI = comprometer el servidor a nivel hardware, y por tanto su SO, con persistencia por debajo del disco. La extracción de hashes (RAKP), el *cipher 0* y las credenciales por defecto se tratan en [[14 - IPMI|Footprinting de IPMI]].

> [!info]+ Fuentes
> - Especificación **IPMI v2.0** (Intel/Dell/HP/NEC) y [CVE-2013-4786](https://nvd.nist.gov/vuln/detail/CVE-2013-4786) (RAKP hash disclosure).
> - Dan Farmer, *[A Penetration Tester's Guide to IPMI and BMCs](http://fish2.com/ipmi/)* — el análisis de referencia de las debilidades de IPMI.
