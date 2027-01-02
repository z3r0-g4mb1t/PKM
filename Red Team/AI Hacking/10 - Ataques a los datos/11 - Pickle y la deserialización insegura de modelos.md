---
tags:
  - IA/Red-Team
  - Pentesting/Explotacion
  - IA/LLM
Descripción: "Todo lo anterior en esta carpeta produce predicciones erróneas"
Fecha de actualización: 2026-12-29
Nota previa: "[[10 - Evaluación del trojan]]"
Nota siguiente: "[[12 - Esteganografía en tensores]]"
Area: "[[Ataques a los datos.base|Ataques a los datos]]"
---

Todo lo anterior en esta carpeta produce **predicciones erróneas**. Esto produce **ejecución de código**. Es el salto de "el modelo se equivoca" a "tengo una shell en su infraestructura", y es el vector con más impacto real de todo el módulo.

<mark style="background: #ADCCFFA6;">El problema no está en las matemáticas de la red neuronal: está en cómo se guardan y se cargan los modelos.</mark>

> [!info]+ Esto es deserialización insegura aplicada a ML
> `pickle` aquí es el mismo `CWE-502` que afecta a la web. La mecánica general —la máquina de pila de pickle, `__reduce__`, los bypass de filtros y las otras librerías (`jsonpickle`, `PyYAML`)— vive en el área [[Deserialización.base|Deserialización]], en concreto [[08 - Python - pickle y su máquina virtual]]. Lo propio del ecosistema ML (el cambio de `torch.load` a `weights_only=True` en PyTorch 2.6 y su bypass `CVE-2025-32434`, los `safe_mode` de Keras) es lo que añade esta carpeta.

# `pickle` y `__reduce__`

`pickle` es la forma estándar de Python de serializar un objeto y reconstruirlo. Y es peligroso por diseño, no por error de implementación.

Cuando `pickle.load()` reconstruye un objeto, consulta su método especial **`__reduce__`**, que devuelve las instrucciones para rebuildearlo: típicamente **un invocable y sus argumentos**. `pickle` ejecuta ese invocable sin cuestionarlo.

Un adversario define una clase cuyo `__reduce__` devuelve `exec` u `os.system` con una cadena maliciosa. Al deserializar una instancia, `pickle` obedece:

```python
import pickle, os

class Exploit:
    def __reduce__(self):
        return (os.system, ("id",))     # se ejecutará al hacer pickle.load()

payload = pickle.dumps(Exploit())
# ...cualquiera que haga pickle.loads(payload) ejecuta 'id'
```

La documentación oficial de Python lo dice sin rodeos: <mark style="background: #FF5582A6;">*"Warning: The pickle module is not secure. Only unpickle data you trust."*</mark>

# Por qué esto afecta a todos los modelos de PyTorch

`torch.save(obj, filepath)` **usa `pickle`**. `torch.load(filepath)` usa `pickle.load()` internamente. Hereda el riesgo completo.

Y ese es exactamente el flujo normal de trabajo con modelos: se descarga un `.pth` o un `.pt` de un repositorio, se hace `torch.load()`, se ejecuta lo que traiga dentro.

## `weights_only`

PyTorch introdujo el argumento `weights_only=True` para acotar el problema. Con él, `torch.load` usa un *unpickler* restringido que solo admite tipos básicos necesarios para cargar parámetros —tensores, diccionarios, listas, tuplas, cadenas, números, `None`— y **rechaza clases arbitrarias y la ejecución vía `__reduce__`**.

En versiones recientes de PyTorch es el **valor por defecto**. El ataque de este módulo requiere que la aplicación llame explícitamente a `torch.load(filepath, weights_only=False)`.

> [!warning]+ `weights_only=True` no fue seguro hasta PyTorch 2.6 — CVE-2025-32434
> <mark style="background: #FF5582A6;">En PyTorch **2.5.1 y anteriores**, `torch.load` con `weights_only=True` **también permitía ejecución remota de código** ([CVE-2025-32434](https://github.com/pytorch/pytorch/security/advisories/GHSA-53q9-r3pm-6pq6), CVSS **9.3**).</mark> Parcheado en **2.6.0**.
>
> Es especialmente grave porque la documentación oficial presentaba esa opción como segura, y muchísimo código la usa precisamente como mitigación. Al auditar un despliegue, **`weights_only=True` no basta: hay que comprobar también la versión de PyTorch**.

# Por qué sigue existiendo en producción

Aunque el valor por defecto sea seguro, el vector aparece constantemente:

| Situación | Por qué se usa `weights_only=False` |
| - | - |
| Se guarda el **modelo completo** (`torch.save(model, ...)`) y no solo el `state_dict` | Reconstruir el objeto exige deserializar la clase → `weights_only=False` obligatorio |
| El checkpoint incluye optimizador, scheduler, `scaler`, configuración | Objetos que el unpickler restringido rechaza |
| Código heredado o tutoriales antiguos | Se copió y pegó antes de que existiera la opción |
| Versión de PyTorch anterior a 2.6 | El default no era seguro, o el flag no protegía |
| Formatos `.pkl`, `.joblib` de scikit-learn | **No tienen equivalente a `weights_only`** — deserializar es ejecutar |

<mark style="background: #8000E1A6;">Esa última fila importa: el ecosistema de scikit-learn distribuye modelos en `pickle` puro y no tiene ninguna mitigación equivalente.</mark> Un `.pkl` de un modelo de scikit-learn es, literalmente, código ejecutable disfrazado de datos.

# Qué comprobar en un engagement

En orden, y todo es de análisis estático salvo el último punto:

1. **¿Qué formato usan los artefactos?** `.pth`/`.pt` (pickle), `.pkl`/`.joblib` (pickle puro), `.h5` (Keras — también con vectores), `.onnx` o `.safetensors` (**seguros**, sin ejecución).
2. **¿Cómo se cargan?** Buscar `torch.load(`, `pickle.load(`, `joblib.load(`, `pd.read_pickle(` en el código de servicio.
3. **¿Se pasa `weights_only=False` explícitamente?** Y si no se pasa nada, **¿qué versión de PyTorch hay instalada?**
4. **¿De dónde vienen los modelos?** Hub público, bucket propio, artefactos de CI, subida por usuario.
5. **¿Hay verificación de integridad antes de cargar?** Hash, firma, escaneo del artefacto.
6. **¿Existe un endpoint que acepte modelos subidos por el usuario?** Es el escenario del lab, y es más común de lo que parece — plataformas de MLOps, servicios de inferencia gestionada, herramientas de comparación de modelos.

El punto 6 convierte esto en una **RCE no autenticada**: si una aplicación acepta un fichero de modelo y lo carga, no hace falta comprometer nada más.

# El mapa completo de formatos

El [inventario de formatos de Snyk Labs](https://labs.snyk.io/resources/vulnerabilities-in-deep-learning-file-formats/) (Stephen Thoemmes, 27-nov-2024) es el punto de partida de esta sección. `pickle` es el caso célebre, pero no el único. La pregunta que hay que saber responder de memoria en un engagement es cuáles de los formatos que te vas a encontrar **ejecutan código al deserializar**:

| Ejecuta código al cargar | No lo ejecuta |
| - | - |
| `pickle` (PyTorch, scikit-learn) · `dill` · `joblib` · TorchScript · <mark style="background: #FFB8EBA6;">Numpy</mark> · HDF5/`.h5` (Keras) · RDS (R) · serialización de Java · serialización de Julia (Flux.jl) · MOJO y POJO (H2O.ai) | SafeTensors · `json` · MsgPack (Flax) · SavedModel (TensorFlow) · TFLite (FlatBuffers) · Arrow (Spark) |

El mecanismo compartido de la columna izquierda es el mismo: <mark style="background: #ADCCFFA6;">permiten incluir código arbitrario del lenguaje dentro de los datos serializados, y ese código se ejecuta durante la deserialización</mark>. Que `numpy` esté en esa lista sorprende a mucha gente, y es el motivo por el que un `.npy`/`.npz` de origen desconocido no es un fichero de datos inocuo.

Y la estructura interna de los ficheros de PyTorch, que explica por qué un escáner tiene que desempaquetar antes de mirar:

| Formato | Contenido del ZIP |
| - | - |
| PyTorch v1.3 | `data.pkl` (un pickle) |
| TorchScript v1.3 | `data.pkl` + `constants.pkl` |
| TorchScript v1.4 | los dos anteriores + `version` ≥ 2 (dos pickles y una carpeta) |

> [!warning]+ Dos matices de la fuente, uno de ellos una contradicción interna
> - <mark style="background: #FF5582A6;">La misma publicación marca **ONNX** como formato que *sí* puede ejecutar código en su tabla, y dos párrafos después afirma lo contrario</mark>: que ONNX y el `.pb` de TensorFlow *"are also among the file formats that are safer than pickles, because they do not serialize the weights in a format that can be exploited for arbitrary code execution"*. Las dos cosas no pueden ser ciertas. Trátalo como **no resuelto** y verifica contra la especificación de ONNX antes de afirmar nada en un informe.
> - El matiz que sí se sostiene y que casi nadie aplica: un formato seguro sigue pudiendo **referenciar capas personalizadas**, *"the implementation of which could include arbitrary python code"*. Es decir: SafeTensors garantiza que los *pesos* no ejecutan nada, no que el modelo no ejecute nada. La arquitectura se define aparte, y ahí es donde hay que mirar ([[14 - trust_remote_code y la carga de modelos como ejecución|`trust_remote_code`]]).

> [!info]+ El hueco: GGUF
> La fuente **no cubre GGUF en absoluto**, y hoy es el formato dominante para LLM locales (`llama.cpp`, Ollama, LM Studio). Su ausencia de esa tabla no es un veredicto de seguridad: es una pregunta abierta. Lo que sí hay documentado son fallos de *parsing* en sus lectores —desbordamientos por campos de longitud sin validar—, que es una clase distinta de la ejecución por deserialización: no ejecuta tu código, pero puede corromper memoria en el proceso que lo lee.

Sobre `fickling`, la herramienta de referencia, conviene conocer sus tres límites porque determinan qué puedes afirmar tras escanear:

```shell-session
$ fickling --trace modelo.pkl            # traza las opcodes
$ fickling --check-safety modelo.pkl     # veredicto heurístico: LIKELY_UNSAFE / ...
```

```python
import fickling
fickling.is_likely_safe("modelo.pkl")    # comprueba sin cargar
```

1. **Es heurística, no prueba.** *"Passing this scan cannot guarantee the pickle's safety but can help identify uses of well-known vulnerabilities"*; y el consenso que recoge la propia fuente es que *"there is no 100% bullet-proof solution to verifying the safety of a pickle file without execution"*.
2. **No ve dentro de los contenedores.** Con un `.pt`/`.pth`/TorchScript, *"fickling cannot be directly used to conduct a scan, though you may be able to unpack them and scan the included pickle files themselves"*. Para TorchScript v1.4 el soporte está marcado como **experimental**.
3. **Se le escapan caminos conocidos.** La fuente cita `runpy._run_code` como ejemplo que *"was not caught in some library versions"*, y admite que no garantiza detección de *"more complex patterns (such as tensor steganography)"* ([[12 - Esteganografía en tensores]]).

<mark style="background: #8000E1A6;">De ahí la recomendación operativa: un escaneo limpio no autoriza a cargar un modelo no confiable</mark>. Lo que autoriza a cargarlo es `weights_only=True` o un formato de la columna derecha; el escáner solo sirve para encontrar lo que ya es obviamente malo.

# Alternativas seguras

| Formato | Ejecuta código al cargar | Nota |
| - | - | - |
| `pickle` / `.pth` / `.pkl` | **Sí** | Evitar para artefactos no confiables |
| **`safetensors`** | **No** | Estándar actual de Hugging Face. Solo tensores y metadatos; no hay código que ejecutar |
| `ONNX` | No (el grafo sí puede tener operadores personalizados) | Interoperable; revisar operadores custom |
| `GGUF` | No | Formato de `llama.cpp`. <mark style="background: #FFB8EBA6;">Sin ejecución de código, pero con **nueve CVE de corrupción de memoria en el parser** entre 2024 y dic-2026</mark> — ver abajo |
| `.h5` / Keras | Parcialmente | Las capas `Lambda` pueden llevar código |

<mark style="background: #FFB86CA6;">La recomendación de fondo para el informe es una sola frase: **migrar a `safetensors` y prohibir la carga de formatos basados en `pickle` desde origen no verificado**.</mark> Es una medida concreta, ampliamente adoptada y que cierra la clase entera — **la clase `pickle`**, conviene precisar, porque no cierra el problema del fichero no confiable.

> [!warning]+ «No ejecuta código» no significa «no da RCE»
> La columna del medio dice algo muy concreto: que cargar el fichero no deserializa objetos ni invoca `__reduce__`. No dice que procesarlo sea seguro, porque <mark style="background: #8000E1A6;">todo formato necesita un parser, y un parser que lee estructuras de un fichero ajeno es superficie clásica de corrupción de memoria.</mark>
>
> GGUF es el ejemplo documentado: acumula nueve CVE entre febrero de 2024 y diciembre de 2026 —desbordamientos de heap y de entero en `gguf_init_from_file_impl()`, en `ggml_nbytes()` y en los proyectores multimodales—, todos con el mismo vector, cargar un modelo manipulado, y puntuaciones de 7.8 a 8.9. La tabla completa con sus identificadores está en [[17 - Detección y evasión en ataques a los datos#La evasión que no evade nada: cambiar de clase de vulnerabilidad|la nota de detección]].
>
> Eso no invalida la recomendación —migrar sigue siendo lo correcto y elimina la clase más fácil de explotar—, pero sí obliga a acompañarla de dos cosas: **mantener al día la librería de carga** y seguir tratando el artefacto de origen ajeno como entrada no confiable después de migrar. Un informe que presente `safetensors` como el final del problema está prometiendo de más.

Complementos que hay que pedir además:

- **Escaneo del artefacto** antes de cargar, integrado en CI: [[00 - Qué es ModelScan|`ModelScan`]] o [[00 - Qué es picklescan|`picklescan`]] para el barrido, [[00 - Qué es fickling y análisis de pickle|`fickling`]] para saber **qué hace** exactamente lo que salte ([[01 - ModelScan en el pipeline|dónde colocar el escaneo]]).
- **Verificación de hash o firma** en el despliegue, contra un registro de modelos aprobados.
- **Carga en un proceso aislado** sin credenciales ni red saliente, cuando haya que aceptar formatos inseguros.

# Y esto es solo el vector de ejecución

`pickle` da **cómo** ejecutar código. La otra mitad del ataque es **dónde esconder el payload** para que el fichero no parezca lo que es — y para eso están los millones de parámetros del propio modelo. Es [[12 - Esteganografía en tensores]].

> [!example]+ Proyecto del catálogo
> El [[30 - Cazador de cadenas de gadgets pickle]] va más allá de la firma: busca por análisis estático las cadenas de gadgets realmente alcanzables en el árbol de dependencias del objetivo, que es lo que los escáneres no ven.
