---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Logica-de-Negocio
  - Tipo/Introduccion
Descripción: "Por qué los bugs de lógica de negocio son invisibles para los escáneres y cómo pensarlos como violación de invariantes que el desarrollador dio por sentadas"
Fecha de actualización: 2026-12-29
Nota previa: ""
Nota siguiente: "[[01 - Parameter tampering y mass assignment]]"
Area: "[[Lógica de negocio.base|Lógica de negocio]]"
---

Un **bug de lógica de negocio** es <mark style="background: #ADCCFFA6;">un fallo en las reglas y el flujo que la aplicación implementa, no en un componente técnico</mark>. No hay un carácter que escapar ni un parser que confundir: la petición es sintácticamente perfecta y el servidor hace exactamente lo que el código ordena. El problema es que el código asumió algo que el atacante no respeta. Por eso es la clase de vulnerabilidad que <mark style="background: #FFB86CA6;">ningún escáner automático detecta</mark> y donde un pentester senior marca la diferencia: requiere entender **qué se supone que hace el negocio** y buscar dónde esa suposición no se valida.

# El modelo mental: invariantes rotas

La forma productiva de cazar lógica es pensar en **invariantes** — afirmaciones que el desarrollador cree siempre ciertas:

- "El precio que paga el usuario es el que figura en el catálogo."
- "La cantidad de un producto es un entero positivo."
- "Para llegar al paso 3 del checkout hay que haber pasado por el 1 y el 2."
- "Un cupón se aplica una sola vez."
- "El usuario sólo modifica su propio perfil, y sólo los campos del formulario."

<mark style="background: #8000E1A6;">Cada invariante que el servidor **no comprueba explícitamente** es un bug.</mark> El desarrollador la da por garantizada porque "la interfaz no deja hacer otra cosa" — pero tú no usas la interfaz, usas [[05 - Repeater - repetir y modificar peticiones|Repeater]]. El cliente web (JavaScript, campos ocultos, deshabilitados, validación de formulario) **no es un control de seguridad**; es una sugerencia que el servidor debe re-verificar y a menudo no lo hace.

# Por qué los escáneres no los ven

Un escáner busca **patrones**: un `'` que rompe una consulta, un `<script>` que se refleja, una cabecera que falta. La lógica de negocio no tiene patrón universal: el fallo de que "cantidad = -5 descuenta dinero" es idéntico, byte a byte, a una petición legítima salvo por el signo, y sólo es un bug **en este dominio concreto**. <mark style="background: #FFB86CA6;">Entender el contexto de negocio es irreemplazable</mark> — es exactamente lo que una herramienta no tiene y un humano sí.

# Taxonomía operativa (lo que desarrolla este sub-tema)

Agrupo los bugs de lógica en **siete familias**, que son el índice de las notas siguientes. Las cuatro primeras son las clásicas, que se dan en cualquier aplicación; las tres siguientes son las que concentran el dinero en los objetivos de 2026 —comercio electrónico y SaaS B2B— y las que el material de formación no cubre, porque los cursos enseñan aplicaciones de un solo usuario y sin pasarela de pago:

| Familia | Invariante que se viola | Nota |
| - | - | - |
| **Parameter tampering / mass assignment** | "el usuario sólo toca los campos previstos" | [[01 - Parameter tampering y mass assignment\|01]] |
| **Flujo y máquina de estados** | "los pasos ocurren en orden" | [[02 - Fallos de flujo y máquina de estados\|02]] |
| **Numéricos, moneda y cantidad** | "los números tienen el rango/signo esperado" | [[03 - Bugs numéricos, de moneda y de cantidad\|03]] |
| **Límites, descuentos y concurrencia** | "este recurso se consume una vez" | [[04 - Abuso de límites, descuentos y concurrencia de negocio\|04]] |
| **Pagos y pasarelas** | "si el pedido está pagado, el dinero llegó" | [[05 - Lógica de pagos y pasarelas\|05]] |
| **Idempotencia y reintentos** | "esta petición se procesa una sola vez" | [[06 - Idempotencia, reintentos y webhooks\|06]] |
| **Multi-tenant y organización** | "cada cliente sólo ve y toca lo suyo" | [[07 - Lógica multi-tenant y de organización\|07]] |

El [[11 - Encadenamiento de IDOR|control de acceso roto]] (IDOR, privilege escalation) es pariente cercano —también es "lógica"— pero tiene sub-tema propio; aquí nos centramos en las reglas de **negocio y parámetros**, no en la autorización por objeto.

# Metodología de caza en una frase

<mark style="background: #FF5582A6;">Mapea el flujo que el negocio *quiere* que sigas, y luego hazlo mal **a propósito**</mark>: salta pasos, repite acciones, manda valores imposibles (negativos, cero, enormes, del tipo equivocado), cambia campos que la interfaz no deja cambiar, y reordena las peticiones. Cada vez que el servidor **acepta** algo que un usuario honesto no podría provocar, tienes un candidato. El detalle de la metodología va en [[08 - Detección y metodología de la lógica de negocio|la nota de detección]].

> [!important]+ Impacto y por qué paga
> Los logic bugs suelen tener **impacto directo en dinero o en datos**: comprar gratis, generar saldo, saltar el pago, acceder a funciones de pago sin pagar, o tomar cuentas encadenando con otros bugs. En bug bounty están entre los mejor pagados porque son **específicos del objetivo** (no se parchean con una regla de WAF genérica) y porque demuestran impacto de negocio tangible, que es lo que mueve a un triager a subir la severidad.

> [!info]+ Fuentes
> - [PortSwigger — Business logic vulnerabilities](https://portswigger.net/web-security/logic-flaws)
> - [OWASP WSTG — Business Logic Testing](https://owasp.org/www-project-web-security-testing-guide/stable/4-Web_Application_Security_Testing/10-Business_Logic_Testing/)

> [!info]+ El procedimiento completo
> El procedimiento completo —entender el dominio, enumerar invariantes y mapear flujos— está en [[10 - Playbook de lógica de negocio]].
