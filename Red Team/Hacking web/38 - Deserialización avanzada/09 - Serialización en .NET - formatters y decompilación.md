---
tags:
  - Web/Red-Team
  - Deserializacion
Descripción: "El panorama de formatters de .NET ordenado por peligro, por qué BinaryFormatter desapareció en .NET 9 y cómo la decompilación hace del whitebox .NET algo casi de código fuente"
Fecha de actualización: 2026-12-03
Nota previa: "[[08 - Defensa en Java - ObjectInputFilter, JEP 290 y sus límites]]"
Nota siguiente: "[[10 - Identificar y depurar deserialización en .NET]]"
Area: "[[Deserialización avanzada.base|Deserialización avanzada]]"
---
---

.NET es el otro gran ecosistema de gadget chains, y el único que HTB sí cubre (módulo *Advanced Deserialization*). El modelo mental es idéntico al de Java —el atacante controla qué tipo se instancia—, pero cambian dos cosas que conviene fijar antes de los gadgets: **cuál de la docena de serializadores de .NET es peligroso**, y el hecho de que en .NET la **decompilación** devuelve algo casi igual al código fuente, lo que hace el whitebox mucho más rentable.

# La línea que separa formatters seguros de inseguros

.NET llama *formatters* a sus serializadores, y hay muchos. La regla que los ordena: <mark style="background: #ADCCFFA6;">un formatter es peligroso si **el propio dato dicta el tipo** a instanciar (serialización polimórfica); es razonablemente seguro si exige un tipo conocido de antemano</mark>.

| Formatter | Formato | ¿Tipo en el dato? | Peligro |
| --- | --- | --- | --- |
| `BinaryFormatter` | Binario | Sí | **Máximo** · inseguro por diseño · **eliminado en .NET 9** |
| `NetDataContractSerializer` | XML | Sí | Alto |
| `SoapFormatter` | XML/SOAP | Sí | Alto |
| `LosFormatter` / `ObjectStateFormatter` | Binario (ViewState) | Sí | Alto · es el motor del `__VIEWSTATE` (ver [[13 - ViewState de ASP.NET de punta a punta]]) |
| `JavaScriptSerializer` + `JavaScriptTypeResolver` | JSON | Sí (con resolver) | Alto |
| `Json.NET` (`Newtonsoft`) | JSON | Solo si `TypeNameHandling != None` | Condicional |
| `DataContractSerializer` / `XmlSerializer` | XML | No (tipos conocidos) | Bajo |
| `System.Text.Json` | JSON | No por defecto | Bajo |

<mark style="background: #FFB86CA6;">Los cuatro primeros instancian lo que el dato les diga: son el equivalente de `ObjectInputStream` sin filtro</mark>. `Json.NET` es el caso que más se ve hoy, y su peligro es binario: con `TypeNameHandling.None` (el default) es seguro; con `All`/`Objects`/`Auto` acepta un campo `$type` controlado por el atacante.

# BinaryFormatter y el cambio de 2026

`BinaryFormatter` fue el `BinaryFormatter`-de-todo durante años y el sink de la mayoría de RCE .NET. Su trayectoria: deprecado en .NET 5, marcado obsoleto como error, y <mark style="background: #FF5582A6;">**eliminado en .NET 9**</mark> — sus APIs existen pero lanzan `PlatformNotSupportedException`, y el flag de compatibilidad ya no basta.

La consecuencia operativa es importante para no perder el tiempo:

- Si encuentras `BinaryFormatter` **funcionando**, el objetivo es **.NET Framework** (que no está afectado y sigue plenamente expuesto) o alguien instaló el paquete `System.Runtime.Serialization.Formatters` para resucitarlo —*«unsupported and not recommended»*—, lo cual **es en sí un hallazgo**.
- En .NET moderno (Core / 5-9), la superficie viva se desplaza a `Json.NET` con `TypeNameHandling` y al **ViewState** de ASP.NET Framework. No busques `BinaryFormatter` en una app .NET 8 y concluyas que no hay deser: busca `TypeNameHandling`.

# Por qué el whitebox .NET es tan productivo

.NET compila a **CIL/MSIL**, un bytecode de alto nivel que conserva nombres, tipos y estructura. Un decompilador reconstruye código C# casi idéntico al original a partir de un `.dll`/`.exe`, sin necesidad de código fuente. Herramientas:

- **dnSpyEx** — el fork vivo de dnSpy (el original está archivado): decompila **y depura** ensamblados .NET, con *edit-and-continue*.
- **ILSpy**, **dotPeek** (JetBrains), **dncil** — decompiladores alternativos.

<mark style="background: #8000E1A6;">Esto convierte un pentest .NET "black-box" en uno whitebox de facto</mark>: bajas los ensamblados (de la app, de `/bin`, de un instalador) y lees el código. La metodología de revisión —mapa de entradas, sinks, taint— es la misma de [[02 - Code review - alcance, priorización y lectura]], aplicada a código decompilado.

> [!important]+ El inventario de sinks .NET
> En la revisión, buscar llamadas a `.Deserialize(`/`.ReadObject(` de cualquiera de los formatters peligrosos, y la configuración `TypeNameHandling` de Json.NET (en `JsonSerializerSettings`, a menudo en un helper global). Trazar de dónde viene el `byte[]`/`string`: request, cookie, `__VIEWSTATE`, fichero subido, fila de BBDD (segundo orden).

> [!info]+ Fuentes
> Panorama y recomendación de MSFT: [«Deserialization risks in use of BinaryFormatter» (Microsoft Learn)](https://learn.microsoft.com/en-us/dotnet/standard/serialization/binaryformatter-security-guide) y [BinaryFormatter obsoletion/removal](https://learn.microsoft.com/en-us/dotnet/standard/serialization/binaryformatter-migration-guide/). `TypeNameHandling`: [documentación de Json.NET](https://www.newtonsoft.com/json/help/html/SerializeTypeNameHandling.htm). Decompilador: [dnSpyEx](https://github.com/dnSpyEx/dnSpy).
