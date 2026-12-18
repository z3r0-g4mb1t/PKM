---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Authentication
  - Tipo/Introduccion
Descripción: "Qué es exactamente un proxy AiTM, por qué el MFA basado en códigos no lo detiene y qué requisitos de autorización exige usarlo"
Fecha de actualización: 2026-12-17
Nota previa:
Nota siguiente: "[[01 - Phishlets, lures y sesiones en Evilginx]]"
Area: "[[Evilginx.base|Evilginx]]"
---

<mark style="background: #ADCCFFA6;">Evilginx (Kuba Gretzky) es un **proxy inverso transparente** que se sitúa entre la víctima y el sitio legítimo: retransmite el tráfico en ambos sentidos, deja que el login y el MFA se completen de verdad contra el servidor real, y se queda con las cookies de sesión resultantes</mark>. No falsifica una página: reenvía la auténtica.

Esa distinción es toda la nota. Un kit de phishing clásico muestra una copia del formulario y captura lo que escribes; si hay un segundo factor, el atacante se queda con una contraseña inútil. <mark style="background: #FFB86CA6;">Evilginx no captura la contraseña como objetivo principal: captura el **resultado** de la autenticación completa</mark>, que es la cookie de sesión ya emitida.

# Por qué el MFA no lo para

La razón técnica está en la propia [[00 - Introducción a la autenticación#Qué cuenta como "resistente a phishing", según el estándar|definición de resistencia a phishing de NIST SP 800-63B-4]]: los autenticadores cuya salida se **teclea a mano** no son resistentes al phishing, porque la introducción manual no ata esa salida a la sesión que se está autenticando.

Aplicado a Evilginx:

| Factor | Qué pasa al atravesar el proxy |
| - | - |
| Contraseña | Se retransmite y se captura de paso |
| TOTP de 6 dígitos | <mark style="background: #FF5582A6;">Válido para cualquier sesión: la víctima lo teclea en el proxy y el proxy lo reenvía al sitio real, que lo acepta</mark> |
| SMS / correo | Idéntico al anterior |
| Push con *number matching* | El número que ve la víctima es el real, porque la sesión del atacante **es** la que lo generó: casa |
| [[19 - WebAuthn, passkeys y MFA moderno\|WebAuthn / passkey]] | <mark style="background: #8000E1A6;">**Falla**: la firma incorpora el origen, y el navegador se niega a firmar para un dominio que no es el del registro</mark> |

La última fila es el argumento técnico más fuerte que se puede poner en un informe a favor de passkeys, y conviene redactarlo así: no es que las passkeys sean "más seguras" en abstracto, es que son el único factor cuyo vínculo con el canal impide la retransmisión.

> [!important]+ El ataque no termina con la cookie
> Capturar la sesión da acceso **mientras la sesión viva**. La evolución de 2025–2026, documentada en campañas contra Microsoft 365, es usar ese acceso para **registrar un dispositivo o una credencial propia** en el tenant —una passkey, un método de MFA, un dispositivo en Entra— y obtener persistencia que sobrevive al vencimiento de la cookie y al cambio de contraseña.
>
> Por eso la respuesta correcta de un SOC ante un AiTM confirmado no es "forzar cambio de contraseña": es **revocar las sesiones**, revisar los **métodos de autenticación registrados** y los **dispositivos unidos** desde la fecha del compromiso. Un reset de contraseña por sí solo no expulsa al atacante.

# Qué es y qué no es

| | |
| - | - |
| **Es** | Un proxy HTTP/S con filtrado y reescritura de contenido, un servidor DNS, y un gestor de certificados automático |
| **No es** | Un generador de páginas falsas, un enviador de correo, ni una herramienta de reconocimiento |

<mark style="background: #FFB8EBA6;">Evilginx no envía nada</mark>: produce una URL. Quién la recibe y por qué canal es un problema aparte —`GoPhish`, que la herramienta integra, o cualquier otro— y es la mitad del trabajo en una campaña real.

# Estado de la herramienta

| | |
| - | - |
| Última *release* | **`v3.3.0`**, publicada en **abril de 2024** |
| Último push a `master` | Junio de 2026 — el repositorio sigue vivo aunque no haya versión nueva |
| Lenguaje | Go; se compila con `make` y produce un binario único |
| *Phishlets* incluidos | <mark style="background: #FF5582A6;">Solo `example.yaml`</mark> |

Esa última fila es la que más desconcierta a quien llega desde un tutorial antiguo. <mark style="background: #8000E1A6;">Los *phishlets* de servicios reales —Microsoft 365, Google, Okta— **no están** en el repositorio público</mark>: el autor los retiró y los distribuye por la vía comercial (*Evilginx Pro*). Lo que queda es el fichero de ejemplo, que documenta el formato y apunta a un dominio del propio autor.

La consecuencia práctica: en un engagement, el *phishlet* del servicio objetivo hay que **escribirlo**, que es trabajo real de análisis del flujo de login —qué subdominios intervienen, qué cookies constituyen la sesión, qué cadenas hay que reescribir—. Ese trabajo es el contenido de [[01 - Phishlets, lures y sesiones en Evilginx|la nota siguiente]].

# Requisitos y límites

Levantarlo no es trivial, y los requisitos son en sí mismos una barrera útil:

1. Un **dominio** registrado y bajo tu control, con los *nameservers* delegados al servidor de Evilginx, porque la herramienta responde DNS para generar los subdominios que el *phishlet* necesita.
2. Un **servidor** con los puertos 53, 80 y 443 accesibles.
3. Un **certificado TLS válido**, que Evilginx obtiene solo vía Let's Encrypt (`autocert`), o que se aporta a mano.

> [!danger]+ Esto es infraestructura de phishing funcional, no un laboratorio
> <mark style="background: #FF5582A6;">Evilginx operativo contra personas reales es, sin autorización, un delito en cualquier jurisdicción relevante</mark> — acceso no autorizado, suplantación y tratamiento ilícito de credenciales ajenas. No es una cuestión de criterio profesional: es penal.
>
> El marco que lo hace legítimo es estrecho y concreto: **autorización escrita que cubra explícitamente ingeniería social**, con lista de objetivos acordada con el cliente, ventana temporal definida, un punto de contacto que pueda abortar la campaña, y un acuerdo previo sobre qué se hace con lo capturado. La autorización genérica de un pentest web **no** cubre esto; hace falta que el alcance lo nombre.
>
> Dentro de ese marco, tres reglas operativas:
> - **No capturar más de lo necesario.** Demostrada la toma de una sesión, el objetivo está probado; seguir acumulando credenciales de empleados no añade nada al informe y multiplica el riesgo de custodia.
> - **Destruir el material al cerrar.** Las sesiones capturadas son credenciales vivas de personas reales. Se eliminan del servidor y del informe; en el entregable va la evidencia mínima, redactada.
> - **Avisar antes de desplegar.** La infraestructura levantada —dominio parecido al del cliente, certificado emitido— es visible en los registros de *Certificate Transparency*, y un SOC competente la verá. Si la campaña no está coordinada, generas un incidente real.
>
> En **bug bounty**, directamente: el phishing está fuera de alcance en prácticamente todos los programas. No se usa.

La contramedida y cómo se detecta esta infraestructura, desde el otro lado, en [[02 - Detectar y frenar un ataque AiTM|la tercera nota]].

> [!info]+ Fuentes
> - [Evilginx (kgretzky)](https://github.com/kgretzky/evilginx2) · [breakdev.org](https://breakdev.org/) (blog del autor)
> - Versión, fecha de publicación de `v3.3.0` y el hecho de que el repositorio solo contiene `phishlets/example.yaml`, verificados contra la API de GitHub el 2026-12-17.
> - [NIST SP 800-63B-4](https://pages.nist.gov/800-63-4/sp800-63b.html) para la definición de resistencia a phishing y la exclusión de los autenticadores de salida tecleada.
