---
name: pkm-note-format
description: Use when creating, editing or reviewing any note inside this PKM (Obsidian vault). Triggers on phrases like "crea una nota", "escribe la nota de X", "revisa el formato", "actualiza esta nota". Defines the exact frontmatter, color glossary, callouts, code blocks and image rules.
---

# Formato de nota del PKM

Aplicar **siempre** que se cree o modifique una nota `.md` dentro del vault `C:\Users\z3r0\Documents\PKM\`.

## Esqueleto obligatorio

```markdown
---
tags:
  - <tag-primario>
  - <tag-fase-pentesting> o <tag-específico-blue-team>
  - <Tipo/…>                     # solo si NO es una nota de técnica
Descripción: "<una frase, ≤180 caracteres, sin punto final>"
Fecha de actualización: YYYY-MM-DD
Nota previa: "[[<nota anterior o vacío>]]"
Nota siguiente: "[[<nota siguiente o vacío>]]"
Area: "[[<MOC>.base|<MOC alias>]]"
---

<contenido>
```

### Campos del frontmatter

> Para escribir frontmatter desde la CLI oficial: `obsidian property:set file="X" name="Nota siguiente" value="[[Y]]"`. Para crear una nota nueva con frontmatter inicial, **preferir `Write` directo** — es más eficiente que múltiples `obsidian property:set`. Usar la CLI para retoques posteriores.

- **`tags`**: lista YAML. Reusar tags existentes antes de inventar nuevos — buscar con `Grep` pattern `^  - <candidato>$` sobre el vault o con `obsidian tags`. Tags más comunes en `Hacking web/`:
  - Categoría: `Web/Red-Team`, `Pentesting`, `Linux`.
  - Fase del pentest: `Pentesting/Enumeracion`, `Pentesting/Explotacion`, `Pentesting/Post-Explotacion`, `Pentesting/Reporting`.
  - Tema específico: `XSS`, `SQLi`, `Fuzzing`, `Introduccion`.
- **`Descripción`**: **obligatoria**. Una frase de ≤180 caracteres, **sin punto final**, que diga qué resuelve la nota — es la columna que hace legibles los 124 índices `.base`; sin ella el nombre del fichero es lo único que distingue una nota de otra. Entre comillas dobles, con las comillas internas en simple. No repetir el título: si la nota se llama `03 - XSS basado en DOM`, la descripción dice *qué es* y *cuándo importa*, no "nota sobre XSS basado en DOM".
- **`tags` de tipo (`Tipo/…`)**: eje ortogonal que marca la **clase** de nota. **Cinco valores y solo para la excepción** (ADR 067): `Tipo/Deteccion` (las **medidas defensivas** que hay que detectar y evadir: qué telemetría deja el ataque, qué regla lo caza y cómo se evade hoy. <mark style="background: #FF5582A6;">No es la detección de la vulnerabilidad</mark> — una nota «Detección de SQLi / de Command Injection» es metodología ofensiva de descubrimiento y **no lleva `Tipo/`**, igual que cualquier nota de técnica, ADR 073), `Tipo/Arsenal` (herramientas del tema, con el comando y el criterio de elección), `Tipo/Playbook` (el procedimiento de principio a fin del sub-tema: línea principal, ramas con su disparador y criterio de abandono — es lo que lee `pkm-copilot` en modo atasco), `Tipo/Defensa` (prevención/mitigación/hardening) y `Tipo/Introduccion` (puerta de entrada del sub-tema). **Una nota de técnica o payload NO lleva `Tipo/`** — es el caso por defecto. `Tipo/Proyecto` existe pero **no es un eje**: marca la nota-artefacto de portfolio.
  - Estos tags alimentan las tarjetas de ejes de la Home, que miden **cobertura**: de los 274 sub-temas (`.base` Level 2) del vault, cuántos tienen ya una nota de ese eje. Antes de dar de alta un `Tipo/` nuevo, comprobar que arranca con masa real: un eje con 3 notas es uno de los «tags de un solo uso» que la auditoría marca como deuda.
- **`Fecha de actualización`**: formato estricto `YYYY-MM-DD`. Hoy = obtener fecha del sistema.
- **`Nota previa`**: nombre EXACTO de la nota anterior en la cadena Zettelkasten, entre `"[[ ]]"`. Vacío sin comillas si es la primera del tema.
- **`Nota siguiente`**: ídem para la siguiente. Vacío si es la última.
- **`Area`**: enlace al `.base` **Level 2** del sub-tema. La jerarquía tiene **3 niveles** (Level 0 panel de área → Level 1 índice de tema → Level 2 índice de sub-tema, ver skill `pkm-bases` y ADR 009) y **solo el Level 2 recibe `Area`**: los Level 0/1 (`Red-Team.base`, `Web Pentesting.base`, `Tools.base`…) agregan otros `.base`, no notas.
  - **Siempre con alias**: `"[[XSS.base|XSS]]"`, `"[[SQLi Blind.base|SQLi Blind]]"`, `"[[Nmap.base|Nmap]]"`. Sin alias (`"[[X.base]]"`) el filtro del `.base` no casa y la nota desaparece del índice.
  - **Siempre a un `.base`**, nunca a una nota: `Area: "[[Wireshark]]"` es legacy roto; lo correcto es `"[[Wireshark.base|Wireshark]]"`.
  - Si el `.base` Level 2 del sub-tema **no existe** todavía, crearlo **antes** que la nota, con la plantilla canónica de la skill `pkm-bases` (3 columnas: `file.name`, `file.tags`, `Fecha de actualización`).
  - Cuando un sub-tema crece demasiado, se parte en **Level 2 hermanos** (`XSS` + `XSS Avanzado`), no en un Level 1 intermedio; y las notas afectadas migran su `Area` en lote.

## Glosario de colores (marks)

Sintaxis: `<mark style="background: #HEXVALUE;">texto</mark>`

**Cada color tiene un único significado.** No usar al azar.

| Color | Hex | Cuándo usar | Ejemplo |
| - | - | - | - |
| Azul claro | `#ADCCFFA6` | Definir un concepto / "qué es X" | `<mark style="background: #ADCCFFA6;">FFUF es un fuzzer web escrito en Go</mark>` |
| Rosa claro | `#FFB8EBA6` | Matices, condiciones, detalles importantes pero secundarios | `<mark style="background: #FFB8EBA6;">se encuentran muy comúnmente</mark>` |
| Naranja | `#FFB86CA6` | Impacto, criticidad, lo que el atacante consigue | `<mark style="background: #FFB86CA6;">ejecuta el código JavaScript malicioso</mark>` |
| Morado | `#8000E1A6` | Reformulación o consecuencia destacable, "esto significa que…" | `<mark style="background: #8000E1A6;">puede afectar a cualquier usuario</mark>` |
| Coral-rojo | `#FF5582A6` | Hallazgo accionable / "esto importa para los próximos pasos" o un resultado o error o cosa crítica | `<mark style="background: #FF5582A6;">posible punto de entrada</mark>` |

**Reglas de densidad**:
- Nota de 1000–1500 palabras → 8-15 marks total. No es es un intervalo estricto, es orientativo, pero no pasaría si se quedase por debajo o por arriba.
- No marcar oraciones completas; marcar la frase/cláusula clave.

## Callouts (Obsidian)

Sintaxis `> [!tipo]+` (expandido) o `> [!tipo]-` (colapsado). Tipos usados:

```markdown
> [!important]+
> Aclaración crítica o nota lateral que el lector debe ver de inmediato.

> [!warning]+
> Gotcha, edge case, comportamiento sorpresivo (WAF rompe el payload, navegador moderno bloquea, etc).

> [!success]+
> Interpretación de salida exitosa de una herramienta o ataque.

> [!info]+
> Contexto adicional, RFC, CVE, historia, lectura complementaria.

> [!example]+
> Ejemplo extenso de payload, comando o flujo.

> [!danger]+ o [!error]+
> Algo crítico que no se deba a hacer o con lo que se deba tener mucho cuidado, porque si no tiene consecuencias.
```

**Las palabras dentro de callouts NO cuentan** para la métrica 1000–1500 de teoría.

## Bloques de código

Lenguaje declarado siempre:

| Contenido | Tag |
| - | - |
| Comandos shell (con `$` o `#`) | `shell-session` |
| Comandos dde windows o Powershell | `powershell` |
| HTML | `html` |
| JavaScript | `javascript` o `js` |
| TypeScript | `typescript` o `ts` |
| SQL | `sql` |
| Petición/respuesta HTTP | `http` |
| Python | `python` |
| PHP | `php` |
| Go | `go` |
| Bash script (no interactivo) | `bash` |
| JSON | `json` |
| XML | `xml` |
| YAML | `yaml` |
| C, C++ y C# | `c`, `c++`, `c#` |
| GraphQL | `graphql` |
| Salida sin formato | `text` o sin tag |

Ejemplo:
````markdown
```shell-session
$ ffuf -u http://target/FUZZ -w wordlist.txt
```
````

## Enlaces internos

- A otra nota: `[[Nombre exacto]]` o `[[Nombre|alias]]`.
- A una nota que aún no existe: crear el wikilink igualmente — Obsidian lo mostrará como nota fantasma y servirá de TODO.
- A una sección de otra nota: `[[Nombre#Sección]]`.

## Imágenes

**Nunca enlazar a una URL remota: descargar siempre al vault.** En diciembre de 2026 HTB retiró la ruta `academy.hackthebox.com/storage/` y dejó **136 imágenes rotas de golpe** en 12 áreas. Un enlace remoto es una dependencia que caduca sin avisar.

- **Destino**: `03 - Archivos/Images/<Tema>/<fichero>`, anidando por sub-tema cuando hace falta (`Web-Pentesting/Proxies-web/`, `Machine-Learning/Fundamentos/`, `AI-Hacking/Ataques-a-datos/`). Carpeta por tema o herramienta, igual que `Nmap/` o `Wireshark/`.
- **Referencia**: ruta relativa a la raíz del vault, conservando el texto alternativo.
  ```markdown
  ![Descripción accesible breve](03 - Archivos/Images/<Tema>/<fichero>.png)
  ```
- **De dónde se descargan las de HTB**: el CDN actual es
  `https://cdn.services-k8s.prod.aws.htb.systems/content/modules/<id>/<file>`
  — mismo `<id>` de módulo y **mismo nombre de fichero** que la ruta vieja `/storage/modules/`; sólo cambian host y el segmento `storage`→`content`. Es público (no requiere sesión).
  ```shell-session
  $ curl -o "03 - Archivos/Images/<Tema>/<file>.png" \
        "https://cdn.services-k8s.prod.aws.htb.systems/content/modules/<id>/<file>.png"
  ```
- **Comprobar que es una imagen**, no una página de error: `file -b --mime-type <fichero>` debe devolver `image/*`. Un 404 de Laravel o un 403 de S3 se guardan igual de bien que un PNG y pasan desapercibidos.
- **Criterio**: incluir solo si aporta valor (diagramas, screenshots de UI relevante, matrices). Una captura de terminal trivial → bloque de código, no imagen.
- **Verificar que renderiza**: tras incrustar, comprobar que la imagen se ve y que la ruta existe. Una imagen rota resta más de lo que una buena aporta.
- **Diagramas**: se admiten propios (Mermaid, `.canvas`) o de fuentes citadas. Un buen gráfico (máquina de estados, flujo de protocolo, matriz) explica mejor que un párrafo denso — "todo entra mejor por los ojos".
- **Diagramas**: se admiten propios (Mermaid, `.canvas`) o de fuentes citadas. Un buen gráfico (máquina de estados, flujo de protocolo, matriz) explica mejor que un párrafo denso — "todo entra mejor por los ojos".

## Fuentes y atribución

Al enriquecer con contenido de fuera de HTB, **citar la fuente** para poder reconsultarla más tarde:

- Usar fuentes **actuales y de referencia** de la comunidad (PortSwigger, HackTricks, nmap.org, SANS, RFCs, advisories, blogs de investigación recientes). Evitar fuentes desactualizadas.
- **Atribución por-fuente**: si una nota mezcla varias fuentes, indicar en el texto **qué parte viene de cuál** (enlace inline, o callout `> [!info]+ Fuente: <url>`), no una lista genérica al final.

## Tablas

Para comparativas. Cabeceras cortas, ≤8 filas idealmente.

```markdown
| Tipo               | Descripción                  | Persistencia |
| ------------------ | ---------------------------- | ------------ |
| [[XSS Reflejado]]  | Refleja la entrada del user  | No           |
| [[XSS Almacenado]] | Persiste en backend          | Sí           |
```

## Voz y estilo

- Frases cortas, directas. Voz activa siempre que sea posible.
- Voz profesional, no académica: hablar al pentester operativo, no al estudiante motivado.
- Evitar:
  - "Como veremos a continuación…"
  - "Es importante destacar que…"
  - "En conclusión…"
  - "Ahora que ya hemos visto X, pasaremos a Y…"
- Preferir ejemplos concretos a explicaciones abstractas.

## Comprobación final (auto-check antes de marcar tarea completa)

- [ ] Frontmatter completo, fecha `YYYY-MM-DD`, `Area` apunta a un `.base` real.
- [ ] `Descripción` presente, ≤180 caracteres, sin punto final y sin repetir el título.
- [ ] `Tipo/…` puesto **solo** si la nota es introducción, detección, defensa o arsenal.
- [ ] 1000–1500 palabras de teoría (excluyendo callouts/código/enlaces/sintaxis).
- [ ] 4–8 marks con colores correctamente asignados.
- [ ] Bloques de código con lenguaje.
- [ ] Imágenes solo si aportan valor y **renderizan** correctamente.
- [ ] Fuentes externas citadas y atribuidas por-fuente.
- [ ] Enlaces `[[ ]]` apuntan a notas reales (o son fantasmas intencionales).
- [ ] Tags reutilizados, no inventados sin razón.
- [ ] Nota encadenada con `prev`/`next` correctamente (ver `zettelkasten-linking` skill).
