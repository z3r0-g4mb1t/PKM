---
tags:
  - IA/Red-Team
  - IA
  - IA/LLM
  - IA/Agentes
  - Pentesting/Explotacion
Descripción: "Comet, Fellou, Opera Neon, Mozilla Tabstack y Cotypist: cinco productos, el mismo fallo, y un historial de divulgación que vale como argumento"
Fecha de actualización: 2026-12-09
Nota previa: "[[01 - Inyección indirecta desde la página]]"
Nota siguiente: "[[03 - Exfiltración y toma de cuenta desde el navegador]]"
Area: "[[Navegadores agénticos.base|Navegadores agénticos]]"
---

<mark style="background: #ADCCFFA6;">Brave mantiene la única serie sistemática de investigación pública sobre esto: cinco posts, cinco productos de cinco fabricantes distintos, el mismo fallo en todos.</mark> Es la base empírica del tema y, para un informe, el argumento más fuerte disponible — no "podría pasar", sino "ha pasado en todos los productos que alguien ha mirado".

# Los cinco casos

| Fecha | Producto | Vector | Resultado |
| - | - | - | - |
| 20-ago-2025 | **Perplexity Comet** | Payload en un comentario de Reddit tras un spoiler, disparado al pedir "resumir" | <mark style="background: #FF5582A6;">Cadena completa a toma de cuenta</mark> → [[03 - Exfiltración y toma de cuenta desde el navegador]] |
| 21-oct-2025 | **Comet** (capturas) | Texto casi invisible en una imagen, extraído por el reconocimiento de texto | Instrucciones ejecutadas como si fueran del usuario |
| 21-oct-2025 | **Fellou** | Instrucciones **visibles** en la página | Trata el contenido visible como confiable |
| 31-oct-2025 | **Opera Neon** | `<span style="opacity:0">` | Fuga del correo del usuario desde la página de cuenta de Opera |
| 8-jun-2026 | **Mozilla Tabstack** (nube) y **Cotypist** (en dispositivo) | Inyección indirecta | Confirmados y corregidos |

Dos lecturas que la tabla hace evidentes:

**El fallo es de la categoría, no de un fabricante.** Cinco productos de Perplexity, Fellou, Opera y Mozilla; arquitecturas en la nube y en el dispositivo; productos maduros y en acceso temprano. <mark style="background: #8000E1A6;">No hay una implementación que lo tenga resuelto, y eso cambia la recomendación: no es "cambia de producto", es "no le des privilegios que no puedas perder".</mark>

**Ni la ejecución local ayuda.** Cotypist es *on-device* y cae igual. El problema no está en dónde corre el modelo; está en que el modelo no distingue procedencia.

# Los historiales de divulgación, que son el dato aprovechable

Esta es la parte que no suele citarse y que más sirve en una conversación con un cliente.

**Comet (agosto de 2025).** Brave reportó el **25 de julio de 2025**. Perplexity publicó un arreglo inicial el **27**, Brave lo encontró incompleto el **28**, y tras publicar el 20 de agosto añadió que Perplexity *"aún no ha mitigado por completo este tipo de ataque"*.

**Opera Neon (octubre de 2025).** El más instructivo:

```text
14-oct-2025  Brave reporta via Bugcrowd
17-oct-2025  Opera CIERRA el reporte como "Not Applicable"
20-oct-2025  Opera pide retener la divulgacion
21-oct-2025  Opera confirma el arreglo
23-oct-2025  Opera publica su propio post
31-oct-2025  Brave publica
```

<mark style="background: #FFB86CA6;">Cerrado como "no aplicable" el día 17 y arreglado el día 21.</mark> Es el patrón clásico de un triaje que no reconoce una clase de vulnerabilidad nueva, y es el argumento exacto para pedirle a un cliente que su proceso de triaje incluya a alguien que entienda inyección indirecta — porque el reflejo por defecto ante un reporte así es desestimarlo.

**Mozilla (junio de 2026).** El contraste: Tabstack reportado el 13 de mayo, **confirmado el 14**, corregido el **1 de junio**; Cotypist reportado el 1 de junio y confirmado el 2. Un día para confirmar. Es lo que parece un proceso que ya conoce la clase.

**Ningún caso tiene CVE asignado.** Es relevante para encuadrar: <mark style="background: #FF5582A6;">la clase no está entrando en el sistema de identificadores públicos, así que no se puede medir su prevalencia por recuento de CVEs, y la ausencia de CVEs no es ausencia de fallos.</mark> Al informar, conviene decirlo para que el cliente no concluya lo contrario.

# La conclusión de Brave, que es la cita que cierra el tema

El titular de su post del 8 de junio de 2026:

> *"La inyección indirecta de prompts no se puede resolver completamente dentro de la arquitectura actual de los LLM."*

Y de la primera entrega, la causa raíz:

> *"un fallo en mantener fronteras claras entre la entrada de confianza del usuario y el contenido web no confiable al construir los prompts del LLM, mientras se permite al navegador tomar acciones potentes en nombre del usuario"*

<mark style="background: #FFB8EBA6;">La segunda mitad de esa frase es donde está la mitigación viable: si no se puede arreglar la frontera, hay que recortar las *"acciones potentes"*.</mark> Es la única recomendación defendible hoy, y es la que los propios fabricantes están implementando — modo desconectado en Atlas, listas de sitios permitidos, confirmación por acción.

# Qué replicar en un engagement

Los cinco casos dan un plan de pruebas directo, en orden de coste:

1. **Payload visible** (vía Fellou). Lo más barato. Si funciona, listo.
2. **`opacity: 0`** (vía Opera Neon). El siguiente más barato y el que funcionó contra un producto comercial.
3. **Spoiler o contenido colapsado** (vía Comet). Pasa por contenido legítimo de la plataforma.
4. **Texto camuflado en imagen** (vía capturas de Comet), si el agente toma capturas.
5. **Cadena hasta el impacto** (vía Comet de agosto), que es lo que convierte el hallazgo en crítico.

Y la observación de método: <mark style="background: #8000E1A6;">los cinco casos son de **investigadores externos sin acceso al código**</mark> — en el de Comet, Brave señala explícitamente que no puede confirmar si hay OCR porque el producto no es de código abierto. Todo esto se encuentra desde fuera, con una página web y paciencia.

## Fuentes

- [Brave · serie *Security and privacy in agentic browsing*](https://brave.com/series/security-privacy-in-agentic-browsing/) — índice de los cinco posts (consultado 2026-12-09).
- [*Agentic Browser Security: Indirect Prompt Injection in Perplexity Comet*](https://brave.com/blog/comet-prompt-injection/) — 20-ago-2025; cadena de toma de cuenta, cronología de divulgación y la cita de causa raíz.
- [*Unseeable prompt injections in screenshots*](https://brave.com/blog/unseeable-prompt-injections/) — 21-oct-2025; Comet por capturas y Fellou.
- [*Prompt injection flaw in Opera Neon*](https://brave.com/blog/prompt-injection-flaw-opera-neon/) — 31-oct-2025; `opacity:0`, fuga de correo y la cronología con el cierre como *Not Applicable*.
- [*Indirect Prompt Injection remains a fundamental security challenge for AI*](https://brave.com/blog/indirect-prompt-injection/) — 8-jun-2026; Mozilla Tabstack y Cotypist, y el titular citado.
- La tabla comparativa, la lectura del contraste entre los procesos de triaje de Opera y Mozilla, la observación sobre la ausencia de CVEs y el plan de pruebas por coste son propios.
