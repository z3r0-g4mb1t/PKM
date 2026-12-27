---
tags:
  - Active-Directory
  - Windows
  - Tipo/Introduccion
Descripción: "La autorización que viaja dentro del ticket: qué lleva, sus cuatro firmas, las dos oleadas de endurecimiento y por qué no matan al golden ticket"
Fecha de actualización: 2026-12-26
Nota previa: "[[04 - Kerberos por dentro]]"
Nota siguiente: "[[06 - Introducción a la enumeración y ataques en AD]]"
Area: "[[Fundamentos AD.base|Fundamentos AD]]"
---

Un ticket de Kerberos no dice solo "este es el usuario X". Lleva dentro el **PAC** (`Privilege Attribute Certificate`), y <mark style="background: #ADCCFFA6;">el PAC no es autenticación: es **autorización**</mark> — los SID del usuario y de todos sus grupos, que el servicio usa para construirle el token de acceso ([[00 - El modelo de identidad de Windows y AD]]) sin volver a preguntar al DC. Es la pieza que casi ninguna fuente desarrolla y la que, una vez entendida, convierte golden, silver, diamond, sapphire, noPac y media delegación en consecuencias obvias en lugar de recetas sueltas.

# Qué lleva dentro

El PAC es un contenedor de *buffers*, cada uno con un `ulType` numérico. Los que importan:

| `ulType` | Contenido | Por qué importa |
| --- | --- | --- |
| `0x01` | Información de validación lógica: **SID del usuario y de sus grupos** | Es *la* autorización. Manipularlo es suplantar |
| `0x06` | *Server checksum* | Calculado con **la clave del servidor** |
| `0x07` | *KDC checksum* | Calculado con **la clave del KDC** |
| `0x10` (16) | *Ticket checksum* | Añadido en 2020 |
| `0x11` (17) | *PAC Attributes* | Bits de atributos del PAC |
| `0x12` (18) | **PAC Requestor SID** | El SID de quien pidió el PAC — la pieza que mató a noPac |
| `0x13` (19) | *Extended KDC checksum* | Añadido en 2022 (CVE-2022-37967) |
| `0x14` (20) | PAC Requestor GUID | Distinto del anterior, se confunden a menudo |

> [!important]+ Microsoft los llama *checksum*, no *signature*
> En MS-PAC la palabra es **checksum**; "firma" es jerga de la comunidad. No es pedantería: al buscar en la documentación oficial, `PAC signature` devuelve las KB de endurecimiento y `checksum` devuelve la estructura. Y la spec es explícita sobre por qué solo sirven dentro de Kerberos: *"las firmas del PAC solo se pueden generar cuando el PAC lo usa el protocolo MS-KILE, porque las claves usadas para crearlas y verificarlas son claves conocidas por el KDC"*.

Detalle que casi nadie cita y que conecta con los RODC: la estructura incluye un campo **`RODCIdentifier`** de 2 bytes que **solo existe cuando el KDC emisor es un RODC**, y contiene los 16 primeros bits del número de versión de su clave. <mark style="background: #FFB8EBA6;">Es decir: el propio PAC delata si lo emitió un RODC</mark>, lo que importa cuando se ataca uno ([[50 - Configuraciones erróneas varias]]).

# De aquí se deduce todo

```mermaid
flowchart TD
    PAC["PAC: SIDs de usuario y grupos + checksums"]
    PAC --> G["Golden: forjo el PAC entero<br/>(tengo la clave de krbtgt)"]
    PAC --> S["Silver: forjo el TGS<br/>(tengo la clave del servicio)"]
    PAC --> D["Diamond: pido un TGT legitimo<br/>y le edito el PAC"]
    PAC --> N["noPac: engano al KDC para que<br/>rellene el PAC de otra cuenta"]
```

- **Golden Ticket**: con la clave de `krbtgt` fabricas un TGT cuyo PAC dice lo que quieras —"soy Administrator, miembro de Domain Admins y Enterprise Admins"— y los checksums cuadran porque tienes la clave con que se calculan ([[60 - Golden ticket]]).
- **Silver Ticket**: con la clave de **un servicio** fabricas un TGS para ese servicio concreto. <mark style="background: #FFB8EBA6;">No pasas por el KDC, así que no hay `4768`/`4769`</mark> — es el forjado más silencioso y el más limitado ([[61 - Silver ticket]]).
- **Diamond Ticket**: pides un TGT **legítimo** (hay `AS-REQ` real) y le **editas el PAC**, en vez de forjarlo de cero. Eso evade la heurística "TGT en uso sin su emisión" ([[62 - Diamond y Sapphire tickets]]).
- **noPac**: no forjas nada; <mark style="background: #FFB86CA6;">engañas al KDC para que rellene él el PAC con los privilegios de otra cuenta</mark>, renombrando una cuenta de máquina. Es el ataque que el buffer `0x12` existe para matar.

# El endurecimiento de 2022-2023: la "full PAC Signature"

La respuesta de Microsoft a la manipulación del PAC fue añadir el *extended KDC checksum* (`0x13`) y desplegarlo por fases con la KB **5020805** (CVE-2022-37967). Las fechas reales, que conviene tener porque definen si un dominio es vulnerable:

| Fase | Fecha |
| --- | --- |
| Despliegue inicial | 8 de noviembre de 2022 |
| Segunda fase | 13 de diciembre de 2022 |
| Tercera fase | 13 de junio de 2023 *(movida desde el 11 de abril)* |
| Enforcement inicial | 11 de julio de 2023 |
| **Full Enforcement** | **10 de octubre de 2023** |

El interruptor era `KrbtgtFullPacSignature` (`REG_DWORD`, en `HKLM\System\CurrentControlSet\services\kdc`): `0` desactivado, `1` se añaden las firmas pero no se verifican *(el defecto original)*, `2` modo auditoría, `3` enforcement. <mark style="background: #FF5582A6;">Desde el 10 de octubre de 2023 la clave **ya no se lee** y, en palabras de Microsoft, "todos los tickets de servicio sin las nuevas firmas del PAC verán denegada la autenticación"</mark>.

Para auditarlo, el KDC emite en el log de Sistema (origen `Microsoft-Windows-Kerberos-Key-Distribution-Center`) el evento **43** *Full PAC Signature Failed* y el **44** *Full PAC Signature Missing*.

> [!warning]+ Esto **no** es una defensa contra el golden ticket
> Es la conclusión que más se malinterpreta. El endurecimiento del PAC cierra la **manipulación** de un PAC que el atacante no puede volver a firmar. Pero un golden ticket se forja **con la clave real de `krbtgt`** —el propio nombre del control, `KrbtgtFullPacSignature`, apunta a de quién es la clave—, así que el atacante puede calcular los checksums que haga falta. <mark style="background: #8000E1A6;">Contra el golden ticket la defensa sigue siendo **rotar `krbtgt` dos veces** y **detectar**, no parchear</mark> ([[71 - Forjado de tickets y su detección]]). Lo que sí obliga el enforcement es a que el tooling genere los buffers correctos: el forjado "a mano" con herramientas desactualizadas falla contra un DC al día, y eso es un diagnóstico útil en sí mismo.

# PAC_REQUESTOR: cómo murió noPac

noPac (CVE-2021-42278 + CVE-2021-42287) explotaba que el KDC, al no encontrar una cuenta, reintentaba añadiéndole `$`: renombrando una cuenta de máquina a `DC01` y luego devolviéndole su nombre, se conseguía que el KDC emitiera un TGS **con el PAC del DC**.

La corrección (KB **5008380**) es elegante y vale la pena entenderla, porque es el patrón que Microsoft repite: en vez de arreglar la búsqueda, <mark style="background: #8000E1A6;">**ata el ticket a quien lo pidió**</mark>. En palabras de Microsoft, el proceso mejorado *"añade información nueva sobre el solicitante original al PAC de los TGT y, después, cuando se genera un ticket de servicio para una cuenta, verifica que la cuenta que pidió el TGT es la misma referenciada en el ticket de servicio"*. Ese dato es el buffer `0x12`.

| Dato | Valor |
| --- | --- |
| Clave de registro | `PacRequestorEnforcement` en `HKLM\System\CurrentControlSet\Services\Kdc` |
| Valores | `1` despliegue, `2` enforcement (`0` retirado tras el 12 de julio de 2022) |
| Enforcement desde | **11 de octubre de 2022** |
| Evento delator | **38** — *Requestor Mismatch* |

El texto del propio evento 38 es un regalo para el equipo defensivo: *"esto podría significar que la cuenta se ha renombrado desde que se emitió el ticket, lo que puede haber sido parte de un intento de explotación"*. <mark style="background: #FF5582A6;">Un `38` en un DC es, casi literalmente, "alguien ha intentado noPac aquí"</mark>.

La consecuencia operativa: noPac y Certifried solo viven en DC sin parchear, igual que el Bronze Bit. **Comprueba el nivel de parche antes de gastar un intento** ([[49 - Vulnerabilidades bleeding-edge]]) — un intento fallido no solo no funciona, sino que enciende una alerta de alta fidelidad.


# La segunda oleada: cuando el propio parche resultó saltable (2024-2025)

La historia no acaba en octubre de 2023, y esta parte falta en casi todo el material. <mark style="background: #FF5582A6;">Microsoft reconoce que la comprobación que añadió `KB5020805` era a su vez evitable</mark>: el aviso de `CVE-2024-26248` y `CVE-2024-29056` dice que el nuevo parche «fixes a vulnerability where the user of the process can **spoof the signature to bypass PAC signature validation** security checks added in KB5020805».

Lo que cambia es **dónde** se valida. La estación de trabajo que recibe un ticket de servicio ya no se limita a comprobar los checksums por su cuenta: hace «a new request (**Network Ticket Logon**) to validate the service ticket», que viaja por Netlogon hasta un DC, y es el KDC quien verifica las firmas del PAC. <mark style="background: #8000E1A6;">La validación deja de ser local y pasa a ser autoritativa</mark>.

| Clave | Ruta | Valores |
| --- | --- | --- |
| `PacSignatureValidationLevel` | `HKLM\SYSTEM\CurrentControlSet\Control\Lsa\Kerberos\Parameters` | `2` compatibilidad (defecto), `3` enforce |
| `CrossDomainFilteringLevel` | la misma | `2` defecto, `4` enforce |
| `AuditKerberosTicketLogonEvents` | `HKLM\SYSTEM\CurrentControlSet\Services\Netlogon\Parameters` | `0` no registrar, `1` solo críticos (defecto), `2` todos |

Las fases: **abril de 2024** modo compatibilidad, **enero de 2025** *enforced by default*, y **abril de 2025** enforcement con retirada de las dos primeras claves — «there will be no support for Compatibility mode after installing the April 2025 update».

> [!warning]+ Qué significa para el atacante
> Dos consecuencias prácticas. La primera: <mark style="background: #FFB86CA6;">un **silver ticket** —forjado con la clave del servicio, sin pasar por el DC— deja de ser invisible para el DC</mark>, porque el Network Ticket Logon lleva su PAC al KDC para validarlo. Esa era justo la gracia del silver ([[61 - Silver ticket]]), y es el cambio que más lo degrada.
>
> La segunda: `CrossDomainFilteringLevel` endurece el filtrado de datos de autorización **a través de trusts**, que es el terreno del [[57 - Ataque a trust hijo a padre|ExtraSids]]. La KB no detalla qué cambia exactamente para ese ataque, así que <mark style="background: #FFB8EBA6;">compruébalo en el entorno en vez de darlo por muerto o por vivo</mark>.
>
> Y una advertencia de método: la página está redactada en futuro y su última revisión es de enero de 2025, así que **no se puede confirmar desde ella** que la fase de abril de 2025 llegara tal cual. Trata las fechas como el plan publicado, no como historia verificada.

> [!info]+ Fuentes
> Estructura y `ulType` verificados contra [MS-PAC § 2.4 y § 2.8](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-pac/166d8064-c863-41e1-9c23-edaaa5f36962), de donde sale también la cita sobre MS-KILE y el campo `RODCIdentifier` (consultado 2026-12-26). Fases, valores de registro y eventos 43/44 verificados en [KB5020805](https://support.microsoft.com/en-us/topic/kb5020805-how-to-manage-kerberos-protocol-changes-related-to-cve-2022-37967-997e9acc-67c5-48e1-8d0d-190269bf4efb); `PacRequestorEnforcement` y el evento 38, en [KB5008380](https://support.microsoft.com/help/5008380). La segunda oleada (Network Ticket Logon, `PacSignatureValidationLevel`, `CrossDomainFilteringLevel`), en [KB5037754 — PAC validation changes (CVE-2024-26248, CVE-2024-29056)](https://support.microsoft.com/en-US/servicing/os/windows/2024/04/how-to-manage-pac-validation-changes-related-to-cve-2024-26248-and-cve-2024-29056) y el calendario general en [Latest Windows hardening guidance and key dates](https://support.microsoft.com/en-gb/topic/latest-windows-hardening-guidance-and-key-dates-eb1bd411-f68c-4d74-a4e1-456721a6551b). ⚠️ La atribución de la *ticket checksum* y la *extended KDC checksum* a la clave de `krbtgt` se apoya en el nombre del propio control de Microsoft y en el comportamiento del tooling, **no** en una cita literal de MS-PAC: las subsecciones 2.8.x no se pudieron leer en la versión HTML.
