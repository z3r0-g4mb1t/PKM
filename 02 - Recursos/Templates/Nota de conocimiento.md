---
tags:
  - 
  - 
Descripción: ""
Fecha de actualización: {{date:YYYY-MM-DD}}
Nota previa: ""
Nota siguiente: ""
Area: ""
---

> [!warning]- Antes de borrar este callout — las 5 que más se olvidan
> 1. **`tags`**: reutilizar, no inventar. Comprobar variantes con `obsidian tags` o `grep -rn "^  - <candidato>$"`. Kebab-case con iniciales en mayúscula, sin espacios. **Nunca padre e hijo a la vez** (`IA` + `IA/LLM` está prohibido: va solo el hijo).
> 2. **`Descripción`**: obligatoria, ≤180 caracteres, **sin punto final**, entre comillas dobles. Dice *qué resuelve* la nota, no repite el título.
> 3. **`Area`**: siempre a un `.base` **Level 2** y **siempre con alias** — `"[[XSS.base|XSS]]"`. Sin alias el filtro no casa y la nota desaparece del índice. Si el Level 2 no existe, crearlo *antes* que la nota.
> 4. **`Nota previa` / `Nota siguiente`**: nombre exacto del fichero vecino. La última de la cadena apunta al `.base` del sub-tema; la primera deja `Nota previa` vacía. Invariante: si `X.next = Y`, entonces `Y.prev = X` — hay que editar **las dos** notas.
> 5. **`Tipo/…`**: solo si la nota es uno de los 5 ejes (`Introduccion`, `Deteccion`, `Defensa`, `Arsenal`, `Playbook`). Una nota de técnica o payload **no lleva `Tipo/`**: es el caso por defecto.

# <!-- Título, igual que el nombre del fichero sin el NN -->

<!-- Entrada: qué es esto y por qué importa, en 2-4 frases. Una definición va en azul:
     <mark style="background: #ADCCFFA6;">definición</mark> -->

## <!-- Sección -->

<!-- Colores (significado fijo, no decorar):
     #ADCCFFA6 definición · #FFB8EBA6 matiz · #FFB86CA6 impacto
     #8000E1A6 consecuencia · #FF5582A6 hallazgo accionable o crítico
     Densidad orientativa: 8-15 marks en una nota de 1000-1500 palabras. -->

<!-- Preferir tabla o Mermaid antes que un párrafo denso.
     Bloques de código SIEMPRE con lenguaje: ```bash, ```python, ```http… -->

## Fuentes

<!-- Formato por-claim. OJO: si esta nota es síntesis propia de muchas fuentes,
     citar inline en el cuerpo es válido (ver § Deuda abierta de CLAUDE.md). -->

- [<título>](<url>)
