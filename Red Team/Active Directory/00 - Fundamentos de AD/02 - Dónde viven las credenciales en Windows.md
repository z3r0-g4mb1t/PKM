---
tags:
  - Active-Directory
  - Windows
  - Tipo/Introduccion
Descripción: "Mapa de todos los almacenes de secretos (SAM, LSASS, LSA secrets, NTDS.dit, DPAPI, caché y el propio directorio), qué formato guarda cada uno y qué es reutilizable"
Fecha de actualización: 2026-12-26
Nota previa: "[[01 - Descriptores de seguridad de objetos de AD]]"
Nota siguiente: "[[03 - NTLM por dentro]]"
Area: "[[Fundamentos AD.base|Fundamentos AD]]"
---

Todo el *credential access* parte de tres preguntas encadenadas: **qué secreto hay, dónde se guarda y en qué forma**. De ahí se deduce lo demás — si hace falta `SYSTEM` para leerlo, si se crackea o se reutiliza tal cual, si sirve para Pass-the-Hash o solo para alimentar una GPU. Esta nota es el mapa; la extracción concreta vive en `Pentesting/06` y se enlaza desde aquí.

> [!tip]+ El mapa entero en un lienzo
> Los tres almacenes, los formatos y la decisión de a cuál ir según lo que ya tienes.
>
> ![[Dónde viven las credenciales - el mapa.excalidraw|100%]]

# Los formatos: qué es cada "hash"

La confusión entre formatos es la causa número uno de ataques que no funcionan:

| Formato | Qué es | ¿Reutilizable tal cual? |
| --- | --- | --- |
| `NT hash` | `MD4(contraseña en UTF-16LE)`. El "hash NTLM" de la cuenta | **Sí** → Pass-the-Hash ([[15 - Pass the Hash (PtH)]]) |
| `LM hash` | Legado (DES, débil), deshabilitado desde Vista | Sí, pero casi extinto |
| `NetNTLMv1/v2` | Respuesta *challenge-response* que viaja por la red | **No** — solo crackear o *relayar* ([[03 - NTLM por dentro]]) |
| Ticket Kerberos (TGT/TGS) | Credencial temporal emitida por el KDC | **Sí** → Pass-the-Ticket ([[16 - Pass the Ticket (PtT)]]) |
| Clave Kerberos AES | `AES128/256` derivada de contraseña **y salt** | Sí → *overpass-the-hash*, más sigiloso |
| `MSCACHEv2` (DCC2) | Verificador de login en caché | **No** — solo crackear, y lento |
| Contraseña en claro | — | Sí, todo |

<mark style="background: #FF5582A6;">La distinción que más cuesta: el **NT hash** se reutiliza directamente (PtH), pero la respuesta **NetNTLMv2** capturada en red **no**</mark> — comparten la palabra "NTLM" y son objetos criptográficamente distintos. El NT hash es el secreto en reposo; el NetNTLMv2 es un cálculo derivado y efímero. El porqué está en [[03 - NTLM por dentro]].

> [!important]+ La clave AES lleva *salt*, el NT hash no
> Detalle que rompe muchos intentos: el NT hash es `MD4(password)` a secas, sin *salt*, y por eso es portable entre máquinas y tabulable. <mark style="background: #FFB8EBA6;">La clave AES de Kerberos se deriva de la contraseña **más un salt** que incluye el nombre del dominio y el del principal</mark>, así que la misma contraseña produce claves AES distintas en dominios distintos — y renombrar una cuenta invalida su clave AES hasta el siguiente cambio de contraseña. Es también la razón de que no exista "AES rainbow table".

# Los almacenes: dónde vive cada secreto

```mermaid
flowchart TD
    subgraph Host["Cualquier host Windows"]
      SAM["SAM — NT hashes de cuentas LOCALES"]
      LSA["LSA secrets — servicios, cuenta de maquina"]
      LSASS["LSASS en memoria — sesiones ACTIVAS"]
      DPAPI["DPAPI / Credential Manager"]
      CACHE["Cache de dominio MSCACHEv2"]
    end
    subgraph DC["Solo en el Domain Controller"]
      NTDS["NTDS.dit — secretos de TODO el dominio"]
    end
    subgraph DIR["El directorio, legible por LDAP"]
      GMSA["msDS-ManagedPassword — gMSA/dMSA"]
      LAPSA["msLAPS-Password — admin local"]
    end
```

**SAM** (`Security Account Manager`) guarda los NT hashes de las cuentas **locales**, cifrados con la *SysKey* que vive en la *hive* `SYSTEM`. Por eso hacen falta las dos *hives*, y eso exige `SYSTEM` o `SeBackupPrivilege` ([[08 - Ataque a SAM, SYSTEM y SECURITY]]). <mark style="background: #FFB86CA6;">El botín de SAM es admin **local**, no de dominio</mark>; su valor está en la reutilización entre equipos de la misma imagen — exactamente lo que LAPS existe para romper.

**LSASS** mantiene en memoria los secretos de las sesiones **activas**: NT hashes, tickets, y con WDigest activo, contraseñas en claro. Es el objetivo más jugoso porque <mark style="background: #8000E1A6;">contiene las credenciales de cualquiera que haya iniciado sesión ahí, incluido el DA que pasó a arreglar algo</mark>. Requiere `SeDebugPrivilege`; extracción y defensas (PPL, Credential Guard) en [[09 - Ataque a LSASS]] y [[72 - OPSEC de credential access]].

**LSA secrets** (*hive* `SECURITY`) guarda secretos de servicios y tareas, y la contraseña de la **cuenta de máquina** `EQUIPO$`, que es una credencial de dominio de pleno derecho. Esa contraseña la rota el propio equipo **cada 30 días** por defecto (`Domain member: Maximum machine account password age`), lo que acota la vida útil de lo que robes — y explica por qué un host apagado meses sigue teniendo una válida.

**NTDS.dit** es la base de datos de AD y **solo existe en los DC**: contiene los NT hashes y claves Kerberos de todas las cuentas, `krbtgt` incluida. Se obtiene copiándolo con VSS ([[11 - Ataque a Active Directory y NTDS.dit]]) o, en caliente y sin tocar disco, por replicación — [[33 - DCSync]].

**DPAPI** cifra los secretos "de usuario": contraseñas del navegador, `Credential Manager`, claves wifi, certificados. La clave deriva de la contraseña del usuario… <mark style="background: #FF5582A6;">o de la **backup key del dominio**, que solo tienen los DC y que descifra el DPAPI de *cualquier* usuario del dominio</mark>, retroactivamente y sin su contraseña. Robarla una vez vale para siempre ([[47 - LAPS y DPAPI de dominio]], [[10 - Ataque a Credential Manager y DPAPI]]).

**Caché de dominio** (`MSCACHEv2`): el verificador que deja entrar al portátil sin DC. Se guardan **10** logons por defecto (`CachedLogonsCount`, máximo 50, sin efecto en los DC). No es PtH-able; solo cracking, y lento (`-m 2100`).

## El directorio como almacén de credenciales

Es el almacén que casi ningún material cubre como tal, y el que más ha crecido: **hay secretos que viven dentro de AD y se leen con una consulta LDAP, sin comprometer ningún host**.

- **gMSA y dMSA**: su contraseña la genera y rota AD. El atributo `msDS-ManagedPassword` es *construido* y, en palabras de Microsoft, "devuelve un blob que contiene la contraseña **en claro** anterior y actual". Quién puede leerlo lo decide `msDS-GroupMSAMembership`, que es un descriptor de seguridad ([[01 - Descriptores de seguridad de objetos de AD]]). <mark style="background: #FFB86CA6;">Si controlas un principal listado ahí, tienes la contraseña en claro de una cuenta de servicio sin tocar LSASS</mark> — y la cuenta suele ser privilegiada.
- **Windows LAPS**: <mark style="background: #FF5582A6;">`msLAPS-Password` es una cadena **JSON con la contraseña en claro**</mark> (claves `n`, `t`, `p`); con cifrado activado se usa `msLAPS-EncryptedPassword`, descifrable solo por el principal autorizado (por defecto Domain Admins). El LAPS legado usaba `ms-Mcs-AdmPwd`, siempre en claro. Longitud por defecto 14 caracteres, rotación 30 días.
- **El historial de contraseñas** del propio NTDS.dit (`secretsdump -history`): oro para cracking, porque revela el **patrón** del usuario y a menudo la contraseña actual es el patrón + 1.

> [!warning]+ Leer un secreto del directorio deja rastro distinto
> Volcar LSASS enciende el EDR; leer `msLAPS-Password` o `msDS-ManagedPassword` **no toca el endpoint en absoluto**. Es una lectura LDAP contra el DC. <mark style="background: #ADCCFFA6;">La detección pasa del EDR a la SACL del objeto y al `4662`</mark>, y como esas lecturas son legítimas para el personal de IT, se camuflan bien. Por eso es una de las vías de robo de credenciales con mejor relación impacto/ruido en 2026.

## Lo que no se puede robar

**Windows Hello for Business** y las claves ligadas a **TPM** cambian el juego: <mark style="background: #8000E1A6;">no hay contraseña ni hash que extraer, porque la clave privada no sale del TPM</mark>. Contra un host así, el robo de credenciales clásico no aplica; el ataque se desplaza a **abusar de la clave in situ** (pedir tickets desde el host comprometido) o a robar el **PRT** en identidad híbrida ([[77 - El Primary Refresh Token]]). Es el mismo desplazamiento que provoca Credential Guard: de robar secretos a reutilizar sesiones.

# Por qué este mapa ordena el ataque

El *credential access* no es "corre mimikatz": es elegir almacén según dónde estás y qué privilegio tienes.

| Tienes | Vas a por |
| --- | --- |
| Admin local de un host | SAM (reutilización entre clones), LSASS (sesión de alguien mejor) |
| `SeBackupPrivilege` sin ser admin | SAM/SYSTEM o NTDS.dit, saltándote las ACL |
| Solo una cuenta de dominio cualquiera | **El directorio**: gMSA, LAPS, GPP, descripciones de cuenta |
| Derechos de replicación o DA | DCSync: el dominio entero sin tocar disco |
| Un portátil y nada más | Caché de dominio, DPAPI |
| Un host con Credential Guard | Nada en memoria: tickets, DPAPI, SAM local, o captura en el login |

Y cada secreto desemboca en un formato de la primera tabla, que decide el movimiento siguiente. El porqué de que unos se reutilicen y otros no lo explican las notas que vienen: [[03 - NTLM por dentro|NTLM]] y, sobre todo, [[04 - Kerberos por dentro|Kerberos]].

> [!info]+ Fuentes
> Atributos verificados contra el esquema de AD en Microsoft Learn: [msDS-ManagedPassword](https://learn.microsoft.com/en-us/windows/win32/adschema/a-msds-managedpassword), [msDS-GroupMSAMembership](https://learn.microsoft.com/en-us/windows/win32/adschema/a-msds-groupmsamembership) y la [referencia técnica de Windows LAPS](https://learn.microsoft.com/en-us/windows-server/identity/laps/laps-technical-reference) (consultado 2026-12-26). Defaults de política verificados en [Maximum machine account password age](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/security-policy-settings/domain-member-maximum-machine-account-password-age) (30 días) y [Number of previous logons to cache](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/security-policy-settings/interactive-logon-number-of-previous-logons-to-cache-in-case-domain-controller-is-not-available) (10). Visión general: [Credentials Processes in Windows Authentication](https://learn.microsoft.com/en-us/windows-server/security/windows-authentication/credentials-processes-in-windows-authentication).
