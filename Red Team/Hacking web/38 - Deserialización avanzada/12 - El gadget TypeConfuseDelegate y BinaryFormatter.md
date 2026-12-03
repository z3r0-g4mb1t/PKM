---
tags:
  - Web/Red-Team
  - Deserializacion
Descripción: "Cómo un delegado serializado con el método confundido acaba llamando a Process.Start, por qué es el gadget por defecto de BinaryFormatter y qué cambia con su retirada en .NET 9"
Fecha de actualización: 2026-12-03
Nota previa: "[[11 - El gadget ObjectDataProvider]]"
Nota siguiente: "[[13 - ViewState de ASP.NET de punta a punta]]"
Area: "[[Deserialización avanzada.base|Deserialización avanzada]]"
---
---

`TypeConfuseDelegate` es el gadget por defecto de `BinaryFormatter` y el "ejemplo binario" de HTB. Su valor es que <mark style="background: #FFB86CA6;">no depende de WPF ni de ninguna librería externa: abusa de cómo .NET serializa los **delegados**, que están en el núcleo del runtime</mark>. Donde `ObjectDataProvider` falla por no haber `PresentationFramework` (ver [[11 - El gadget ObjectDataProvider]]), éste suele funcionar.

# Delegados: la pieza que se abusa

Un delegado en .NET es un puntero a método con tipo. Un `MulticastDelegate` guarda una **lista de invocación**: pares (objeto destino, método) que se ejecutan en orden al invocar el delegado. Y los delegados son **serializables**: su lista de invocación viaja en el stream, incluyendo a qué método apunta cada entrada.

<mark style="background: #ADCCFFA6;">La "confusión de tipos" consiste en declarar un delegado con una firma (p. ej. `Comparison<string>`, que compara dos strings) pero hacer que su entrada de invocación apunte a **otro** método de firma compatible a bajo nivel: `Process.Start(ProcessStartInfo)`</mark>. El compilador nunca lo permitiría, pero la serialización no valida esa coherencia: el stream se escribe a mano (vía ysoserial.net) con el método ya cambiado.

# De la deserialización a `Process.Start`

El gadget empaqueta ese delegado confundido como el **comparador** de un `SortedSet<T>`:

```text
SortedSet<string>  con  Comparer = delegado_confuso
  └─ al deserializar, el set se reconstruye y se re-ordena
       └─ para ordenar, invoca el comparador
            └─ el comparador "compara" llamando en realidad a Process.Start(...)
```

Al reconstruir el `SortedSet`, .NET necesita ordenar sus elementos y para eso invoca el comparador — que es el delegado confundido → ejecuta `Process.Start`. <mark style="background: #8000E1A6;">La deserialización de una colección ordenada dispara, sola, la ejecución del método confundido</mark>. No hace falta que la app use el objeto.

```shell-session
$ ysoserial.exe -g TypeConfuseDelegate -f BinaryFormatter -c "calc.exe" -o base64
```

# Qué formatters lo transportan

`TypeConfuseDelegate` necesita un formatter que serialice grafos arbitrarios **incluyendo delegados y campos privados**: `BinaryFormatter`, `NetDataContractSerializer`, `SoapFormatter`, `LosFormatter` (ViewState). No funciona con `Json.NET`, porque los delegados no sobreviven a una serialización JSON genérica — ahí se usa `ObjectDataProvider`.

# El cambio de .NET 9

Como `TypeConfuseDelegate` es el gadget por defecto de `BinaryFormatter`, y <mark style="background: #FF5582A6;">`BinaryFormatter` fue **eliminado en .NET 9**</mark>, este gadget queda relegado a:

- **.NET Framework** (4.x), donde `BinaryFormatter` sigue plenamente operativo → gran base instalada todavía.
- Apps que resucitaron el formatter con el paquete de compatibilidad (un hallazgo en sí).
- Vía `LosFormatter`/`ObjectStateFormatter` del **ViewState**, que es `BinaryFormatter`-adyacente y sigue vivo en ASP.NET Framework (ver [[13 - ViewState de ASP.NET de punta a punta]]).

En .NET moderno sin ViewState, el camino es `ObjectDataProvider` sobre `Json.NET`. La elección del gadget sigue, otra vez, a la del formatter, que sigue a la del runtime.

> [!info]+ Por qué dos gadgets y no uno
> `ObjectDataProvider` cubre los formatters que llevan **tipo + propiedades** (Json.NET, XAML, XML) pero exige WPF. `TypeConfuseDelegate` cubre los formatters **binarios que serializan delegados** (BinaryFormatter y familia) sin dependencias externas. Entre los dos cubres casi todo el espectro .NET; por eso HTB enseña justo esos dos.

> [!info]+ Fuentes
> Gadget y mecánica del delegado: [pwntester/ysoserial.net](https://github.com/pwntester/ysoserial.net) (gadget `TypeConfuseDelegate`, basado en el trabajo de James Forshaw sobre serialización de delegados). Retirada de BinaryFormatter: [Microsoft Learn — BinaryFormatter migration guide](https://learn.microsoft.com/en-us/dotnet/standard/serialization/binaryformatter-migration-guide/).
