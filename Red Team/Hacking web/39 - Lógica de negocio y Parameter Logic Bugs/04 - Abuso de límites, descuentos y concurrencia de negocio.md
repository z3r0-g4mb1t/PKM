---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Logica-de-Negocio
Descripción: "Cupones reutilizados o apilados, límites de uso saltados y el canje único convertido en múltiple vía condiciones de carrera: donde la lógica se encuentra con la concurrencia"
Fecha de actualización: 2026-12-21
Nota previa: "[[03 - Bugs numéricos, de moneda y de cantidad]]"
Nota siguiente: "[[05 - Lógica de pagos y pasarelas]]"
Area: "[[Lógica de negocio.base|Lógica de negocio]]"
---

Muchas reglas de negocio son **límites de uso**: un cupón por cliente, un bono por cuenta, tres intentos de descarga, un retiro por debajo del saldo. El desarrollador asume que el límite se respeta porque "la app lo comprueba antes". Esta nota reúne dos ataques que lo rompen: el **abuso de la lógica de descuentos/límites** y su versión más fina, la **condición de carrera de negocio**, donde haces que la comprobación y la acción se solapen.

# Abuso de cupones, bonos y límites

El catálogo de movimientos:

- **Reutilizar** un cupón de un solo uso: ¿se invalida de verdad tras aplicarlo, o sólo desaparece de la interfaz? Reenvía la petición de aplicación.
- **Apilar** varios cupones que deberían ser excluyentes (`SAVE10` + `SAVE10` + `WELCOME`) hasta que el total baje de lo razonable, o incluso a **cero / negativo** (enlaza con [[03 - Bugs numéricos, de moneda y de cantidad|cantidades negativas]]).
- **Cupón fuera de su ámbito**: uno emitido para otro producto, categoría, usuario o región, aplicado donde no toca.
- **Saldo de gift card / monedero**: aplicar la misma tarjeta a dos compras simultáneas, o gastar más de lo que contiene.
- **Límites de cuenta** sorteados creando cuentas desechables o cambiando el identificador que el límite usa como clave (email con `+alias`, mayúsculas, puntos en Gmail).

<mark style="background: #FFB86CA6;">La pregunta clave siempre es: ¿cuál es la **clave** del límite y puedo variarla o resetearla?</mark>

## Taxonomía de la clave, y cómo se rompe cada una

Convertir esa pregunta en método es enumerar sobre qué se cuenta el límite y atacar esa dimensión:

| Clave del límite | Cómo se varía |
| - | - |
| **Cuenta de usuario** | Registrar cuentas desechables; o la misma cuenta vista como distinta (ver abajo) |
| **Email** | `+alias`, puntos en Gmail, mayúsculas, dominios equivalentes, Unicode con normalización distinta al comparar y al guardar |
| **Dirección IP** | Proxy, VPN, `X-Forwarded-For` si el servidor se lo cree, rotación por API Gateway ([[07 - Defensas anti-fuerza-bruta\|fireprox y sucesores]]) |
| **Sesión / cookie** | Nueva sesión anónima por intento |
| **Tarjeta de pago** | Otra tarjeta, o la misma tokenizada por otra vía |
| **Dispositivo / huella** | Limpiar `localStorage`, cambiar el *fingerprint* |
| **Dominio de la organización** | Un subdominio, o un dominio de correo público ([[07 - Lógica multi-tenant y de organización\|multi-tenant]]) |
| **El propio recurso** (cupón, bono) | Que no se invalide al usarlo, o que la invalidación no sea atómica |

<mark style="background: #8000E1A6;">El patrón que une a todas: el límite se cuenta sobre algo que el atacante controla o puede multiplicar.</mark> Un límite solo es un límite si su clave es algo escaso y verificado — y casi nada lo es.

# La condición de carrera de negocio

Aquí vive el hallazgo que de verdad distingue a un senior. Un canje "de un solo uso" se implementa casi siempre como:

```text
1) LEER   saldo/estado del cupón   → "disponible"
2) DECIDIR  if disponible then ...
3) ESCRIBIR  marcar como usado / descontar saldo
```

Entre el paso 1 y el 3 hay una ventana (TOCTOU, ver [[00 - Fundamentos de Race Conditions (TOCTOU)|fundamentos de race conditions]]). Si lanzas **N peticiones en paralelo**, varias leen "disponible" **antes** de que ninguna escriba "usado", y todas pasan la comprobación: <mark style="background: #FFB86CA6;">canjeas N veces un recurso único</mark> — aplicas 50 veces un cupón, retiras el saldo varias veces, generas múltiples reembolsos, inflas un rating.

La fiabilidad de la ventana cambió con el [[02 - El single-packet attack (modernización 2023)|single-packet attack]] (Kettle, 2023): sobre HTTP/2 se envían ~20-30 peticiones en **un solo paquete TCP**, eliminando el *jitter* de red y maximizando el solape. Antes se usaba la técnica *last-byte sync*; hoy el single-packet es el estándar y <mark style="background: #8000E1A6;">convierte carreras que "a veces salían" en explotación fiable</mark>.

```mermaid
sequenceDiagram
    participant A as Atacante (20 req en 1 paquete)
    participant S as Servidor
    A->>S: aplicar cupón (x20 simultáneas)
    Note over S: las 20 LEEN "disponible"<br/>antes de que ninguna ESCRIBA "usado"
    S-->>A: 20 × descuento aplicado ✅
```

# Herramienta

- **Burp Repeater → "Send group in parallel"** (modo single-packet nativo desde Burp 2023+) para disparar un grupo de peticiones a la vez.
- **Turbo Intruder** con `engine=Engine.BURP2` y `race()`/gate, o el script `race-single-packet-attack.py` de PortSwigger.
- Observa el resultado: cuántos canjes/descuentos se aplicaron frente al límite declarado.

> [!warning]+ Qué lo corta (y por qué el dev suele fallar)
> La defensa correcta no es "comprobar antes": es **atomicidad**. Un `UPDATE cupones SET usado=1 WHERE id=? AND usado=0` que sólo afecta filas si aún estaba libre, o un bloqueo de fila (`SELECT ... FOR UPDATE`), o una restricción `UNIQUE` sobre (cupón, usuario) que haga fallar el segundo canje. Un `if` en código de aplicación seguido de un `save()` **no** es atómico. Cross-link con la [[03 - Detección, prevención y arsenal de Race Conditions|prevención de race conditions]].

> [!info]+ Fuentes
> - [PortSwigger — Race conditions (limit overrun / single-packet)](https://portswigger.net/web-security/race-conditions)
> - [James Kettle — Smashing the state machine: the true potential of web race conditions (2023)](https://portswigger.net/research/smashing-the-state-machine)
