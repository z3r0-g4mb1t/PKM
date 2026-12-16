---
tags:
  - Wi-Fi/Evil-Twin
  - Pentesting/Explotacion
Descripción: "Por qué un proxy inverso derrota al MFA basado en códigos, qué cambió entre evilginx 1 y 3, y el problema real que nadie menciona: los phishlets"
Fecha de actualización: 2026-12-16
Nota previa: "[[07 - Portales hostiles y entrega de carga]]"
Nota siguiente: "[[09 - Hardware de campo - Flipper, ESP32 y Pineapple]]"
Area: "[[Evil Twin.base|Evil Twin]]"
---

Un portal de phishing clásico captura usuario y contraseña, y con MFA activado eso ya no sirve de nada. <mark style="background: #ADCCFFA6;">Un **proxy inverso** sí: se sitúa entre la víctima y el servicio real, reenvía todo en ambos sentidos y se queda con la **cookie de sesión** que el servicio emite *después* de un MFA correcto</mark>. El código de seis dígitos se usa una vez, legítimamente, y la sesión resultante vale para el atacante.

Esa es la técnica que MITRE llama *Adversary-in-the-Middle* (T1557), y Evilginx es su implementación de referencia.

# Por qué funciona

```mermaid
sequenceDiagram
    participant V as Víctima
    participant E as Evilginx
    participant R as Servicio real
    V->>E: Abre el enlace señuelo
    E->>R: Pide la página de login
    R->>E: Login real
    E->>V: Login real, reescrito al dominio del atacante
    V->>E: Usuario + contraseña
    E->>R: Usuario + contraseña
    R->>E: "Introduce el código MFA"
    E->>V: "Introduce el código MFA"
    V->>E: Código válido
    E->>R: Código válido
    R->>E: Set-Cookie: sesión autenticada
    Note over E: ✓ Cookie capturada
    E->>V: Redirige al servicio real
```

<mark style="background: #8000E1A6;">La víctima ve el sitio auténtico, porque *es* el sitio auténtico</mark>: todo el HTML, los certificados del dominio del atacante y el flujo completo son reales. No hay clon que mantener ni página que delate por un detalle visual.

| Tipo de MFA | ¿Lo derrota? |
| ----------- | ------------ |
| TOTP (app de códigos) | **Sí** |
| SMS / llamada | **Sí** |
| Notificación *push* de aprobación | **Sí** |
| *Number matching* (Microsoft) | **Sí**: el número se muestra y la víctima lo teclea |
| **FIDO2 / WebAuthn / passkeys** | **No** |

La última fila es la contramedida real y la única estructural: <mark style="background: #FFB86CA6;">WebAuthn vincula la credencial al **origen** (el dominio) con el que se registró</mark>. El navegador se niega a firmar para `acme-login.com` una credencial registrada en `acme.com`, y el proxy no puede falsificarlo porque la comprobación la hace el navegador, no el servidor. Es el argumento técnico que justifica la recomendación de passkeys en un informe.

# Qué versión es, de verdad

> [!warning]+ El repositorio se llama `evilginx2` y la herramienta es **Evilginx 3**
> El README del repositorio `kgretzky/evilginx2` se titula *"Evilginx 3.0"*, y su última release es **v3.3.0** (2 de abril de 2024). Buscar "evilginx2" y asumir la v2 lleva a documentación y a *phishlets* incompatibles.
>
> | Versión | Arquitectura |
> | ------- | ------------ |
> | Evilginx 1 (2017) | *"used a custom version of nginx HTTP server"* |
> | Evilginx 2 y 3 | *"fully written in GO as a standalone application, which implements its own HTTP and DNS server"* |
>
> Que implemente su propio servidor DNS es lo que lo hace cómodo: resuelve y emite certificados con ACME sin nginx ni certbot delante.

# El problema real: los phishlets

Un **phishlet** es el fichero YAML que describe qué dominios proxear, qué cabeceras reescribir y **qué cookies son la sesión**. Sin un phishlet correcto para el servicio objetivo, Evilginx no hace nada.

Y aquí está la parte que los tutoriales omiten. El autor, en el propio README:

> [!danger]+ El proyecto libre no mantiene phishlets
> *"I DO NOT offer support for providing or creating phishlets. I will also NOT help you with creation of your own phishlets. Please look for ready-to-use phishlets, provided by other people."*
>
> <mark style="background: #FF5582A6;">Los phishlets de los grandes proveedores se rompen constantemente</mark> —cada cambio en el flujo de login de Microsoft o Google los invalida— y los que circulan por GitHub suelen estar desfasados o sabotados. Mantener uno funcional para Entra ID es trabajo real y continuo.
>
> Desde 2025 existe **Evilginx Pro**, de pago, cuyo primer argumento de venta es precisamente una *"tested and maintained official phishlets database"*, junto a *"out-of-the-box phishing detection evasion (including Chrome's Enchanced Browser Protection)"*. Eso confirma, desde la propia fuente, que la versión libre no trae ninguna de las dos cosas.

Conclusión operativa: **presupuestar el phishlet como una tarea del engagement**, no como una descarga. Un plan que dé por hecho que "se usa evilginx y ya está" se queda sin ataque el primer día.

# Qué pinta esto en un evil twin

El enlace señuelo hay que entregarlo, y el AP hostil es un canal de entrega sin correo de por medio:

| Entrega | Cómo |
| ------- | ---- |
| **Portal cautivo que redirige al señuelo** | El usuario se "autentica en el Wi-Fi" con su cuenta corporativa |
| **DNS envenenado** | `login.microsoftonline.com` apunta al proxy → [[05 - La infraestructura del AP hostil]] |
| Correo o SMS | El camino habitual, sin Wi-Fi |

<mark style="background: #FFB8EBA6;">La segunda es la combinación potente y la más delicada</mark>: desde el AP hostil se controla la resolución de nombres, así que no hace falta que la víctima haga clic en nada raro — teclea el dominio real. El límite es el certificado: el navegador exige uno válido para ese nombre, y conseguirlo requiere una CA en la que el cliente confíe, que es el problema de [[06 - Del AP hostil al MITM]].

En la práctica, lo que funciona es la primera fila: el portal pide iniciar sesión "con la cuenta de la organización", y el dominio que se ve es el del atacante desde el principio.

# Detección

| Señal | Dónde |
| ----- | ----- |
| Inicio de sesión desde una IP y un *user agent* nuevos | Registros del IdP |
| **Token emitido y usado desde ASN distintos** | Entra ID Protection, *impossible travel* |
| Dominio recién registrado y parecido al corporativo | Monitorización de certificados (CT logs) |
| Sesión activa sin el dispositivo conforme | Acceso condicional por cumplimiento |

La fila del acceso condicional es la mitigación práctica mientras no haya passkeys: <mark style="background: #8000E1A6;">exigir un dispositivo registrado y conforme hace que la cookie robada no valga desde la máquina del atacante</mark>. No impide el robo, impide el uso.

El tratamiento del phishing desde el lado web —señuelos, dominios, y el 2FA en sí— está en [[10 - Phishing]] y en [[04 - Fuerza bruta de códigos 2FA y MFA]].

> [!info]+ Fuentes de esta nota
> Arquitectura de las versiones 1 frente a 2/3, la postura sobre *phishlets* y las características anunciadas de Evilginx Pro, citadas literalmente del [README de `kgretzky/evilginx2`](https://github.com/kgretzky/evilginx2), consultado el 2026-12-16. Versión v3.3.0 y su fecha (2024-04-02), de la API de GitHub. La integración oficial con Gophish, del mismo README: *"the official Gophish integration with Evilginx 3.3"*. La vinculación al origen de WebAuthn está en la [especificación de W3C](https://www.w3.org/TR/webauthn-3/), §*Relying Party Identifier*. Técnica *Adversary-in-the-Middle*, `T1557` en MITRE ATT&CK.
