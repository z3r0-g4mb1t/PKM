---
tags:
  - Web/Red-Team
  - Deserializacion
  - Pentesting/Explotacion
Descripción: "La matriz gadget × formatter × plugin de ysoserial.net, qué gadgets conviene conocer y por qué hay que compilar desde master en 2026"
Fecha de actualización: 2026-12-03
Nota previa: "[[13 - ViewState de ASP.NET de punta a punta]]"
Nota siguiente: "[[15 - Defensa en .NET - TypeNameHandling y SerializationBinder]]"
Area: "[[Deserialización avanzada.base|Deserialización avanzada]]"
---
---

`ysoserial.net` es el `ysoserial` del mundo .NET, pero su modelo es más rico: no eliges solo una cadena, eliges una combinación de **gadget**, **formatter** y, a veces, **plugin**. Entender esos tres ejes es lo que convierte "probar payloads al azar" en elegir el correcto para el sink que encontraste. El catálogo de la herramienta en el arsenal está en [[14 - Arsenal de herramientas de deserialización|el arsenal de deserialización]]; aquí interesa cómo encajan las piezas.

# Los tres ejes

```shell-session
$ ysoserial.exe -g <gadget> -f <formatter> -c <comando> [-o base64] [-p <plugin>]
```

- **`-g` gadget** — la cadena que lleva a la ejecución (`ObjectDataProvider`, `TypeConfuseDelegate`, …).
- **`-f` formatter** — cómo se serializa, para que case con el sink del objetivo (`BinaryFormatter`, `Json.Net`, `LosFormatter`, `Xaml`, `SoapFormatter`, `DataContractSerializer`…).
- **`-p` plugin** — orquesta un escenario completo sobre un producto/mecanismo (`ViewState`, `Altserialization`, `DotNetNuke`, `ApplicationTrust`…), no solo un blob suelto.

# La matriz: no todo combina con todo

<mark style="background: #FF5582A6;">La regla de oro: el formatter lo decide el sink, y el gadget lo decide el formatter</mark>. No es intercambiable libremente:

| Gadget | Formatters compatibles | Requisito |
| --- | --- | --- |
| `TypeConfuseDelegate` | `BinaryFormatter`, `LosFormatter`, `NetDataContractSerializer`, `SoapFormatter` | Formatter binario que serialice delegados |
| `ObjectDataProvider` | `Json.Net`, `Xaml`, `SoapFormatter`, `LosFormatter`, `DataContractSerializer` | `PresentationFramework` (WPF) en el objetivo |
| `WindowsIdentity` | `Json.Net` | El clásico de `TypeNameHandling` |
| `TextFormattingRunProperties` | `LosFormatter`, `Xaml` | Sink XAML; usado en CVEs de SharePoint |
| `DataSet` / `RolePrincipal` | Varios | Según versión |

<mark style="background: #ADCCFFA6;">El flujo correcto es al revés de como se suele hacer</mark>: primero identificas el formatter del sink (en el whitebox, ver [[10 - Identificar y depurar deserialización en .NET]]), y solo entonces miras qué gadgets admite ese formatter y cuál cumple sus requisitos (¿hay WPF? ¿es binario?).

# Gadgets que conviene conocer

- **`ObjectDataProvider`** — el versátil (llama a cualquier método); primera opción con `Json.Net`/XAML. Ver [[11 - El gadget ObjectDataProvider]].
- **`TypeConfuseDelegate`** — el de `BinaryFormatter`, sin dependencias. Ver [[12 - El gadget TypeConfuseDelegate y BinaryFormatter]].
- **`WindowsIdentity`** — histórico, dispara con `Json.Net` + `TypeNameHandling`; muy presente en writeups.
- **`TextFormattingRunProperties`** — sink XAML aprovechado en vulnerabilidades de **SharePoint** (familia de CVEs de ViewState/XAML).

# Plugins: el atajo para productos reales

Los plugins hacen el trabajo pesado de un escenario concreto. El más útil es **`ViewState`** (forja un `__VIEWSTATE` firmado dado el `machineKey`, ver [[13 - ViewState de ASP.NET de punta a punta]]); **`Altserialization`** ataca el estado de sesión de ASP.NET; **`DotNetNuke`** y otros encapsulan cadenas específicas de esos CMS.

> [!warning]+ Compilar desde master en 2026
> `ysoserial.net` sigue **activo en `master`**, pero su última **release etiquetada es v1.36 (2023)**. Los gadgets y formatters añadidos después (y los fixes) **solo están en `master`**: para un engagement actual, clonar y compilar desde `master`, no bajar la release. Verificar el estado del repo contra la API de GitHub, como con cualquier tool del vault.

> [!danger]+ Cuidado con `-t` (test)
> La flag `-t` ejecuta el payload **en tu propia máquina** para validarlo. Útil para confirmar que el gadget funciona, pero literalmente corre el comando localmente — no la uses con un `-c` destructivo ni en una máquina que te importe.

> [!info]+ Fuentes
> Matriz de gadgets/formatters/plugins: [pwntester/ysoserial.net](https://github.com/pwntester/ysoserial.net) (README y código de `GadgetChains`). Investigación de gadgets JSON/.NET: [«Friday the 13th: JSON Attacks», Black Hat 2017](https://www.blackhat.com/docs/us-17/thursday/us-17-Munoz-Friday-The-13th-Json-Attacks.pdf). Estado de la herramienta: cruzar [[14 - Arsenal de herramientas de deserialización|arsenal de `36`]] y la API de GitHub.
