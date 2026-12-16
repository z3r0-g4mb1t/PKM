---
tags:
  - Web/Red-Team
  - osTicket
  - Pentesting/Explotacion
  - Tipo/Introduccion
Descripción: "El portal de soporte como buzón corporativo legible: por qué funciona, qué dos condiciones lo permiten y contra quién se reporta"
Fecha de actualización: 2026-12-14
Nota previa: "[[PRTG Network Monitor]]"
Nota siguiente: "[[00 - Descubrimiento y enumeración de GitLab]]"
Area: "[[Common Applications.base|Common Applications]]"
---

osTicket es un sistema de **ticketing de soporte** open-source (PHP + MySQL), comparable a Zendesk o Jira Service Desk. Su interés no está en las CVEs —es una app muy mantenida— sino en <mark style="background: #FFB86CA6;">abusar de su funcionalidad legítima</mark>. Los portales de soporte se pasan por alto y son minas de oro.

# Fingerprinting

- Cookie **`OSTSESSID`** al visitar la página.
- Pie de página con *"powered by osTicket"* / *"Support Ticket System"*.
- Nmap solo ve el webserver (Apache/IIS), no la app.

CVEs escasas; una reseñable: **CVE-2020-24881** (SSRF, v1.14.1) → acceso a recursos internos / port scanning interno.

# Abuso 1: conseguir un email corporativo

<mark style="background: #FF5582A6;">Un portal de soporte suele asignar una dirección de email interna al abrir un ticket</mark> (p. ej. `940288@inlanefreight.local`). Con ella se pueden registrar cuentas en **otros servicios de la empresa** que exigen un email corporativo + verificación (Slack, GitLab, Wiki, Bitbucket): el correo de confirmación llega al ticket. Es la técnica de la box [Delivery](https://www.youtube.com/watch?v=ULQts2hkV_M) de HTB (IppSec).

# Abuso 2: exposición de datos sensibles (reutilización de credenciales)

Escenario real de externo:

1. OSINT / leaks con **Dehashed** → credenciales en claro de empleados (`kevin:Fish1ng_s3ason!`); reutilizarlas contra el login es [[06 - Password spraying, stuffing y defaults|credential stuffing]].
2. El login de osTicket **acepta email** además de usuario → probar `kevin@inlanefreight.local`.
3. Dentro de la cola del agente de soporte: <mark style="background: #8000E1A6;">tickets cerrados que filtran resets de contraseña</mark> — el agente envió por el portal la "contraseña estándar de nuevos empleados".
4. Esa contraseña estándar + [[00 - Introducción al brute forcing|password spraying]] (con `linkedin2username` para la lista de usuarios) contra el portal VPN → acceso.

> [!important]+ Los portales de soporte no se ignoran
> Ante un portal de ticketing (sobre todo externo): abre un ticket, mira si te asignan un email corporativo, y —si consigues credenciales— busca en la cola resets de contraseña y datos sensibles. La *address book* de osTicket también exporta emails/usuarios para spraying. Sigue igual de válido en 2026 con Zendesk, Jira Service Desk o herramientas custom. Defensa: MFA en todos los portales, no usar el email corporativo en terceros, y política de contraseñas fuerte con cambio obligatorio en el primer login.

# Por qué el correo del ticket funciona: el mecanismo

El abuso 1 merece explicarse bien, porque es el más citado y el peor entendido. <mark style="background: #ADCCFFA6;">osTicket crea un *ticket thread* por cada incidencia y le asigna una dirección de respuesta única</mark>, del tipo `<id>@soporte.inlanefreight.local`. Cualquier correo enviado a esa dirección se adjunta al hilo del ticket y se muestra en el portal.

Eso convierte el portal en un **buzón de correo corporativo legible sin autenticación** si el ticket es accesible: la verificación de correo de cualquier servicio que acepte el dominio corporativo llega ahí y se lee desde la interfaz.

> [!important]+
> Las dos condiciones que hacen que funcione, y que hay que comprobar antes de construir la cadena:
>
> 1. <mark style="background: #FFB8EBA6;">El *ticket thread* tiene que ser accesible sin autenticar</mark>, normalmente con el número de ticket y el correo del solicitante — que es lo que osTicket pide en *Check Ticket Status*. Si la instancia exige cuenta registrada para ver el hilo, el vector se cierra.
> 2. El servicio objetivo tiene que **aceptar el dominio** del correo del ticket. Si el portal usa `soporte.inlanefreight.com` y el servicio exige `@inlanefreight.com` exacto, no cuela.
>
> La consecuencia es que esto no es un fallo de osTicket: es la interacción entre una funcionalidad correcta —responder por correo a un ticket— y una validación de identidad que asume que un correo del dominio implica pertenencia a la organización. <mark style="background: #8000E1A6;">El hallazgo se reporta contra el servicio que confía en el dominio</mark>, no contra el portal.

# Telemetría

osTicket lleva un registro propio en *Admin Panel → Dashboard → System Logs*, con un nivel de detalle configurable, y una tabla de **eventos por ticket** que registra cada cambio de estado, cada asignación y cada respuesta, con su autor.

| Acción | Qué queda |
| - | - |
| Abrir un ticket | Evento del ticket, con la IP del solicitante |
| Consultar el estado de un ticket | <mark style="background: #FFB8EBA6;">Poco: el log del servidor web</mark> |
| Login fallido de agente | Entrada en el log del sistema |
| Login correcto de agente | Entrada, y la sesión queda visible en el panel de agentes |
| Exportar la libreta de direcciones | No deja evento específico |

<mark style="background: #FF5582A6;">La asimetría es la que importa</mark>: abrir tickets y consultarlos —el abuso 1— deja poco rastro y es indistinguible del uso normal, que es exactamente lo que un portal de soporte existe para recibir. Entrar como agente sí queda registrado y es atribuible.

osTicket tiene además bloqueo por intentos fallidos configurable (*Login attempts* y *Lockout period* en la configuración), lo que limita el *stuffing* y lo registra.

# Arsenal

No hay herramienta específica para osTicket, y eso es parte del punto: <mark style="background: #ADCCFFA6;">esta aplicación se audita leyendo, no escaneando</mark>.

| Herramienta | Para qué |
| - | - |
| `curl -I` | La cookie `OSTSESSID` es el fingerprint |
| `nuclei -tags osticket` | Las pocas CVEs y el panel de administración expuesto |
| [`theHarvester`](https://github.com/laramies/theHarvester), [`linkedin2username`](https://github.com/initstring/linkedin2username) | Construir la lista de usuarios para el *spraying* |
| Dehashed, HaveIBeenPwned | Credenciales filtradas que reutilizar contra el portal |
| El buscador del propio portal | **La herramienta principal**: los tickets cerrados son el corpus |

```shell-session
$ curl -sI https://soporte.inlanefreight.local/ | grep -i set-cookie
$ nuclei -u https://soporte.inlanefreight.local -tags osticket,ticketing -severity medium,high,critical
```

> [!important]+ Para el informe
> El valor del hallazgo está en la cadena, no en el portal, y conviene redactarlo así: *"el portal de soporte permite obtener una dirección de correo del dominio corporativo, que el servicio X acepta como prueba de pertenencia a la organización"*. El fallo a corregir está en X.
>
> Y las medidas, por orden de valor:
>
> 1. **MFA en todos los portales**, incluidos los de soporte, que es el que siempre se olvida porque "no tiene datos sensibles".
> 2. **No usar la pertenencia a un dominio de correo como control de acceso.** Es la causa raíz de la cadena entera.
> 3. **Política de contraseñas sin "la estándar de nuevos empleados"**, con cambio obligatorio en el primer acceso.
> 4. **Formación de los agentes**: no enviar credenciales por el portal, ni siquiera temporales. El contenido de la cola es el verdadero hallazgo y es un problema de proceso.

Siguiente: el repositorio de código, uno de los objetivos más jugosos, [[00 - Descubrimiento y enumeración de GitLab|GitLab]].

> [!info]+ Fuentes
> - [osTicket — documentación oficial](https://docs.osticket.com/) (hilos de ticket, *Check Ticket Status*, libreta de direcciones y registro del sistema) y su [configuración de agentes y bloqueo por intentos](https://docs.osticket.com/en/latest/Admin/Settings/Agents.html).
> - [CVE-2020-24881](https://nvd.nist.gov/vuln/detail/CVE-2020-24881) (SSRF en 1.14.1).
> - Consultado 2026-12-14.
