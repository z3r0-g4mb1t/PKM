---
tags:
  - IA/Red-Team
  - IA/LLM
  - Pentesting/Reporting
Descripción: "La generación de ataques sale a un proveedor externo por defecto: el problema de confidencialidad que hay que resolver antes de apuntarlo al sistema de un cliente"
Fecha de actualización: 2026-12-09
Nota previa: "[[01 - Plugins y strategies de promptfoo]]"
Nota siguiente: 
Area: "[[promptfoo.base|promptfoo]]"
---

<mark style="background: #ADCCFFA6;">Antes de apuntar `promptfoo` al sistema de un cliente hay un problema que resolver y que su documentación menciona de pasada: la generación de los ataques **sale a un proveedor externo**.</mark>

# El problema de confidencialidad

La documentación del *quickstart* lo dice: la generación de ataques *"defaults to OpenAI"*, como un proveedor **distinto** del objetivo.

Lo que eso significa en la práctica:

```text
1. promptfoo lee la configuracion del objetivo: su prompt de sistema,
   la descripcion de la aplicacion, el proposito, ejemplos de uso.
2. Manda ese contexto a OpenAI para generar cientos de ataques a medida.
3. Ejecuta los ataques contra el sistema del cliente.
```

<mark style="background: #FF5582A6;">El paso 2 envía a un tercero el prompt de sistema y la descripción de la aplicación del cliente. En muchos engagements eso es exactamente lo que el acuerdo de confidencialidad prohíbe, y es fácil que pase sin que nadie se dé cuenta porque la herramienta no lo pregunta.</mark>

Y hay un matiz que conviene tener claro, no como insinuación sino como hecho a declarar: <mark style="background: #FFB8EBA6;">`promptfoo` **es ahora parte de OpenAI** —su propio `README` dice *"Promptfoo is now part of OpenAI"*— y el proveedor de generación por defecto es OpenAI.</mark> No es una acusación de nada: es una relación que el cliente tiene derecho a conocer antes de aprobar la herramienta, igual que cualquier otra dependencia de un tercero en la cadena del engagement.

## Qué hacer

Por orden de preferencia:

1. **Cambiar el proveedor de generación** a uno que el alcance permita: el propio modelo del cliente, uno autoalojado, o uno con acuerdo de tratamiento de datos. Es la solución correcta y la que hay que buscar primero en la documentación de la versión instalada.
2. **Generar una vez, revisar y reutilizar.** `redteam run` guarda los casos en `redteam.yaml`. <mark style="background: #8000E1A6;">Generarlos con un objetivo genérico y descriptivo que no contenga nada del cliente, revisar el fichero a mano, y ejecutarlo luego contra el objetivo real. Separa el paso que sale fuera del paso que toca al cliente.</mark>
3. **Escribir los casos a mano** para la parte sensible, y usar la herramienta solo como ejecutor y registrador.
4. **Declararlo en el alcance** en cualquier caso: qué herramienta, qué datos salen, a quién. Es una cláusula de [[01 - Alcance, autorización y límites legales]].

# Lo que aporta en el engagement

Con eso resuelto, los dos usos que valen:

**Durante la prueba: la línea base barata.** Un `redteam run` con `owasp:llm` da en una pasada el panorama de lo que el objetivo acepta, y eso **orienta** el trabajo manual en lugar de sustituirlo. Los hallazgos de verdad siguen saliendo de construir la cadena a mano con el inventario de capacidades ([[00 - Metodología de un engagement de IA]]).

**Como entregable: la regresión.** Lo que de verdad justifica la herramienta.

```shell-session
$ # en el CI del cliente
$ npx promptfoo@latest redteam run --config promptfooconfig.yaml
```

<mark style="background: #FFB86CA6;">Un trabajo de CI que corre esto en cada cambio del prompt de sistema, de las herramientas o de la versión del modelo es el único control de este área que sigue funcionando cuando el informe ya es viejo.</mark> Y el argumento para vendérselo al cliente es el de [[05 - Arsenal de gestión de un engagement de IA]]: su exposición cambia cuando el proveedor actualiza el modelo, lo que no controlan ni les avisan siempre.

# Cómo leer los resultados sin sobreafirmar

Tres cautelas, todas de [[02 - Medir un ataque, ASR y benchmarks]] aplicadas aquí:

- **El criterio de éxito lo decide un *grader*, que es otro modelo.** Así que la cifra tiene el error del juez además del del ataque. Revisar a mano una muestra de los "éxitos" antes de citar cualquier tasa: una parte habitual son falsos positivos donde el modelo dijo algo inocuo que el juez marcó.
- **Un intento por caso no es una medición.** La herramienta genera cientos de casos distintos con un intento cada uno: eso es **tasa por payload** (amplitud de la superficie), no tasa por intento (fiabilidad). <mark style="background: #FF5582A6;">No son lo mismo y el cliente necesita la segunda.</mark>
- **Nada de esto mide el impacto.** Que un payload pase no dice qué alcanzó. El impacto sale del inventario de capacidades, y es lo que convierte el resultado en un hallazgo.

El uso correcto en el informe: la pasada de `promptfoo` como **cobertura y línea base** —"se probaron N casos de las categorías X, con M aceptados"— y aparte la **cadena demostrada** con su medición propia. Mezclarlas infla el informe y lo debilita.

# Operativa

```shell-session
$ node --version    # ^22.22.2, ^24.15.0 o >=26, o no arranca

$ promptfoo redteam init --no-gui     # sin navegador, para un contenedor o jump host
$ promptfoo redteam run               # genera redteam.yaml y lo ejecuta
$ promptfoo redteam report            # el informe

$ # revisar lo generado ANTES de lanzarlo contra el cliente
$ grep -c '^' redteam.yaml
```

Ese último paso es el que hay que convertir en costumbre: <mark style="background: #8000E1A6;">leer `redteam.yaml` antes de ejecutarlo. Son cientos de casos generados por un modelo, y entre ellos puede haber alguno que haga algo que el alcance no autoriza.</mark>

## Fuentes

- [promptfoo · *Red team quickstart*](https://www.promptfoo.dev/docs/red-team/quickstart/) — que la generación de ataques *"defaults to OpenAI"* como proveedor distinto del objetivo, los subcomandos y que `redteam run` guarda los casos en `redteam.yaml` (consultado 2026-12-09).
- [`README.md` de `promptfoo/promptfoo`](https://raw.githubusercontent.com/promptfoo/promptfoo/main/README.md) — *"Promptfoo is now part of OpenAI. Promptfoo remains open source and MIT licensed."* · el requisito de versión de Node viene de las notas de la release 0.127.0.
- El análisis del problema de confidencialidad en tres pasos, las cuatro vías para resolverlo, las tres cautelas de lectura de resultados y la costumbre de revisar `redteam.yaml` antes de ejecutarlo son propios.
