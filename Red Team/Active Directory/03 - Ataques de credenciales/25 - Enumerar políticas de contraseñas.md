---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Enumeracion
Descripción: "Obtener la política de contraseñas antes de rociar: los tres valores que la forman, los PSOs que la sobrescriben y por qué el contador no vive donde crees"
Fecha de actualización: 2026-12-31
Nota previa: "[[24 - Password Spraying - visión general]]"
Nota siguiente: "[[26 - Construir la lista de usuarios objetivo]]"
Area: "[[AD Ataques de credenciales.base|Ataques de credenciales]]"
---

Rociar sin leer la política es la forma más rápida de bloquear media empresa y terminar el engagement en una llamada. <mark style="background: #ADCCFFA6;">La política son **tres** valores, no uno, y confundir dos de ellos es el error clásico</mark>.

# Los tres valores, y el que casi todos confunden

| Setting | Qué hace | Para ti |
| --- | --- | --- |
| **Account lockout threshold** | «determines the number of failed sign-in attempts that will cause a user account to be locked» | Cuántos intentos tienes |
| **Reset account lockout counter after** | La **ventana de observación**: cada cuánto se pone `badPwdCount` a cero | Cada cuánto puedes repetir |
| **Account lockout duration** | Cuánto dura el bloqueo una vez ocurre | Solo te dice el daño si fallas |

<mark style="background: #FF5582A6;">El que marca tu ritmo es el segundo, no el tercero</mark>. Una política de «umbral 5 / ventana 30 min / duración 60 min» te da 4 intentos cada **30** minutos, no cada 60. Microsoft impone además una relación entre ellos: «If Account lockout threshold is set to a number greater than zero, **Account lockout duration must be greater than or equal to** the value of Reset account lockout counter after».

> [!important]+ El default de Microsoft es «sin bloqueo»
> Contra lo que suele asumirse, el umbral **no viene puesto**. La tabla de valores por defecto de Microsoft da <mark style="background: #FFB8EBA6;">`0 invalid sign-in attempts`</mark> en *Default Domain Policy*, en servidor independiente, y como efectivo en DC, servidor miembro y clientes; la *Default Domain Controller Policy* queda en `Not defined`. Los `10 intentos` que todo el mundo cita son la **recomendación** del baseline de seguridad, no el valor de fábrica.
>
> Consecuencia operativa: en un dominio que nadie ha endurecido puedes rociar sin bloquear nada. Pero <mark style="background: #FFB86CA6;">cada fallo sigue generando un `4625` (NTLM) o un `4771` (pre-auth Kerberos) en el DC</mark>, así que «no hay bloqueo» nunca significa «no hay ruido».

# Cómo obtenerla

Ya autenticado, lo más rápido:

```shell-session
$ nxc smb 172.16.5.5 -u forend -p Klmcargo2 --pass-pol
```

Sin credenciales, si el dominio permite sesión nula SMB o *bind* LDAP anónimo (cada vez menos frecuente, pero gratis de probar):

```shell-session
$ rpcclient -U "" -N 172.16.5.5 -c "getdompwinfo"
$ enum4linux-ng -P 172.16.5.5 -oA ilfreight
$ ldapsearch -H ldap://172.16.5.5 -x -b "DC=inlanefreight,DC=local" | grep -iE "lockout|pwdProperties|minPwdLength"
```

<mark style="background: #FFB8EBA6;">`enum4linux-ng` es la reescritura mantenida</mark> del viejo `enum4linux` (Python, salida JSON/YAML, mucho más fiable de parsear). Desde Windows:

```powershell
net accounts /domain
Get-ADDefaultDomainPasswordPolicy            # RSAT
Get-DomainPolicy | Select-Object -ExpandProperty SystemAccess   # PowerView
```

# El contador no vive donde crees

Este es el detalle que separa un spraying controlado de uno a ciegas. <mark style="background: #ADCCFFA6;">`badPwdCount` **no se replica** entre controladores de dominio: cada DC mantiene el suyo</mark>. La decisión de bloquear se centraliza en el **PDC Emulator**: cuando un DC recibe una contraseña fallida, reenvía el intento al PDCe antes de rechazarlo definitivamente, y es el contador del PDCe el que alcanza el umbral y escribe `lockoutTime`. El estado de bloqueo sí se replica, y de forma **urgente** (salta el retardo de notificación).

Dos consecuencias prácticas:

- **Puedes medir dónde estás** antes de arriesgar el siguiente intento, leyendo el atributo en el DC que te interesa. Es la comprobación que conviene hacer entre rondas, no la aritmética de cabeza:
  ```powershell
  Get-ADUser jdoe -Server dc02.inlanefreight.local -Properties badPwdCount,badPasswordTime,lockoutTime |
      Select-Object SamAccountName,badPwdCount,badPasswordTime,lockoutTime
  ```
- **Repartir el spraying entre varios DCs no te da intentos extra.** Es un mito recurrente: el PDCe los suma igualmente. Lo único que consigues es repartir la telemetría entre más máquinas.

> [!warning]+ Un logon puede gastar más de un intento
> Microsoft lo advierte explícitamente: «When there's a negotiation of encryption types between clients, servers, and domain controllers, the Kerberos protocol **can automatically retry account sign-in attempts that count toward the threshold limits** that you set in this policy setting». <mark style="background: #FF5582A6;">Tu herramienta cuenta un intento y la cuenta puede haber consumido dos</mark>. Con un umbral de 3, eso es la diferencia entre rociar y bloquear. Deja siempre un intento de margen: **(umbral − 2)** si el umbral es bajo.

# El Administrator: dos reglas distintas que se confunden

Hay dos cosas con el mismo nombre y conviene no mezclarlas:

- <mark style="background: #FFB86CA6;">El **Administrator integrado del dominio** sigue exento del umbral</mark>. Microsoft, en la página del *Account lockout threshold*: «The built-in Administrator account, however, whilst a highly privileged account, has a different risk profile and is **excluded from this policy**». Es, por diseño, la única cuenta que no puedes bloquear — y por tanto la única contra la que puedes insistir. También es la más vigilada.
- El **Administrator local de una máquina** ya **no** es inmune. Desde las actualizaciones acumulativas del **11 de octubre de 2022** existe la política *Allow Administrator account lockout*, que «allows the built-in local Administrator account to be locked out from **network logons**» y que en instalaciones nuevas de Windows 11 22H2 (o posteriores a ese paquete) «will be set by default at system setup». Dos matices que importan: solo afecta a **logons de red** —«Console logons will still be allowed during the lockout period»— y en equipos **actualizados** desde versiones anteriores no se activa sola.

<mark style="background: #8000E1A6;">Traducción al engagement</mark>: rociar una contraseña de admin local por SMB/RDP contra un parque de Windows 11 moderno **sí puede bloquear** esa cuenta en cada equipo, algo que antes no pasaba. Si tu plan era reutilizar un hash de admin local a lo ancho de la red ([[27 - Password Spraying interno]]), compruébalo antes.

# Fine-grained password policies (PSOs)

Lo que devuelve `--pass-pol` es la **política predeterminada del dominio**. <mark style="background: #FF5582A6;">Puede haber políticas más finas que la sobrescriben para grupos o usuarios concretos</mark>: las *Password Settings Objects* (`PSO`), que viven en `CN=Password Settings Container,CN=System,DC=...`. <mark style="background: #FFB8EBA6;">Un PSO suele endurecer a los admins (umbral 3, 15 caracteres) y a veces **relajar** a cuentas de servicio</mark> —sin bloqueo, sin caducidad—, que son justo las que quieres rociar.

```powershell
Get-ADFineGrainedPasswordPolicy -Filter *                    # RSAT
Get-ADUserResultantPasswordPolicy -Identity jdoe             # LA política que aplica a ESE usuario
Get-DomainObject -SearchBase 'CN=Password Settings Container,CN=System,DC=inlanefreight,DC=local'   # PowerView
```

```shell-session
$ nxc ldap 172.16.5.5 -u user -p pass -M pso                 # módulo pso de NetExec
```

El atributo `msDS-PSOAppliesTo` dice a qué principal aplica cada PSO, y `msDS-PasswordSettingsPrecedence` resuelve los empates cuando a un usuario le aplican varios (gana el número **más bajo**). `Get-ADUserResultantPasswordPolicy` te ahorra ese cálculo: devuelve directamente la política efectiva de un usuario. Úsalo sobre tu objetivo antes de calcular intentos — rociar con la política por defecto en la mano mientras un PSO de umbral 3 cubre a tu víctima es exactamente cómo se bloquean cuentas sin querer.

> [!info]+ Fuentes
> Definiciones, la relación entre *duration* y *reset counter*, la tabla de valores por defecto (`0 invalid sign-in attempts`), la exclusión del Administrator integrado y el aviso sobre los reintentos de Kerberos, citados de [Microsoft — Account lockout threshold](https://learn.microsoft.com/en-us/windows/security/threat-protection/security-policy-settings/account-lockout-threshold) y [Account Lockout Policy](https://learn.microsoft.com/en-us/windows/security/threat-protection/security-policy-settings/account-lockout-policy) (consultado 2026-12-31). El bloqueo del Administrator **local**, de [KB5020282 — Account lockout available for built-in local administrators](https://support.microsoft.com/en-us/topic/kb5020282-account-lockout-available-for-built-in-local-administrators-bce45c4d-f28d-43ad-b6fe-70156cb2dc00). El comportamiento de `badPwdCount` (por DC, no replicado) y el papel del PDC Emulator están documentados por la comunidad, no en una página de Microsoft localizable: trátalo como fiable pero verifícalo midiendo el atributo en el entorno, que además es lo que conviene hacer de todas formas. Ritmo y ejecución del spraying en [[24 - Password Spraying - visión general]] y [[27 - Password Spraying interno]].
