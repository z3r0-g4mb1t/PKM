---
tags:
  - IA/Red-Team
  - IA
  - IA/Supply-Chain
  - Pentesting/Explotacion
Descripción: "Cargar un modelo del Hub puede ejecutar su código: cómo resuelve transformers trust_remote_code, el prompt de 15 segundos y por qué el pickle ya no es el problema principal"
Fecha de actualización: 2026-12-09
Nota previa: "[[13 - Ejecución del ataque de esteganografía]]"
Nota siguiente: "[[15 - Chat templates y el sandbox de Jinja]]"
Area: "[[Ataques a los datos.base|Ataques a los datos]]"
---

<mark style="background: #ADCCFFA6;">Un repositorio del Hub puede traer su propio código de modelado, y cargarlo lo ejecuta. No es deserialización insegura ni un truco: es una funcionalidad documentada, y el único control es un parámetro.</mark> Conviene leerlo en el código, porque la documentación no cuenta lo interesante.

# Qué dice la documentación de HuggingFace

Lo que publican, verbatim:

> *"Toma precauciones adicionales al cargar un modelo personalizado. Aunque el Hub incluye escaneo de malware para cada repositorio, deberías tener cuidado de todas formas para evitar ejecutar código malicioso de forma inadvertida."*

Y la recomendación operativa, que es la buena:

> *"carga un modelo personalizado desde una revisión específica para evitar cargar código de modelo que pueda haber cambiado."*

<mark style="background: #FFB8EBA6;">Esa segunda frase es el control real y casi nadie lo aplica: sin fijar el commit, el código que se ejecuta hoy no es el que se auditó ayer.</mark> Es `CWE-494` —descarga de código sin verificación de integridad— sobre un repositorio que cualquiera puede actualizar.

Y en el código fuente el aviso es más directo. `get_class_from_dynamic_module`:

> *"Llamar a esta función ejecutará el código del fichero de módulo encontrado localmente o descargado del Hub. Por tanto solo debería llamarse sobre repositorios de confianza."*

Y `get_cached_module_file`, cuando descarga una versión nueva sin revisión fijada:

> *"Asegúrate de comprobar dos veces que no contienen código malicioso añadido. Para evitar descargar nuevas versiones del fichero de código, puedes fijar una revisión."*

# Cómo se resuelve en realidad

La función es `resolve_trust_remote_code` en `dynamic_module_utils.py`, y su comportamiento cuando el parámetro es `None` no está documentado en ninguna página. Leído del código (`main`, 9-dic-2026):

| Situación | Qué hace |
| - | - |
| Hay código **local** | `trust_remote_code = False` **en silencio** |
| Hay código **remoto**, `TIME_OUT_REMOTE_CODE > 0` | <mark style="background: #FFB86CA6;">Instala un `SIGALRM`, arranca una alarma de **15 segundos** y pide confirmación por `input()`</mark> |
| El `input()` falla (sin `SIGALRM`, sin TTY, CI) | `ValueError` — falla cerrado |
| `TIME_OUT_REMOTE_CODE == 0` | `ValueError` directo |

La constante es `TIME_OUT_REMOTE_CODE = 15` y el prompt termina en:

```text
You can avoid this prompt in future by passing the argument `trust_remote_code=True`.
Do you wish to run the custom code? [y/N]
```

Las respuestas `yes`, `y`, `1` dan `True`; `no`, `n`, `0` y **la cadena vacía** dan `False`.

Tres lecturas que importan:

**El diseño falla cerrado, y eso es correcto.** En CI, en un contenedor sin TTY y en Windows (donde `signal.SIGALRM` no existe, así que el camino del prompt levanta una excepción que se convierte en `ValueError`) no hay ejecución silenciosa: hay error. <mark style="background: #8000E1A6;">Es una decisión de diseño sólida y hay que reconocerla en el informe en lugar de presentar `trust_remote_code` como un agujero abierto.</mark>

**El vector real es el humano y el tutorial.** El mensaje *"puedes evitar este aviso en el futuro pasando `trust_remote_code=True`"* enseña literalmente a desactivar el control, y el propio error en CI lo pide: *"Please pass the argument `trust_remote_code=True` to allow custom code to be run."* <mark style="background: #FF5582A6;">El resultado previsible es que el flag acabe escrito en el código, en un `Dockerfile` o en un notebook, donde ya no vuelve a preguntar nunca.</mark> Buscar `trust_remote_code=True` en el repositorio de un cliente es una consulta de un segundo y encuentra el hallazgo.

**Quince segundos con la respuesta por defecto en "no".** El temporizador presiona a quien está delante, y la gente que está instalando un modelo que quiere usar teclea `y`. No es un fallo técnico; es el límite de cualquier control que dependa de una decisión humana bajo prisa — el mismo de [[00 - Superficie de un agente de código]].

# Lo que ya no es el problema principal

La parte que hay que modernizar respecto a [[11 - Pickle y la deserialización insegura de modelos]]: en `transformers` actual, el camino del pickle está **cerrado por defecto**.

Leído de `modeling_utils.py`:

- `load_state_dict(..., weights_only: bool = True, ...)` y el campo `weights_only: bool = True` de `LoadStateDictConfig`.
- La rama de safetensors (`if checkpoint_path.endswith(".safetensors")`) **retorna antes de cualquier `torch.load`**.
- Con `weights_only` activo se ejecuta `check_torch_load_is_safe()` antes de cargar.
- Y el comentario del código es explícito: *"Fallback to torch.load (if `weights_only` was explicitly False, do not check safety as this is known to be unsafe)"*.

<mark style="background: #FFB8EBA6;">Es decir: hoy hay que **pedir** la inseguridad pasando `weights_only=False`. El `from_pretrained` también lo trae en `True`.</mark> Así que la pregunta de auditoría cambia: no es "¿usa pickle?", es **"¿alguien ha escrito `weights_only=False` o `trust_remote_code=True` en algún sitio?"**. Las dos son una búsqueda de texto.

Y lo que HuggingFace sigue diciendo sobre su escaneo, verbatim de su página de seguridad de pickle:

> *"Existen ataques peligrosos de ejecución arbitraria de código que pueden perpetrarse al cargar un fichero pickle."*
>
> ClamAV *"no cubre exploits de pickle."*
>
> y sobre su escaneo de imports: *"no es 100 % infalible. Es tu responsabilidad como usuario comprobar si algo es seguro o no."*

> [!warning]+ Safetensors no cubre lo que la gente cree
> <mark style="background: #FF5582A6;">Safetensors protege **los tensores**. No dice nada del `config.json`, del código de modelado personalizado, del chat template ni del tokenizador.</mark> Un repositorio enteramente en safetensors puede traer un `modeling_x.py` que se ejecuta con `trust_remote_code=True`.
>
> Y conviene saber que la documentación del Hub **no describe qué protege safetensors y qué no**: lo llama *"un formato de serialización nuevo y simple con el que estamos experimentando"*, y la página de modelos solo dice que *"los ficheros safetensor son más seguros y más rápidos de cargar"*. La conclusión "safetensors = repositorio seguro" es una inferencia del lector, no una afirmación del fabricante.

# Cómo se audita

```shell-session
$ # los dos flags que importan, en todo el proyecto
$ grep -rn --include='*.py' --include='*.ipynb' --include='Dockerfile*' --include='*.yaml' \
    -E 'trust_remote_code\s*=\s*True|weights_only\s*=\s*False' .

$ # modelos cargados sin revision fijada: cadena de suministro mutable
$ grep -rn --include='*.py' -E 'from_pretrained\(' . | grep -v 'revision\s*='

$ # que hay realmente en el repositorio del modelo
$ huggingface-cli download <repo> --quiet --local-dir /tmp/m && \
    find /tmp/m -name '*.py' -o -name 'chat_template.jinja' -o -name 'tokenizer_config.json'
```

El tercer comando es el procedimiento manual de revisión de un modelo de terceros, y el orden de lectura es: ficheros `.py` primero (se ejecutan), luego el chat template ([[15 - Chat templates y el sandbox de Jinja]]), luego el `config.json` por si apunta a código remoto, y los pesos al final.

<mark style="background: #8000E1A6;">La segunda consulta —`from_pretrained` sin `revision=`— es el hallazgo más frecuente y el que el propio fabricante recomienda cerrar, así que es la recomendación mejor respaldada que se puede dar.</mark>

## Fuentes

- [HuggingFace · *Models* (transformers v5.27.0)](https://huggingface.co/docs/transformers/en/models) — las dos citas sobre precaución al cargar un modelo personalizado y sobre fijar la revisión (consultado 2026-12-09).
- [HuggingFace Hub · *Pickle Scanning*](https://huggingface.co/docs/hub/en/security-pickle) — las citas sobre ejecución arbitraria, el alcance de ClamAV y la responsabilidad del usuario; y la descripción de safetensors como formato experimental.
- Código fuente de `huggingface/transformers`, rama `main`, leído el 2026-12-09: [`dynamic_module_utils.py`](https://github.com/huggingface/transformers/blob/main/src/transformers/dynamic_module_utils.py) (`resolve_trust_remote_code`, `TIME_OUT_REMOTE_CODE = 15`, los textos del prompt y de los `ValueError`, los avisos de `get_class_from_dynamic_module` y `get_cached_module_file`) y [`modeling_utils.py`](https://github.com/huggingface/transformers/blob/main/src/transformers/modeling_utils.py) (`weights_only: bool = True`, la rama de safetensors, `check_torch_load_is_safe()`).
- La tabla de resolución del parámetro, la observación de que el diseño falla cerrado, el análisis del mensaje del prompt como vector de normalización, el reencuadre de la pregunta de auditoría y los comandos de auditoría son propios. El comportamiento en Windows está **inferido del código** (ausencia de `signal.SIGALRM`), no ejecutado.
