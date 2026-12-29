---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Supply-Chain
Descripción: "Entrada no confiable interpolada en un run de GitHub Actions, y la diferencia exacta entre pull_request y pull_request_target según la propia documentación"
Fecha de actualización: 2026-12-29
Nota previa: "[[01 - Dependency confusion y resolución de paquetes]]"
Nota siguiente: "[[03 - Abuso de infraestructura - features documentadas como superficie]]"
Area: "[[Supply chain web.base|Supply chain web]]"
---

Un workflow de GitHub Actions es un script que se genera y se ejecuta en una máquina con acceso a los secretos del repositorio. <mark style="background: #ADCCFFA6;">Cuando un valor controlado por un atacante se interpola en ese script, es una inyección de comandos</mark> — la misma clase que [[00 - Introducción a Command Injection|command injection]], en un sitio donde el intérprete corre con credenciales de despliegue.

# El mecanismo: `${{ }}` se expande **antes** de ejecutar

La clave está en el orden. Un `run:` no recibe el valor como variable: GitHub **sustituye textualmente** la expresión y después ejecuta el resultado como script. Por eso la documentación de GitHub plantea el arreglo exactamente así:

> *"the preferred approach to handling untrusted input is to set the value of the expression to an intermediate environment variable."*
>
> — [GitHub — Secure use reference](https://docs.github.com/en/actions/security-for-github-actions/security-guides/security-hardening-for-github-actions)

```yaml
      - name: Check PR title
        env:
          TITLE: ${{ github.event.pull_request.title }}
        run: |
          # usar "$TITLE", nunca ${{ ... }} dentro del run
```

La razón que da GitHub de por qué esto sí funciona: el valor *"doesn't interact with the script generation process"*. <mark style="background: #8000E1A6;">La variable de entorno se resuelve en tiempo de ejecución del shell, no en la generación del script</mark>, así que su contenido nunca es sintaxis.

El ejemplo de inyección que publica la propia documentación da la forma del payload:

```text
TITLE: a"; ls $GITHUB_WORKSPACE"
```

La segunda mitigación que documentan es mover el procesamiento a una action: *"create a JavaScript action that processes the context value as an argument"*, pasándolo como `with: title: ${{ ... }}`.

> [!warning]+ Qué valores son controlables, y qué no dice GitHub
> La página de hardening **solo pone un ejemplo**, `github.event.pull_request.title`. <mark style="background: #FFB8EBA6;">No publica la lista completa de valores de contexto controlables por un atacante</mark>, así que cualquier enumeración ("título, cuerpo, nombre de rama, email del autor, nombre de commit…") que veas por ahí —incluida la que podrías esperar aquí— no sale de la documentación de GitHub.
>
> El método correcto no es memorizar una lista sino **razonar el origen de cada campo**: todo lo que forma parte de un evento que puede disparar un actor externo (un PR, un issue, un comentario, un fork) es sospechoso hasta demostrar lo contrario. Lee el contexto del evento concreto en la referencia de contextos.

# `pull_request` frente a `pull_request_target`

Es la distinción que decide si un repo es explotable desde fuera, y la documentación de GitHub la define por qué ref se checkoutea:

| | `pull_request` | `pull_request_target` |
| - | - | - |
| `GITHUB_REF` | `refs/pull/<N>/merge` — *"the merge branch"* | <mark style="background: #FF5582A6;">*"Default branch"*</mark> |
| `GITHUB_SHA` | *"the SHA of the merge commit on the merge branch"* | *"Last commit on default branch"* |
| Qué checkoutea `actions/checkout` | *"Because `actions/checkout` uses `GITHUB_REF` by default, it checks out the merge branch"* | Sigue `GITHUB_REF` → la rama por defecto |

GitHub explica el porqué de `pull_request_target`:

> *"This event runs in the context of the default branch of the base repository, rather than in the context of the merge commit, as the `pull_request` event does."*
>
> Y su propósito: *"This prevents execution of unsafe code from the head of the pull request"* y *"steal any secrets you use in your workflow."*

<mark style="background: #FFB86CA6;">O sea que `pull_request_target` existe precisamente para ejecutar con privilegios sin ejecutar el código del PR.</mark> El bug aparece cuando un workflow lo usa **y además** hace checkout del head del PR — ahí recupera el código no confiable y conserva los privilegios. Por eso GitHub avisa:

> *"Avoid using this event if you need to build or run code from the pull request."*
>
> *"Running untrusted code on the `pull_request_target` trigger may lead to security vulnerabilities."* — y concreta: *"These vulnerabilities include cache poisoning and granting unintended access to write privileges or secrets."*

## El detalle de los secretos que la documentación coloca mal

Esto importa porque es el argumento central de un reporte, y conviene citarlo del sitio correcto:

> [!important]+ Las frases sobre secretos **no** están en la sección de `pull_request_target`
> Las dos afirmaciones clave —*"With the exception of `GITHUB_TOKEN`, secrets are not passed to the runner when a workflow is triggered from a forked repository"* y *"The `GITHUB_TOKEN` has read-only permissions in pull requests from forked repositories"*— aparecen bajo `pull_request`, `pull_request_review` y `pull_request_review_comment`. **No aparecen bajo `pull_request_target`.**
>
> La página de hardening sí dice que estos workflows *"are privileged"* y *"may have repository write access and access to referenced secrets"*, que es la afirmación que se puede citar. <mark style="background: #FF5582A6;">Pero la documentación del evento nunca declara explícitamente su comportamiento con secretos</mark>: si tu reporte depende de ese punto, verifícalo en el repo objetivo (los permisos efectivos del `GITHUB_TOKEN` salen en el log del job) en vez de citarlo de la documentación.
>
> **Actualización (2026-12-29): el permiso sí está documentado, en otra página.** La referencia de **sintaxis de workflows**, bajo `permissions`, lo declara sin ambigüedad:
>
> > *"When a workflow is triggered by the `pull_request_target` event, the `GITHUB_TOKEN` is granted read/write repository permission, even when it is triggered from a public fork."*
> >
> > — [GitHub — Workflow syntax](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax)
>
> <mark style="background: #FF5582A6;">Esa frase se puede citar en un reporte tal cual</mark>, y el inciso *"even when it is triggered from a public fork"* es justo lo que cierra la discusión. Lo que sigue sin estar documentado es el comportamiento con el **resto** de secretos bajo este evento, así que para eso el log del job sigue siendo la fuente.

# Permisos: la reducción de impacto que GitHub recomienda

> *"set the default permission for the `GITHUB_TOKEN` to read access only for repository contents."*
>
> *"You should therefore make sure that the `GITHUB_TOKEN` is granted the minimum required permissions."*

Para el que ataca, esto es lo primero que hay que mirar: un `permissions:` ausente o con `write-all` convierte la inyección en escritura en el repositorio — y de ahí a modificar el propio workflow, que es persistencia.

GitHub también recomienda evitar los disparadores de raíz: *"Avoid using the `pull_request_target` and `workflow_run` workflow triggers with untrusted pull requests or code content."* <mark style="background: #FFB8EBA6;">`workflow_run` entra en la misma categoría</mark> y se audita igual.

# Checklist de auditoría

| Qué buscar en `.github/workflows/*.yml` | Por qué |
| - | - |
| `${{ github.event.* }}` **dentro de un `run:`** | Inyección directa |
| `pull_request_target` + `actions/checkout` con `ref:` del PR | Código no confiable con privilegios |
| `workflow_run` | Mismo patrón, menos auditado |
| Ausencia de `permissions:` | Hereda el default del repo, que puede ser `write-all` |
| `secrets.*` en un job que procesa input externo | Define el impacto |
| Acciones de terceros sin pin a SHA | La action puede cambiar bajo tus pies |

> [!danger]+ Probarlo significa ejecutar código en su infraestructura
> Abrir un PR con un título malicioso **ejecuta el workflow en los runners de la organización**. Eso es intrusivo y, según el programa, fuera de alcance. Lo defendible es: auditar el YAML (es público), reproducir el patrón **en un repo propio** con el mismo workflow, y reportar la línea exacta más la prueba de concepto sobre tu copia. Ver [[01 - Reglas, legalidad y conducta|alcance]].


Esta nota cubre el **mecanismo**: cómo se expande una expresión y qué significa cada disparador. Los **patrones concretos** con los que eso se convierte en escritura sobre el repositorio —pwn request, escalada por `workflow_run`, envenenamiento de artefactos con inyección en `GITHUB_ENV` y actions locales— están en [[05 - Patrones de ataque en GitHub Actions - pwn request, workflow_run y artefactos]], junto con la herramienta para auditarlo a escala.

## Fuentes

- [GitHub — Security hardening for GitHub Actions / Secure use reference](https://docs.github.com/en/actions/security-for-github-actions/security-guides/security-hardening-for-github-actions) — la mitigación por variable de entorno con su ejemplo YAML verbatim, el payload `a"; ls $GITHUB_WORKSPACE"`, la alternativa de la JavaScript action, las dos frases sobre permisos del `GITHUB_TOKEN` y los avisos sobre `pull_request_target` y `workflow_run`
- [GitHub — Events that trigger workflows](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows) — la tabla de `GITHUB_REF`/`GITHUB_SHA` de ambos eventos, el comportamiento de `actions/checkout`, el aviso verbatim sobre código no confiable, y la ubicación de las frases sobre secretos de forks (bajo `pull_request`, **no** bajo `pull_request_target`)
- [GitHub — Workflow syntax, § `permissions`](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax) — la frase verbatim que concede `read/write` al `GITHUB_TOKEN` bajo `pull_request_target` *"even when it is triggered from a public fork"*, y la nota de que los dueños de la organización pueden restringir esa escritura a nivel de repositorio. **Añadido el 2026-12-29**: resuelve el cabo que esta nota dejaba abierto sobre dónde está documentado el permiso
- Verificado el 2026-12-21. **No verificado**: la lista completa de valores de contexto controlables, que GitHub no publica en la página de hardening
