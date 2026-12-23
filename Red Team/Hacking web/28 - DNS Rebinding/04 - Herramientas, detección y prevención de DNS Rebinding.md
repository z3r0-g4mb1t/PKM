---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Modern-Exploitation
  - Tipo/Deteccion
Descripción: "Cierre del sub-tema DNS Rebinding: el framework que lo automatiza y las defensas, tanto del lado SSRF como del lado navegador (SOP)"
Fecha de actualización: 2026-12-21
Nota previa: "[[03 - DNS Rebinding para bypass de Same-Origin Policy]]"
Nota siguiente: ""
Area: "[[DNS Rebinding.base|DNS Rebinding]]"
---

Cierre del sub-tema DNS Rebinding: el framework que lo automatiza y las defensas, tanto del lado SSRF como del lado navegador (SOP).

# Herramientas

Configurar el rebinding a mano (dominio, NS, TTL, timing) es engorroso. **Singularity of Origin** (NCC Group) es el framework de referencia: <mark style="background: #ADCCFFA6;">levanta un DNS rogue + servidor HTTP y orquesta todo el ataque de rebinding</mark>. Se ejecuta en el **mismo puerto** que la app interna a exfiltrar (para que el origin coincida) y se declara como nameserver del dominio atacante. La víctima navega al dominio de rebinding, configuras el objetivo (IP interna + IP pública de Singularity) y *Start Attack*; tarda un rato por el **DNS pinning** del navegador.

> [!danger]+ Lo que tienes que saber antes de montarlo: el ataque clásico ya no funciona en Chrome ni Firefox
> El propio proyecto lo documenta en su `Readme`, y es el dato que cambia la decisión operativa:
>
> - **2025-11-25** — Chrome 142 introdujo **Local Network Access** y, en palabras del repo, *"prevents DNS rebinding attack techniques implemented in Singularity"*. La rama experimental `LNA-from-Non-Secure-Contexts` se apoyaba en un **origin trial** de Chrome que permitía seguir experimentando <mark style="background: #FF5582A6;">solo hasta el 18 de mayo de 2026</mark> — fecha ya pasada, y el repo no afirma que siga operativa.
> - **2026-11-19** — LNA bloquea los métodos de ataque vía **Fetch API** e **iframe** en Chrome y Firefox actuales. La respuesta del proyecto es un método nuevo, <mark style="background: #FFB86CA6;">**Popup Window**</mark>: abre una ventana y lee el objetivo a través de ella una vez el DNS ha rebindeado. Se activa en el Manager poniendo *Attack Method* = `Popup Window`, y <mark style="background: #FFB8EBA6;">exige **un clic** de la víctima</mark>, porque los navegadores bloquean los popups que no nacen de un gesto de usuario.
>
> Consecuencia para ti: el rebinding contra el navegador pasó de "payload silencioso" a **requerir interacción**. En un reporte de bug bounty eso baja la severidad (interacción de usuario requerida) y en un red team obliga a envolverlo en un pretexto que justifique el clic. En la tabla de velocidad del repo, además, las filas de **Chrome y Edge sobre Windows 10 aparecen tachadas**.

No hardcodeo aquí el comando de build: el `Readme` no lo incluye y remite a la wiki (*Setup and Installation*). El binario del servidor se compila desde el paquete `cmd/singularity-server`, pero **verifica la ruta y los flags en la wiki del proyecto** antes de copiarlos — es exactamente el tipo de dato que envejece en silencio.

> [!info]+ Fuente: el `Readme` del propio proyecto
> Entradas de *News* de [nccgroup/singularity](https://github.com/nccgroup/singularity) consultadas el **2026-12-21**. El proyecto sigue vivo (la entrada más reciente es de hace un mes), lo cual es justamente la razón de citar su changelog y no un tutorial de hace tres años.

Otras herramientas ya vistas: [[02 - DNS Rebinding para bypass de filtros SSRF|rbndr.us]] (rápido, público, probabilístico), `DNSrebinder` y `FakeDns` (DNS rogue determinista, ideal para redes internas sin internet).

# Prevención

## Filtros SSRF (lado servidor)

<mark style="background: #FFB8EBA6;">Prevenir el SSRF por filtro es difícil</mark>, pero hay buenas prácticas:

1. **Resolver el dominio antes de comprobarlo**, para trabajar con una IP en el formato esperado (evita `localtest.me`, `localhost`, hex/octal…).
2. **Whitelist** de IPs permitidas si es posible; si no, **bloquear** todo el rango privado (`10/8`, `172.16/12`, `192.168/16`) **y** loopback/`0.0.0.0` (`127.0.0.0/8`, `0.0.0.0/8`).
3. **Considerar los redirects** (HTTP y HTML/JS) y mitigarlos según la app.
4. <mark style="background: #FF5582A6;">**Lo más importante: reglas de firewall**</mark> que impidan la salida del sistema vulnerable hacia la red interna. Bloquea el acceso **aunque** el filtro se salte.

## Rebinding sobre el filtro SSRF

La causa del rebinding SSRF es resolver **dos veces**. La mitigación: <mark style="background: #8000E1A6;">resolver una sola vez en el filtro y **fijar (pin)** esa IP</mark>, reutilizándola en la petición real. Así no hay ventana entre check y use.

## Rebinding sobre la SOP (red interna)

Como no es un fallo de una app concreta, se defiende diseñando bien la red:

- **Autenticación en TODOS los servicios internos**, aunque solo sean accesibles desde la LAN. El rebinding no envía cookies, así que sin credenciales solo se logra acceso **no autenticado**. No asumas que "la red interna es de confianza".
- **TLS en todo** (interno incluido): al acceder por rebinding con un nombre de dominio incorrecto, se produce un **mismatch de certificado** que rompe el ataque. Ver [[00 - Introducción a HTTPS y TLS|HTTPs/TLS]].
- **NXDOMAIN a IPs internas**: si el resolver DNS de la organización responde `NXDOMAIN` a cualquier dominio que resuelva a una IP interna, el rebinding se vuelve imposible.
- <mark style="background: #FFB86CA6;">**Validar el `Host` header**</mark>: tras el rebinding, la petición a la app interna llega con el `Host` del dominio atacante (incorrecto). Si la app valida el `Host` esperado y rechaza lo demás, corta el ataque. Ver [[10 - Bypass de validación del Host Header|Host Header Attacks]].
- **[[03 - DNS Rebinding para bypass de Same-Origin Policy|Local Network Access]]** (LNA) — en producción desde **Chrome 142** (oct-2025) como *permission prompt*: una web pública que intenta alcanzar una IP local o loopback dispara una petición de permiso al usuario. Es hoy <mark style="background: #8000E1A6;">la mitigación que de facto mató el rebinding silencioso contra el navegador</mark> (ver el callout de Singularity arriba). Dos matices: un `iframe` necesita que el padre se lo conceda explícitamente con `allow="local-network-access"`, y la cobertura de **WebSockets** no entra en el envío inicial. Es una defensa del navegador, no tuya: no sustituye a autenticar los servicios internos.

> [!tip]+ Resumen ofensivo
> Como atacante, el rebinding es tu plan cuando: (1) un filtro SSRF resuelve el dominio pero **no fija** la IP, o (2) quieres alcanzar una app **interna sin auth** desde el navegador de un empleado. Comprueba primero los [[01 - Bypasses básicos de filtros SSRF|bypasses básicos]] (más rápidos); reserva el rebinding para cuando el filtro sobrevive a todo lo demás.

Con esto cerramos DNS Rebinding. Siguiente sub-tema: los [[00 - Introducción a los ataques de segundo orden|ataques de segundo orden]].

## Referencias

- [Singularity of Origin — wiki](https://github.com/nccgroup/singularity/wiki)
- OWASP — [SSRF Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Server_Side_Request_Forgery_Prevention_Cheat_Sheet.html)
- W3C — [Private Network Access](https://wicg.github.io/private-network-access/)
- HTB Academy — *Modern Web Exploitation Techniques* (base, 2023)
