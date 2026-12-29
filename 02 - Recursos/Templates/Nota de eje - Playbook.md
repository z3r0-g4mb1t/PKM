---
tags:
  - 
  - Tipo/Playbook
Descripción: ""
Fecha de actualización: {{date:YYYY-MM-DD}}
Nota previa: ""
Nota siguiente: ""
Area: ""
---

> [!warning]- Qué hace útil a un playbook
> Esta es la nota que **`pkm-copilot` lee en modo atasco**, así que responde «¿y ahora qué?», no explica la técnica — para eso están las notas atómicas del sub-tema, que este playbook enlaza. La estructura de abajo está calcada de los siete playbooks del bloque de inyección, que son el estándar del vault.
>
> Lo que **no** puede faltar, en orden de lo que más tiempo ahorra:
> - **Criterio de abandono.** Cuándo dejar de insistir y a qué vector se vuelve. Es lo primero que se busca y lo que más falta.
> - **Señales**: el *string literal* que devuelve el objetivo → qué significa. Es lo que el pentester pega; sin esta capa el copiloto no puede recuperar por evidencia.
> - **Ramas con disparador observable**: «si la respuesta es X → ir a Y». Una rama sin condición de entrada no sirve.
> - **Línea principal ordenada**, con el *fingerprint* antes de elegir payload.
> - **Notas que sostienen cada paso**, en el callout final.
>
> Densidad: **1.000-1.600 palabras** si es el playbook de un sub-tema. Los de **área** —recon web, compromiso de AD, engagement completo— llegan a 2.000-3.500 porque encadenan varios sub-temas; por encima de eso, se parte. Un playbook de sub-tema que pase de 1.600 es una nota de técnica disfrazada.

<!-- Intro, 2-3 líneas: qué tienes delante cuando abres este playbook y qué quieres conseguir.
     Las notas anteriores explican cada técnica; esta es la capa de "en qué orden". -->

<!-- Y debajo, EN UNA FRASE CADA UNA, las dos o tres reglas que deciden el resultado.
     Ejemplo del playbook de SSTI: el motor decide el payload y se identifica con aritmética;
     la fuga de SECRET_KEY ya es impacto suficiente; la frontera de ruido está en el popen. -->

# El flujo

```mermaid
flowchart TD
    A["<superficie de entrada>"] --> B["1 · <primera prueba>"]
    B --> C{"¿<pregunta discriminante>?"}
    C -->|"<respuesta A>"| D["2 · <rama A>"]
    C -->|"<respuesta B>"| Z["<no es esto> → <a dónde se va>"]
```

# Señales

<!-- La tabla que convierte evidencia en inferencia. El string LITERAL entre backticks,
     tal y como lo ve el pentester, no parafraseado. Es la capa que permite recuperar
     la nota a partir de lo que devuelve el objetivo. -->

| Lo que devuelve el objetivo | Qué significa | Paso |
| - | - | - |
| `<error literal del motor/servicio>` |  | 2 |
| `<banner o cabecera>` |  |  |
| <!-- mismo error para entradas distintas --> | el filtro actúa antes que la lógica: atacar el filtro | |
| <!-- nada se refleja --> | ciego: oráculo OOB o por retardo | |

> [!danger]+ Sin control, no hay oráculo
> <!-- Contra qué se compara el diferencial de este sub-tema: qué devuelve el mismo
>      endpoint con un valor benigno o basura. Un endpoint que responde igual a todo
>      no es un oráculo. Nombrar la petición de control concreta. -->

# 1 · <!-- Confirmar, o fingerprint si el motor decide el payload -->

<!-- Si el techo de impacto depende de qué hay delante (motor, versión, procesador,
     servicio), el fingerprint va PRIMERO. Media de los payloads publicados no existen
     en el motor que hay delante: esa es la primera hipótesis cuando "no funciona",
     no "hay un filtro". -->

# 2 · <!-- … -->

# <!-- N --> · Reporte

| Pieza | Por qué el triaje la pide |
| - | - |
|  |  |

<!-- Formato y severidad → Red Team/Pentesting/11 - Documentación y reporting/06 - Cómo redactar un hallazgo.md -->

> [!danger]+ Límites de alcance
> <!-- Hasta dónde se llega para demostrar, y qué NO se toca: el dato que no se usa
>      aunque se pueda leer, el proceso que no se crea, lo que queda persistido. -->

# Criterio de abandono

<!-- Una línea por señal de cierre, y a dónde se vuelve en cada caso.
     Incluir siempre el caso "el payload del catálogo falla y el motor es otro del que
     creías" → vuelve al fingerprint, no es un filtro. -->

- <mark style="background: #FF5582A6;"><!-- señal de que esto no va a salir --></mark> → <!-- a qué superficie se vuelve -->

> [!info]+ Notas que sostienen cada paso
> [[…|00 · …]] · [[…|01 · …]] · [[…|02 · …]]
