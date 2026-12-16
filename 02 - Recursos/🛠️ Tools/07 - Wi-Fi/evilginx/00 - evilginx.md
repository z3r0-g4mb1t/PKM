---
tags:
  - Wi-Fi
  - Pentesting/Explotacion
  - Tipo/Introduccion
Descripción: "El proxy inverso que roba sesiones con MFA ya resuelto: el lío de nombre entre evilginx2 y Evilginx 3, y el problema de los phishlets que lo condiciona todo"
Fecha de actualización: 2026-12-16
Nota previa: 
Nota siguiente: 
Area: "[[evilginx.base|evilginx]]"
---

<mark style="background: #ADCCFFA6;">`evilginx` se pone entre la víctima y el servicio real, reenvía todo en ambos sentidos y se queda con la **cookie de sesión** que el servicio emite después de un MFA correcto</mark>. La víctima ve el sitio auténtico porque lo es; el código de seis dígitos se usa una vez, legítimamente, y la sesión resultante vale para el atacante.

| | |
| - | - |
| Repositorio | [`kgretzky/evilginx2`](https://github.com/kgretzky/evilginx2) |
| **Versión real** | **v3.3.0** (2024-04-02) |
| Último *push* | 2026-06-10 |
| Estrellas | 16 071 |
| Lenguaje | Go |
| Licencia | BSD-3 |

# El nombre engaña

> [!warning]+ El repositorio se llama `evilginx2` y la herramienta es **Evilginx 3**
> El README de ese repositorio se titula *"Evilginx 3.0"*. Buscar "evilginx2" y asumir la versión 2 lleva a documentación y a *phishlets* incompatibles.
>
> | Versión | Arquitectura |
> | ------- | ------------ |
> | Evilginx 1 (2017) | *"used a custom version of nginx HTTP server"* |
> | Evilginx 2 y 3 | *"fully written in GO as a standalone application, which implements its own HTTP and DNS server"* |
>
> <mark style="background: #8000E1A6;">Que implemente su propio servidor DNS es lo que lo hace cómodo</mark>: resuelve y emite certificados con ACME sin nginx ni certbot delante.

# Qué MFA derrota y cuál no

| Tipo de MFA | ¿Lo derrota? |
| ----------- | ------------ |
| TOTP (app de códigos) | **Sí** |
| SMS o llamada | **Sí** |
| Notificación *push* de aprobación | **Sí** |
| *Number matching* de Microsoft | **Sí**: el número se muestra y la víctima lo teclea |
| **FIDO2 / WebAuthn / passkeys** | **No** |

<mark style="background: #FFB86CA6;">WebAuthn vincula la credencial al **origen** con el que se registró</mark>: el navegador se niega a firmar para `acme-login.com` una credencial registrada en `acme.com`, y la comprobación la hace el navegador, no el servidor, así que el proxy no puede falsificarla. Es el argumento técnico que justifica recomendar passkeys en un informe.

# El problema real: los phishlets

Un **phishlet** es el YAML que describe qué dominios proxear, qué cabeceras reescribir y qué cookies constituyen la sesión. Sin uno correcto para el servicio objetivo, la herramienta no hace nada.

> [!danger]+ El proyecto libre no mantiene phishlets, y lo dice su autor
> *"I DO NOT offer support for providing or creating phishlets. I will also NOT help you with creation of your own phishlets. Please look for ready-to-use phishlets, provided by other people."*
>
> <mark style="background: #FF5582A6;">Los phishlets de los grandes proveedores se rompen con cada cambio en el flujo de login</mark>, y los que circulan por GitHub suelen estar desfasados. Mantener uno funcional para Entra ID es trabajo continuo.

Desde 2025 existe **Evilginx Pro**, de pago, cuyos argumentos de venta confirman lo que la versión libre no tiene:

| Evilginx Pro anuncia | Lo que implica del gratuito |
| -------------------- | --------------------------- |
| *"Out-of-the-box phishing detection evasion (including Chrome's Enchanced Browser Protection)"* | El libre **no** evade la detección de Chrome |
| *"Tested and maintained official phishlets database"* | El libre **no** trae phishlets mantenidos |
| *"External DNS providers with multi-domain support"* | Limitación del libre |

<mark style="background: #FFB8EBA6;">Conclusión operativa: hay que **presupuestar el phishlet como una tarea del engagement**</mark>, no como una descarga. Un plan que da por hecho que "se usa evilginx y ya está" se queda sin ataque el primer día.

# Integración con Gophish

Hay una versión bifurcada de Gophish con integración oficial: *"the official Gophish integration with Evilginx 3.3"*, en [`kgretzky/gophish`](https://github.com/kgretzky/gophish). Permite enviar campañas cuyos enlaces son compatibles con los señuelos de Evilginx, lo que resuelve el seguimiento y la entrega.

# Qué pinta en un engagement de Wi-Fi

El enlace señuelo hay que entregarlo, y un AP hostil es un canal sin correo de por medio:

| Entrega | Viabilidad |
| ------- | ---------- |
| **Portal cautivo que redirige al señuelo** | <mark style="background: #8000E1A6;">La buena: el usuario "inicia sesión en el Wi-Fi"</mark> |
| DNS envenenado hacia el proxy | Limitada: hace falta un certificado válido para el nombre real |
| Correo o SMS | El camino habitual, sin Wi-Fi |

La primera funciona porque muchos portales corporativos de invitados ofrecen "iniciar sesión con la cuenta de la organización", y el usuario está entrenado para hacerlo → [[06 - Evil twin contra una red con portal]].

# Alcance

> [!danger]+ Esto recoge credenciales de personas
> Un proxy inverso captura credenciales y sesiones reales de usuarios concretos. Excede casi siempre el alcance de un pentest de Wi-Fi y entra en ingeniería social, con implicaciones de protección de datos.
>
> Lo razonable es acordar cuentas de prueba o un grupo avisado, y demostrar la viabilidad sin recoger nada real → [[00 - Metodología de un engagement Wi-Fi]].

El tratamiento completo del ataque, con la detección desde el lado del IdP, está en [[08 - evilginx y el robo de sesión con MFA]].

> [!info]+ Fuentes de esta nota
> Arquitectura de las versiones 1 frente a 2/3, la postura del autor sobre los *phishlets*, las características anunciadas de Evilginx Pro, la integración con Gophish y la licencia BSD-3, citadas del [README de `kgretzky/evilginx2`](https://github.com/kgretzky/evilginx2), consultado el 2026-12-16. Versión v3.3.0 (2024-04-02), último *push* y estrellas, de la API de GitHub la misma fecha. La vinculación al origen de WebAuthn, de la [especificación de W3C](https://www.w3.org/TR/webauthn-3/).
