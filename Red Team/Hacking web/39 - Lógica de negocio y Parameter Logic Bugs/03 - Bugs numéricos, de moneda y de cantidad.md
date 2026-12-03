---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Logica-de-Negocio
Descripción: "Signos negativos, overflow, redondeo y confusión de moneda: cómo un campo numérico mal validado se convierte en dinero gratis o saldo infinito"
Fecha de actualización: 2026-12-03
Nota previa: "[[02 - Fallos de flujo y máquina de estados]]"
Nota siguiente: "[[04 - Abuso de límites, descuentos y concurrencia de negocio]]"
Area: "[[Lógica de negocio.base|Lógica de negocio]]"
---
---

Los campos numéricos concentran una familia entera de logic bugs porque el desarrollador valida el **formato** ("¿es un número?") pero no el **rango y el signo** que el negocio asume ("un número positivo, con dos decimales, por debajo del stock"). Cuando el dinero o la cantidad salen de esos límites tácitos, el resultado suele ser <mark style="background: #FFB86CA6;">dinero gratis, saldo generado de la nada o reembolsos inventados</mark>.

# Signo: la cantidad negativa

El bug más rentable y más común. Un carrito que acepta `quantity=-3`:

```http
POST /cart/add HTTP/1.1
Content-Type: application/json

{"item":"SKU-123","quantity":-3}
```

Si el total se calcula como `precio × cantidad`, una cantidad negativa produce un **total negativo** que, según el flujo, <mark style="background: #FFB86CA6;">se abona al usuario</mark> o reduce el total de otros artículos hasta dejar la compra gratis. Variantes: transferencias con importe negativo (envías −100 € a otra cuenta = te llega 100 €), reembolsos con cantidad mayor que la comprada.

# Rango: overflow y underflow

Si el back-end usa un entero de ancho fijo (`int32`, `int64`) para `cantidad × precio` o para un saldo, un valor enorme puede **desbordar** y envolver a un número pequeño o negativo:

- `quantity = 2147483647` (`INT_MAX`) y un precio > 1 → el producto desborda `int32` y el total "da la vuelta".
- Saldos que al sumar superan el máximo y pasan a negativo, o monederos que al restar por debajo de 0 hacen *underflow* a un saldo gigantesco (muy visto en contratos y en lógica de créditos).

<mark style="background: #8000E1A6;">El patrón es siempre "el número salió del dominio que el tipo y la regla daban por imposible".</mark>

# Precisión: redondeo y truncamiento

El dinero con decimales invita a fallos de redondeo:

- Operaciones que **truncan** fracciones de céntimo a tu favor repetidas muchas veces (el clásico *salami slicing*).
- Enviar más decimales de los que la moneda admite: `amount=0.009` que redondea a `0.01` cobrado pero `0` real, o descuentos porcentuales que por redondeo dejan el precio en 0.
- Notación que el parser acepta pero la validación no previó: `1e3` (=1000), `0x10`, `+10`, ceros a la izquierda `007`, espacios, o un **array** donde se esperaba un escalar (`quantity[]=1&quantity[]=-1`) que algunos backends suman o colapsan mal.

# Moneda: la confusión de divisa

Si el importe y la **moneda** viajan por separado y no se validan juntos, puedes <mark style="background: #FFB86CA6;">pagar `100` en una divisa débil y que te acrediten `100` en una fuerte</mark>, o cambiar el campo `currency` tras fijar el precio. También: productos con precio en una moneda y pago procesado asumiendo otra.

# Matriz de prueba (aplícala a cada campo numérico)

| Clase | Valores a probar |
| - | - |
| Signo | `-1`, `-0.01`, `-999999` |
| Cero | `0`, `0.00` |
| Límites de tipo | `2147483647`, `2147483648`, `9999999999999999`, `-2147483648` |
| Precisión | `0.001`, `0.009`, `1.005`, muchos decimales |
| Formato | `1e3`, `0x10`, `+10`, `007`, `" 10"`, `10,00` |
| Estructura | `[1,-1]`, `{"$ne":0}`, string donde va número |
| Moneda | cambiar `currency`, desalinear precio/divisa |

<mark style="background: #FF5582A6;">Cada celda es un intento barato con impacto potencialmente económico directo.</mark>

> [!warning]+ Validación que de verdad cierra el hueco
> El servidor debe aplicar, **sobre el valor ya parseado**, los límites de negocio: `quantity >= 1`, tope por stock, tipo decimal con la escala de la moneda (`DECIMAL(10,2)`, nunca `float` para dinero), y recalcular todo total desde precios de la base de datos, nunca desde el cliente. Validar "es numérico" no basta. Esto se verifica bien en [[05 - Detección y metodología de la lógica de negocio|whitebox]] mirando el tipo de dato del saldo y dónde se aplican las cotas.

> [!info]+ Fuentes
> - [PortSwigger — Low-level logic flaws (integer / rounding)](https://portswigger.net/web-security/logic-flaws/examples#excessive-trust-in-client-side-controls)
> - [OWASP WSTG — Business Logic Data Validation](https://owasp.org/www-project-web-security-testing-guide/stable/4-Web_Application_Security_Testing/10-Business_Logic_Testing/01-Test_Business_Logic_Data_Validation)
