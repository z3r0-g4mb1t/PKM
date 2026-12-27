---
tags:
  - Active-Directory
  - Pentesting/Explotacion
Descripción: "Las opciones agresivas: WPAD, autenticación de proxy, envenenamiento DHCP y los dos downgrades, con cuál sirve de verdad para recuperar el hash NT"
Fecha de actualización: 2026-12-26
Nota previa: "[[01 - Responder.conf - servidores, targeting y modo Kerberos]]"
Nota siguiente: ""
Area: "[[Responder.base|Responder]]"
---

Cuando el envenenamiento pasivo no rinde, Responder tiene un segundo grupo de opciones que <mark style="background: #ADCCFFA6;">no esperan a que alguien se equivoque: provocan la autenticación</mark>. Son más efectivas y notablemente más ruidosas, y conviene saber exactamente qué hace cada una antes de encenderlas.

# WPAD y autenticación de proxy

```shell-session
$ sudo responder -I ens224 -wv
$ sudo responder -I ens224 -Pv
```

| Opción | Texto de ayuda |
| --- | --- |
| `-w`, `--wpad` | «Start WPAD rogue proxy server» |
| `-P`, `--ProxyAuth` | «Force proxy authentication. **Highly effective.** (can't use with -w)» |
| `-F`, `--ForceWpadAuth` | «Force NTLM/Basic auth on wpad.dat retrieval. (may show prompt)» |

<mark style="background: #FFB86CA6;">`-w` y `-P` son mutuamente excluyentes: el código aborta si se dan juntas</mark>. Y la propia ayuda califica `-P` de «highly effective», que no es exageración: cada navegador que arranca busca configuración de proxy, así que no dependes de que nadie teclee mal una ruta.

Cuidado con `-F`: «may show prompt». Un cuadro de diálogo de credenciales apareciendo en la pantalla de un usuario es la forma más rápida de que alguien llame al helpdesk. En un engagement con componente sigiloso, no.

# Envenenamiento DHCP

```shell-session
$ sudo responder -I ens224 -Pvd
```

- **`-d`, `--DHCP`** — «Enable DHCPv4 poisoning. Injects WPAD in DHCP responses».
- **`-D`, `--DHCP-DNS`** — «Inject DNS server (not WPAD) in DHCPv4 responses».

El propio *Quick Start* del README usa `-Pvd`, es decir proxy + verbose + DHCP. <mark style="background: #FF5582A6;">Pero el envenenamiento DHCP es, de todo lo que hace Responder, lo que más puede romper</mark>: estás compitiendo con el servidor DHCP legítimo de la red. Un cliente que acepte tu oferta y se quede con una configuración rota es una interrupción de servicio real y atribuible. Es la opción que más conviene tener autorizada por escrito antes de usarla, y la que menos encaja en una red de producción.

Para IPv6 el enfoque habitual no es Responder sino `mitm6`, porque Windows prefiere IPv6 y casi ninguna red lo tiene vigilado ([[23 - NTLM Relay]]).

# Los dos downgrades, que no son lo mismo

Esta es la confusión más extendida con la herramienta:

| Opción | Texto de ayuda del código | Para qué sirve hoy |
| --- | --- | --- |
| `--lm` | «Force **LM** hashing downgrade. (for Windows XP/2003)» | Prácticamente nada: requiere sistemas de hace veinte años |
| `--disable-ess` | «Disable Extended Session Security. (**NTLMv1** downgrade)» | <mark style="background: #8000E1A6;">El que importa</mark> |

<mark style="background: #FF5582A6;">`--lm` **no** es el flag para bajar a NTLMv1: es el de LM, y aplica a XP/2003</mark>. El que persigue NTLMv1 es `--disable-ess`, porque al desactivar la *Extended Session Security* la respuesta pasa a calcularse con el reto del servidor directamente, y de ahí **sí** se recupera el hash NT completo —no solo una respuesta que crackear—. El porqué criptográfico está en [[03 - NTLM por dentro]].

> [!warning]+ El downgrade a NTLMv1 ya casi no está disponible
> Dos barreras, y las dos son defecto moderno: <mark style="background: #FFB8EBA6;">NTLMv1 está **eliminado** desde Windows 11 24H2 y Server 2025</mark>, y donde todavía existe, Credential Guard bloquea el SSO con NTLMv1 (evento `4013`, «This device doesn't support NTLMv1»). Comprueba el `LmCompatibilityLevel` del objetivo antes de contar con esta vía: en un parque actualizado es un callejón sin salida, y el camino es el relay, no el crackeo ([[10 - Enumeración de controles de seguridad]]).

Si vas a intentarlo, el `Challenge` de `Responder.conf` se fija a un valor conocido para poder usar una tabla precomputada en lugar de fuerza bruta ([[01 - Responder.conf - servidores, targeting y modo Kerberos]]).

# `-E`: el truco de WebDAV

```shell-session
$ sudo responder -I ens224 -Ev
```

**`-E`, `--ErrorCode`** — «Return `STATUS_LOGON_FAILURE`. (enables WebDAV auth capture)».

Devolver un fallo de logon en lugar de aceptar la autenticación hace que el cliente reintente por otra vía, y eso es lo que habilita capturar la autenticación del **cliente WebDAV**. Importa porque <mark style="background: #FFB86CA6;">la autenticación vía WebDAV llega como HTTP, no como SMB</mark>, y eso cambia qué relays son posibles: el relay a LDAP exige un cliente que pida firma, cosa que SMB hace y WebDAV no ([[23 - NTLM Relay]]).

# Y `-b`, que da contraseñas en claro

**`-b`, `--basic`** — «Return HTTP Basic auth instead of NTLM. (**cleartext passwords**)».

Devuelve una solicitud de autenticación básica en vez de NTLM: si el cliente la acepta, la contraseña viaja en claro y no hay nada que crackear. El coste es que el navegador suele mostrar un diálogo, con el mismo problema de visibilidad que `-F`.

> [!info]+ Fuentes
> Todos los textos de ayuda citados del código de [`Responder.py`](https://github.com/lgandx/Responder/blob/master/Responder.py) (`lgandx/Responder`), consultado el 2026-12-26 — el README usa redacciones distintas para varias opciones y aquí se cita el código, que es lo que ejecuta. La exclusión mutua de `-w` y `-P` está en el propio código. Eliminación de NTLMv1: [Removed features](https://learn.microsoft.com/en-us/windows/whats-new/removed-features). Bloqueo por Credential Guard: [Credential Guard considerations and known issues](https://learn.microsoft.com/en-us/windows/security/identity-protection/credential-guard/considerations-known-issues).
