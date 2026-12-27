---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Enumeracion
Descripción: "El spraying necesita combustible: producir un valid_users.txt, depurarlo de lo que no autentica y priorizar las cuentas con más papeletas de caer"
Fecha de actualización: 2026-12-26
Nota previa: "[[25 - Enumerar políticas de contraseñas]]"
Nota siguiente: "[[27 - Password Spraying interno]]"
Area: "[[AD Ataques de credenciales.base|Ataques de credenciales]]"
---

El spraying necesita combustible: <mark style="background: #ADCCFFA6;">una lista de usuarios válidos del dominio</mark>. Cuanto más completa y depurada, más probable el acierto. Se construye combinando lo que ya sabes hacer, con un objetivo distinto: no explorar, sino **producir un `valid_users.txt`**.

# De dónde salen los nombres

- **OSINT** (formato de email de [[08 - Reconocimiento y enumeración externa]]): de <mark style="background: #FFB86CA6;">"John Smith" derivas `jsmith`, `j.smith`, `john.smith`, `smithj`…</mark>; `username-anarchy` genera todas las permutaciones de golpe, y el formato importa más que el volumen:

```shell-session
$ username-anarchy --input-file nombres.txt --select-format first,flast,f.last,firstl > candidates.txt
```

<mark style="background: #8000E1A6;">Sin `--select-format` genera decenas de variantes por persona y conviertes 200 empleados en 6000 candidatos</mark> — demasiado ruido para validar y demasiados `4768` fallidos. Si el OSINT ya te dio el formato real (`j.smith.com` en una firma de correo), genera **solo ese** y acertarás casi el 100%.
- **Sin credenciales**: sesión SMB nula (`enum4linux-ng`, `rpcclient -c enumdomusers`), *bind* LDAP anónimo (`ldapsearch`, `ldeep`, `nxc ldap`; <mark style="background: #FFB8EBA6;">`windapsearch` está muerto desde 2020</mark>) o validación Kerberos con `Kerbrute` (ver [[09 - Enumeración inicial del dominio]]).
- **Con credenciales**: lo más completo, ya autenticado:

```shell-session
$ nxc smb 172.16.5.5 -u forend -p Klmcargo2 --users
```

# Validar y depurar

Las permutaciones de OSINT son candidatas, no usuarios reales. <mark style="background: #ADCCFFA6;">`Kerbrute` las valida contra el KDC sin gastar intentos de login</mark>:

```shell-session
$ kerbrute userenum -d inlanefreight.local --dc 172.16.5.5 candidates.txt -o valid_users.txt
```

<mark style="background: #FFB8EBA6;">Quédate solo con las cuentas habilitadas</mark>: rociar contra cuentas deshabilitadas no da nada y ensucia los logs. Con credenciales, `nxc --users` marca el flag `disabled`.


# Qué cuentas quitar de la lista antes de rociar

Una lista de usuarios válidos no es todavía una lista de **objetivos**. Depurar es lo que separa un rocío de 400 intentos útiles de uno de 2.000 intentos con ruido.

| Quitar | Por qué | Cómo detectarlas |
| --- | --- | --- |
| Deshabilitadas | No autentican pase lo que pase | `userAccountControl` con `ACCOUNTDISABLE` (`0x2`) |
| Cuentas de máquina (`$`) | Contraseña aleatoria de 120 caracteres | Filtra `objectCategory=person` |
| gMSA / dMSA | La contraseña la genera el DC | Terminan en `$`, y `msDS-GroupMSAMembership` las delata |
| Ya bloqueadas | Un intento más alarga el bloqueo sin ganancia | `lockoutTime` distinto de `0` |
| `krbtgt` | Nunca se usa para iniciar sesión | Por nombre |

```shell-session
# Solo cuentas de persona habilitadas, que es la lista que quieres
$ nxc ldap 172.16.5.5 -u forend -p Klmcargo2 \
      --query "(&(objectCategory=person)(objectClass=user)(!(userAccountControl:1.2.840.113556.1.4.803:=2)))" "sAMAccountName"
```

<mark style="background: #FF5582A6;">Las cuentas ya bloqueadas merecen atención aparte</mark>: no las rocíes, pero **apúntalas**. Una cuenta bloqueada al empezar el engagement puede significar que alguien se te adelantó, o que hay un servicio con credenciales caducadas golpeando el DC — y las dos cosas son material de informe.

# Las cuentas que valen doble

No todos los usuarios valen lo mismo como objetivo. Dos filtros que priorizan:

- <mark style="background: #FFB86CA6;">`pwdLastSet` antiguo</mark>: una contraseña puesta hace cuatro años y nunca cambiada es, por definición, una contraseña anterior a la política de complejidad actual. Es el mejor predictor de `Welcome1` que existe.
- <mark style="background: #FFB8EBA6;">`logonCount` bajo o cero con la cuenta habilitada</mark>: cuentas creadas y nunca usadas, que suelen conservar la **contraseña inicial que puso el administrador** — y esa contraseña suele ser la misma para todas las altas del mismo lote.

```powershell
# Habilitadas, con contraseña sin tocar desde antes de 2023
Get-ADUser -Filter 'Enabled -eq $true -and PasswordLastSet -lt "2023-01-01"' -Properties PasswordLastSet,LogonCount |
    Select-Object SamAccountName,PasswordLastSet,LogonCount | Sort-Object PasswordLastSet
```

La segunda fila es la que más veces ha dado un acierto limpio: si encuentras tres cuentas sin estrenar creadas el mismo día, prueba una contraseña con ellas y tienes muchas papeletas de abrir las tres a la vez.

> [!success]+ El producto
> El resultado es un `valid_users.txt` limpio: la entrada directa de [[27 - Password Spraying interno]]. Un buen fichero de usuarios vale más que diez contraseñas de más.
