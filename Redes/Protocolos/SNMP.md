---
tags:
  - Redes
  - Protocolos
Descripción: "SNMP de 0: modelo gestor/agente, operaciones PDU (Get/GetNext/GetBulk/Set/Trap), el árbol MIB/OID, community strings en claro y el modelo USM de v3"
Fecha de actualización: 2026-11-28
Area: "[[Protocolos de red.base|Protocolos de red]]"
---
---

<mark style="background: #ADCCFFA6;">`SNMP` (*Simple Network Management Protocol*) monitoriza y gestiona dispositivos de red</mark> —routers, switches, servidores, impresoras, IoT— y permite **cambiar su configuración** en remoto. Es omnipresente en cualquier infraestructura, y mal configurado es una de las fugas de información más brutales que existen.

# El modelo gestor/agente

SNMP tiene dos roles:

- El **gestor** (*NMS*, *Network Management Station*) — la consola que consulta y controla (Zabbix, PRTG, SolarWinds…).
- El **agente** — software en el dispositivo gestionado que responde a las consultas y expone sus datos.

La comunicación va sobre **`UDP 161`** (consultas del gestor al agente) y **`UDP 162`** (*traps*: avisos que el agente envía al gestor **sin que se los pidan**, p. ej. "se cayó una interfaz").

# Las operaciones (PDU)

Entender qué puede pedir SNMP explica qué se puede abusar:

| Operación | Qué hace | Interés ofensivo |
| - | - | - |
| `GET` | Lee **un** OID concreto | Consulta puntual |
| `GETNEXT` | Lee el **siguiente** OID del árbol | Base del `snmpwalk` (recorrer todo) |
| `GETBULK` (v2c+) | Lee **muchos** OIDs de golpe | `snmpbulkwalk`, mucho más rápido |
| `SET` | **Escribe** un OID | <mark style="background: #FF5582A6;">Con community RW, reconfigura el dispositivo</mark> |
| `TRAP`/`INFORM` | El agente avisa al gestor | Monitorización |

# MIB y OID: cómo se nombra la información

Esto es lo que hay que entender de 0. Toda la información que un agente expone está organizada en un árbol jerárquico:

- **`MIB`** (*Management Information Base*) — el "diccionario" que describe qué objetos se pueden consultar y qué significan. Hay MIBs estándar (comunes a todos) y MIBs de fabricante.
- **`OID`** (*Object Identifier*) — la **dirección** de cada nodo del árbol, en notación con puntos. Se lee de la raíz hacia abajo:

```text
1.3.6.1.2.1.1.1.0  =  iso.org.dod.internet.mgmt.mib-2.system.sysDescr.0
1.3.6.1.2.1.25.4.2.1.2  =  hrSWRunName   (nombres de procesos en ejecución)
1.3.6.1.4.1.<N>          =  enterprises.<fabricante>   (subárbol privado por vendor)
```

<mark style="background: #FFB86CA6;">Los OIDs de procesos son oro</mark>: `hrSWRunName` lista los programas y **`hrSWRunParameters` (`…25.4.2.1.5`) sus argumentos de línea de comandos** — donde a menudo hay contraseñas (`mysql -u root -pP@ss`), tokens y rutas. También hay OIDs para software instalado (→ CVEs), interfaces, tabla de rutas y cuentas.

# Versiones y seguridad

| Versión | Seguridad |
| - | - |
| `SNMPv1` | Sin cifrado; autenticación por *community string* en **texto plano**. |
| `SNMPv2c` | Igual de inseguro (community en claro), añade `GETBULK`. |
| `SNMPv3` | <mark style="background: #FFB8EBA6;">Modelo **USM**: autenticación y cifrado por usuario</mark>. |

## Community strings (v1/v2c): la "contraseña"

<mark style="background: #FF5582A6;">En v1/v2c la *community string* es **toda** la autenticación, y viaja en claro</mark>:

- **`public`** — por defecto, acceso de **lectura** (RO).
- **`private`** — por defecto, acceso de **lectura/escritura** (RW → reconfigurar el dispositivo con `SET`).

Que sigan en sus valores de fábrica es de los findings más comunes en infraestructura de red.

## El modelo USM de v3

SNMPv3 sustituye la community por **usuarios** con tres niveles de seguridad (*security level*):

- **`noAuthNoPriv`** — sin autenticación ni cifrado (sólo nombre de usuario).
- **`authNoPriv`** — autentica (HMAC-MD5/SHA) pero no cifra.
- **`authPriv`** — autentica **y** cifra (DES/AES).

v3 es seguro si se despliega bien, pero sigue permitiendo **enumerar usuarios** por respuesta diferencial (ver footprinting).

# Relevancia ofensiva

Un SNMP con community adivinable es una **fuga masiva**: procesos con sus argumentos (¡contraseñas!), software, usuarios, interfaces y rutas. Con `private`, además, se **reconfigura** el dispositivo (y se exfiltra su config). La enumeración y el abuso se tratan en [[10 - SNMP|Footprinting de SNMP]].

> [!info]+ Fuentes
> - [RFC 1157](https://datatracker.ietf.org/doc/html/rfc1157) (SNMPv1), [RFC 3416](https://datatracker.ietf.org/doc/html/rfc3416) (operaciones v2), [RFC 3414](https://datatracker.ietf.org/doc/html/rfc3414) (USM de v3).
