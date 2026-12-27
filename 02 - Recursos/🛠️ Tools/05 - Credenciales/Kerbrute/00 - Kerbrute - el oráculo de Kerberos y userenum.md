---
tags:
  - Active-Directory
  - Pentesting/Enumeracion
  - Tipo/Introduccion
Descripción: "Explota un oráculo del propio protocolo Kerberos para validar usuarios sin probar contraseñas, y de paso cosecha los hashes AS-REP de quien no pide pre-autenticación"
Fecha de actualización: 2026-12-26
Nota previa: ""
Nota siguiente: "[[01 - Spraying y fuerza bruta con Kerbrute]]"
Area: "[[Kerbrute.base|Kerbrute]]"
---

<mark style="background: #ADCCFFA6;">Kerbrute valida usuarios de dominio **sin intentar ni una contraseña**</mark>, explotando una propiedad del propio protocolo Kerberos: el KDC responde cosas distintas a «ese usuario no existe» y a «ese usuario existe». Es un binario único en Go, sin dependencias, y es de lo primero que se lanza con una IP interna y ninguna credencial ([[09 - Enumeración inicial del dominio]]).

# El oráculo, en palabras de la herramienta

Kerbrute manda peticiones de TGT **sin pre-autenticación**. Su propio README lo explica así:

> «If the KDC responds with a `PRINCIPAL UNKNOWN` error, the username does not exist.»
> «However, if the KDC prompts for pre-authentication, we know the username exists and we move on.»

Dos respuestas para dos realidades: `KDC_ERR_C_PRINCIPAL_UNKNOWN` (`0x6`) si no existe, `KDC_ERR_PREAUTH_REQUIRED` (`0x19`) si existe. <mark style="background: #FFB86CA6;">No es un bug configurable: es cómo funciona la pre-autenticación</mark>, y por eso no se puede "parchear" sin romper Kerberos. El mecanismo completo está en [[04 - Kerberos por dentro]].

<mark style="background: #8000E1A6;">Lo decisivo es que esto **no cuenta como intento de login**</mark>. El README es explícito: «this does not cause any login failures so it will not lock out any accounts». Es la única forma de validar miles de usuarios sin tocar un solo contador de bloqueo.

# `userenum`

```shell-session
$ kerbrute userenum -d inlanefreight.local --dc 172.16.5.5 usernames.txt
$ kerbrute userenum -d inlanefreight.local --dc 172.16.5.5 usernames.txt -o validos.txt
```

Si omites `--dc`, «if blank, will lookup via DNS» — lo que funciona si tu resolver es el del dominio, y conviene fijarlo si no.

# El regalo: `--hash-file`

Esta es la opción que casi nadie usa y la que convierte `userenum` en dos ataques por el precio de uno:

```shell-session
$ kerbrute userenum -d inlanefreight.local --dc 172.16.5.5 usernames.txt --hash-file asrep.txt
```

`--hash-file` — «File to save AS-REP hashes to (if any captured), otherwise just logged».

<mark style="background: #FF5582A6;">Al pedir un TGT sin pre-autenticación, cualquier cuenta que tenga `DONT_REQ_PREAUTH` **devuelve el AS-REP cifrado directamente**</mark>: eso es un hash crackeable, es decir, [[29 - AS-REP Roasting|AS-REP Roasting]] cayendo solo en mitad de una enumeración de usuarios. Pasar `--hash-file` desde el principio cuesta cero y evita tener que repetir el barrido después. Los hashes van a Hashcat en modo `18200`.

# Ritmo y seguridad

| Flag | Texto de ayuda | Matiz |
| --- | --- | --- |
| `-t`, `--threads` | «Threads to use (default 10)» | 10 hilos contra un DC es un pico notable |
| `--delay` | «Delay in millisecond between each attempt. **Will always use single thread if set**» | <mark style="background: #FFB8EBA6;">Activar `--delay` fuerza un solo hilo</mark> |
| `--safe` | «Safe mode. Will abort if any user comes back as locked out» | Para `userenum` es irrelevante; para lo demás, no |
| `--downgrade` | «Force downgraded encryption type (arcfour-hmac-md5)» | RC4, para crackear más rápido |
| `-v`, `--verbose` | «Log failures and errors» | Necesario para ver *por qué* falla |
| `-o`, `--output` | «File to write logs to. Optional» | |

El matiz de `--delay` merece subrayarse porque se descubre tarde: **no** es "espera X ms entre tandas de 10 hilos", es "pasa a un solo hilo y espera X ms entre intentos". Un `--delay 1000` sobre 2000 usuarios son 2000 segundos, no 200. Es el precio correcto a pagar en un entorno vigilado, pero conviene calcularlo antes.

Sobre `--downgrade`: pide el material en RC4 en lugar de AES. Ojo con 2026 — las actualizaciones de abril cambiaron el etype por defecto del KDC a AES-SHA1 solo para cuentas sin `msds-SupportedEncryptionTypes` explícito, así que <mark style="background: #FFB86CA6;">el downgrade puede devolver `KDC_ERR_ETYPE_NOTSUPP` en vez de un hash</mark> ([[28 - Kerberoasting]]).

> [!warning]+ Silencioso no es invisible
> El README lo dice sin adornos: `userenum` «generates a Windows event ID **4768** if Kerberos logging is enabled». <mark style="background: #FF5582A6;">Cientos de `4768` con código `0x6` desde una sola IP en segundos es una firma difícil de confundir</mark>, y `Microsoft Defender for Identity` tiene detección dedicada para el reconocimiento de usuarios. Lo que evitas es el bloqueo de cuentas y el `4625`, no la detección. Reparte con `--delay`, usa una lista depurada en vez de un diccionario genérico ([[26 - Construir la lista de usuarios objetivo]]), y asume que el primer barrido masivo es visible.

> [!info]+ Fuentes
> Oráculo, flags y eventos citados del [README de ropnop/kerbrute](https://github.com/ropnop/kerbrute), consultado el 2026-12-26. Códigos de resultado de Kerberos verificados en [Event 4768](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/auditing/event-4768). El README dice «Kerbrute has three main commands» y acto seguido lista **cuatro** — errata del propio documento.
