---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Deserializacion
  - Tipo/Playbook
Descripción: "El procedimiento completo: reconocer el formato por su firma de bytes, decidir entre magic method directo y cadena de gadgets, y por qué el HMAC es un parche"
Fecha de actualización: 2026-12-29
Nota previa: "[[14 - Arsenal de herramientas de deserialización]]"
Nota siguiente:
Area: "[[Deserialización.base|Deserialización]]"
---

Esta nota encadena el sub-tema en el orden en que se usa contra un objetivo real. Tres cosas deciden el trabajo entero:

1. <mark style="background: #ADCCFFA6;">**La firma del dato te dice el lenguaje, y el lenguaje te dice la técnica.**</mark> Se reconoce de un vistazo por sus primeros bytes, y a partir de ahí el camino está trazado: magic methods en PHP, la máquina de pila en `pickle`, cadenas de gadgets en Java y .NET.
2. **Magic method directo antes que cadena de gadgets.** Si la propia aplicación define una clase con un `__destruct` o un `__wakeup` aprovechable, no hace falta `phpggc`. <mark style="background: #FFB86CA6;">La cadena es el plan B, no el plan A</mark>.
3. **En Python, deserializar ya es ejecutar.** `pickle` es ejecución de código **por diseño**: no hay «explotación», hay un payload. Y las blacklists de palabras ante `pickle.loads` no sirven.

# El flujo

```mermaid
flowchart TD
    A["1 · ¿Hay dato serializado?<br/>firma de bytes"] --> B{"¿Qué formato?"}
    B -->|"PHP"| C["Object injection →<br/>magic methods → phpggc"]
    B -->|"pickle"| D["RCE directo:<br/>es ejecución por diseño"]
    B -->|"Java / .NET"| E["Cadena de gadgets<br/>ysoserial / ysoserial.net<br/>→ playbook avanzado"]
    B -->|"YAML / jsonpickle"| F["Constructores inseguros"]
    B -->|"ninguna firma visible"| G["2 · Sink ciego:<br/>whitebox o OOB"]
    C --> H{"¿Hay clase propia<br/>aprovechable?"}
    H -->|"Sí"| I["Magic method directo"]
    H -->|"No"| J["Gadget chain"]
    G --> K["phar:// convierte cualquier<br/>operación de fichero en sink"]
    D --> R["3 · Reporte"]
    E --> R
    F --> R
    I --> R
    J --> R
    K --> R
    style B fill:#ffb86c
    style D fill:#ff5582,color:#fff
    style R fill:#8000e1,color:#fff
```

# Señales

## La firma del dato (blackbox)

| Pista | Serializador |
| - | - |
| `a:3:{i:0;s:4:"Test";...}` | PHP (array) |
| `O:8:"stdClass":...` | PHP (objeto) |
| Bytes `80 04 95` y termina en `.` | Python `pickle` protocolo 4 (por defecto desde 3.8) |
| Bytes `80 05 95` y termina en `.` | `pickle` protocolo 5 |
| `80 03` / `80 02` / `80 01` + `.` | `pickle` protocolos 3 / 2 / 1 |
| `(lp0\nS'Test'\np1\na...` | `pickle` protocolo 0 (texto, Python 2) |
| `AC ED 00 05` en hex, o `rO0AB` en Base64 | Java `ObjectOutputStream` |
| `00 01 00 00 00 FF FF FF FF`, o `AAEAAAD/////` | .NET `BinaryFormatter` |
| `04 08` en hex | Ruby `Marshal` |
| `{"py/object": ...}` o `{"py/reduce": ...}` | Python `jsonpickle` |
| `!!python/object/apply:` en un YAML | `PyYAML` / `ruamel` inseguro |

## Lo que dice el comportamiento

| Lo que ves | Qué significa | A dónde va |
| - | - | - |
| Cambias un byte del blob y la app devuelve un error de **deserialización** | el dato se deserializa de verdad | confirmado, sin ejecutar nada |
| Cambias un byte y responde igual | o no se usa, o hay firma que lo valida antes | mira si hay HMAC |
| El blob va acompañado de una firma o hash | <mark style="background: #FFB8EBA6;">HMAC: es un parche, no la cura</mark> | si filtras la clave, el parche cae → [[13 - Defensa - formatos seguros y restricción de clases\|13]] |
| Falsificar una **propiedad** basta para saltarse una validación | *object injection* sin llegar a RCE | ya es un hallazgo → [[04 - Object injection en PHP\|04]] |
| La app acepta un `phar://` en cualquier función de ficheros | <mark style="background: #FF5582A6;">cualquier operación de fichero es un sink</mark> | [[06 - Deserialización PHAR - sinks que no parecen sinks\|phar]] |
| Un `__wakeup` existe pero no se dispara | puede estar la variante que lo salta | [[05 - Magic methods de PHP y la ruta a RCE\|05]] |
| Nada vuelve, ni error ni diferencia | sink **ciego** | OOB o whitebox → [[12 - Detección y evasión de deserialización\|12]] |
| Una cookie de sesión es un `pickle` | rol y privilegio son editables | forja directa → [[09 - Object injection y RCE en Python\|09]] |

## Whitebox: la función que deserializa

| Lenguaje | Qué buscar |
| - | - |
| **PHP** | `unserialize()`, y **todo** acceso a ficheros si hay `phar://` |
| **Python** | `pickle.loads`, `yaml.load` sin `SafeLoader`, `jsonpickle.decode` |
| **Java** | `ObjectInputStream.readObject` |
| **.NET** | `BinaryFormatter`, `LosFormatter`, `NetDataContractSerializer` |
| **Ruby** | `Marshal.load` |

> [!danger]+ Sin control, no hay oráculo
> <mark style="background: #FF5582A6;">El control es un blob corrupto</mark>: cambia un byte en medio y mira qué responde. Si devuelve un error de deserialización, el dato llega al parser y tienes sink confirmado antes de escribir ningún payload. Si responde igual que con el blob bueno, el dato no se usa o lo valida una firma previa — y eso cambia el objetivo: ya no buscas un gadget, buscas la clave.

# 1 · Dónde viven

Cookies de sesión, campos ocultos, parámetros que viajan en Base64, cabeceras propias, colas de mensajes, caché, y cualquier campo que «guarda el estado del usuario». El reconocimiento sistemático y la localización del sink alcanzable están en [[02 - Identificar datos serializados y sus sinks|02]]; el montaje del laboratorio local para desarrollar el payload, en [[03 - PHP - del sink al laboratorio local|03]].

# 2 · La ruta por lenguaje

| Lenguaje | Primer intento | Si no basta |
| - | - | - |
| **PHP** | falsificar propiedades (*object injection*) para saltar validaciones | magic methods propios → `phpggc` → [[07 - PHPGGC y cadenas de gadgets\|07]] |
| **Python** | <mark style="background: #FFB86CA6;">payload directo</mark>: `pickle` ejecuta por diseño → [[08 - Python - pickle y su máquina virtual\|08]] | bypass de filtros, que no son blacklists útiles → [[10 - Bypass de filtros en deserialización Python\|10]] |
| **Python (otras libs)** | `!!python/object/apply:` en YAML, `py/reduce` en jsonpickle | [[11 - Más allá de pickle - JSONPickle, PyYAML y ruamel\|11]] |
| **Java / .NET** | cadena de gadgets desde el primer momento | depende de las librerías en el classpath |

La última fila es un sub-tema entero por sí misma: en Java y .NET no se escribe un payload, se **elige** uno entre decenas siguiendo el orden runtime → sink → formatter → gadget. Ese procedimiento, con la enumeración del `classpath`, el ViewState y qué hacer ante un `ObjectInputFilter`, está en [[18 - Playbook de deserialización avanzada]].

# 3 · Reporte

El parámetro y **la firma que lo identifica**, la prueba de que se deserializa (el error ante el blob corrupto es la más limpia y la menos invasiva), el techo alcanzado —object injection o RCE— y si hay HMAC, decir que existe y por qué no basta. Formato y severidad: `Red Team/Pentesting/11 - Documentación y reporting/06 - Cómo redactar un hallazgo.md`.

> [!warning]+ Un gadget que ejecuta es un cambio en el sistema del cliente
> <mark style="background: #FF5582A6;">Confirma con lo mínimo</mark>: una petición saliente a tu Collaborator, o un `sleep`. No lances una shell para demostrar una deserialización; el hallazgo se sostiene igual y el riesgo operativo es incomparable. Y recuerda que un `unserialize()` alcanzable deja rastro en el log de errores de PHP mucho antes de que el payload funcione → [[12 - Detección y evasión de deserialización|12]].

# Criterio de abandono

- Ninguna firma reconocible en ningún parámetro, cookie ni cabecera, y el blob corrupto no cambia nada → no hay deserialización por esa vía. En whitebox queda `phar://`, que no necesita que el dato *parezca* serializado.
- Hay firma HMAC y no hay fuga de la clave → el parche aguanta. <mark style="background: #FFB8EBA6;">Documéntalo como lo que es</mark>: una mitigación, no una corrección — si la clave se filtra en otro hallazgo, esto vuelve a estar vivo.
- Java o .NET con el sink confirmado pero ninguna cadena de gadgets funciona → depende del classpath, no de ti. Enumera las librerías por otra vía (código fuente, LFI, error verboso) antes de cerrar.
- PHP con object injection confirmada pero sin ningún magic method que lleve a ejecución, ni en la app ni en sus dependencias → el techo es saltarse validaciones, y eso ya se reporta. No inventes RCE.
- Sink ciego sin OOB y sin diferencia de tiempo → sin oráculo no hay confirmación. Reporta la presencia del sink si la viste en código.
- La app usa un formato seguro con restricción de clases (allowlist real, no blacklist) → es la corrección buena → [[13 - Defensa - formatos seguros y restricción de clases|13]]. Cierra y anótalo como control efectivo.

> [!info]+ Notas que sostienen cada paso
> [[00 - Serialización y deserialización - el formato por dentro|00]] · [[01 - Deserialización insegura - de dato a ejecución de código|01]] · [[02 - Identificar datos serializados y sus sinks|02 · firmas y sinks]] · [[03 - PHP - del sink al laboratorio local|03]] · [[04 - Object injection en PHP|04]] · [[05 - Magic methods de PHP y la ruta a RCE|05]] · [[06 - Deserialización PHAR - sinks que no parecen sinks|06 · PHAR]] · [[07 - PHPGGC y cadenas de gadgets|07]] · [[08 - Python - pickle y su máquina virtual|08]] · [[09 - Object injection y RCE en Python|09]] · [[10 - Bypass de filtros en deserialización Python|10]] · [[11 - Más allá de pickle - JSONPickle, PyYAML y ruamel|11]] · [[12 - Detección y evasión de deserialización|12]] · [[13 - Defensa - formatos seguros y restricción de clases|13]] · [[14 - Arsenal de herramientas de deserialización|14 · arsenal]].
