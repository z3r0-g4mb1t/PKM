---
tags:
  - Web/Red-Team
  - Deserializacion
Descripción: "El gadget universal de .NET que invoca un método arbitrario: cómo ObjectDataProvider llama a Process.Start y cómo llega vía Json.NET, XAML y los formatters XML"
Fecha de actualización: 2026-12-03
Nota previa: "[[10 - Identificar y depurar deserialización en .NET]]"
Nota siguiente: "[[12 - El gadget TypeConfuseDelegate y BinaryFormatter]]"
Area: "[[Deserialización avanzada.base|Deserialización avanzada]]"
---
---

`ObjectDataProvider` es el gadget que conviene aprender primero en .NET porque es el más versátil: <mark style="background: #FFB86CA6;">permite invocar **cualquier método** de cualquier tipo con los argumentos que quieras</mark>, y encaja con casi todos los formatters que aceptan tipo en el dato. Si en Java el gadget estrella es `TemplatesImpl`, en .NET es éste.

# Qué es y por qué invoca métodos

`System.Windows.Data.ObjectDataProvider` vive en `PresentationFramework.dll` (WPF). Su propósito legítimo es el *data binding*: crear un objeto y llamar a un método suyo para exponer el resultado a la interfaz. Para eso expone tres propiedades que, juntas, son una primitiva de "llama a este método":

- `ObjectType` / `ObjectInstance` — el tipo a instanciar.
- `MethodName` — el método a invocar.
- `MethodParameters` — los argumentos.

<mark style="background: #8000E1A6;">Y aquí el detalle que lo hace gadget: `ObjectDataProvider` invoca el método **en cuanto se le asignan las propiedades**, no cuando la UI lo pide</mark>. Así que basta con que la deserialización rellene esas propiedades para que se ejecute. El payload canónico:

```text
ObjectType        = System.Diagnostics.Process
MethodName        = Start
MethodParameters  = ["cmd.exe", "/c calc.exe"]
```

Al deserializar un `ObjectDataProvider` con esos valores, .NET ejecuta `Process.Start("cmd.exe","/c calc.exe")` → RCE.

# Cómo se entrega: un gadget, varios formatters

Lo potente es que el mismo gadget se adapta al formatter del objetivo. `ysoserial.net -g ObjectDataProvider -f <formatter>` lo genera para cada uno:

- **Json.NET** (`-f Json.Net`) — con `TypeNameHandling != None`, el JSON lleva `"$type":"System.Windows.Data.ObjectDataProvider, PresentationFramework"` y las propiedades. Es el vector más común en apps modernas.
- **XAML** (`-f Xaml`) — `System.Windows.Markup.XamlReader.Parse(xml)` instancia el objeto descrito en XAML; `ObjectDataProvider` en XAML ejecuta el método. Sink habitual cuando la app parsea XAML de entrada.
- **XML / SOAP** (`-f LosFormatter`, `-f SoapFormatter`, `-f NetDataContractSerializer`) — el mismo gadget serializado en el formato correspondiente.

Para los formatters que no aceptan `ObjectDataProvider` directamente se envuelve en `ExpandedWrapper<ObjectDataProvider, ...>`, un truco que ysoserial.net aplica solo.

```shell-session
$ ysoserial.exe -g ObjectDataProvider -f Json.Net -c "calc.exe"
$ ysoserial.exe -g ObjectDataProvider -f LosFormatter -c "whoami" -o base64
```

# El requisito: PresentationFramework

<mark style="background: #FFB8EBA6;">`ObjectDataProvider` necesita `PresentationFramework.dll` (WPF) en el objetivo</mark>. En **.NET Framework** sobre Windows está casi siempre disponible. En **.NET Core/5+**, WPF solo existe en el *Windows Desktop runtime*, no en el runtime base ni en Linux. Contra una API .NET en Linux, este gadget no sirve y hay que buscar otro (o `TypeConfuseDelegate`, ver [[12 - El gadget TypeConfuseDelegate y BinaryFormatter]]). Es la primera comprobación: ¿qué runtime y qué SO?

> [!example]+ Flujo completo contra Json.NET
> 1. Whitebox revela `TypeNameHandling.All` en el `JsonSerializerSettings` de un endpoint que acepta JSON del usuario.
> 2. `ysoserial.exe -g ObjectDataProvider -f Json.Net -c "powershell -enc ..."`.
> 3. Se envía el JSON con `$type` al endpoint; `JsonConvert.DeserializeObject` instancia `ObjectDataProvider` → `Process.Start` → shell.

> [!warning]+ Por qué no siempre funciona a la primera
> `TypeNameHandling` puede ir acompañado de un `SerializationBinder` que restrinja los tipos (ver [[15 - Defensa en .NET - TypeNameHandling y SerializationBinder]]); si lo hay, `ObjectDataProvider`/`PresentationFramework` puede estar fuera de la allow-list. Ahí toca buscar un gadget permitido o un bypass del binder.

> [!info]+ Fuentes
> Gadget y formatters: [pwntester/ysoserial.net](https://github.com/pwntester/ysoserial.net) (gadget `ObjectDataProvider`). Investigación original de gadgets .NET: [«Friday the 13th: JSON Attacks», Muñoz & Mirosh, Black Hat 2017](https://www.blackhat.com/docs/us-17/thursday/us-17-Munoz-Friday-The-13th-Json-Attacks.pdf). API: [`ObjectDataProvider` (Microsoft Learn)](https://learn.microsoft.com/en-us/dotnet/api/system.windows.data.objectdataprovider).
