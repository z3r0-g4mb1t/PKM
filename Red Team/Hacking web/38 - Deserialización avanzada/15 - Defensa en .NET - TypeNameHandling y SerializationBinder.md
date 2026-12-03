---
tags:
  - Web/Red-Team
  - Deserializacion
  - Tipo/Defensa
Descripción: "Cómo se mitiga la deserialización en .NET sin un filtro universal tipo JEP 290: TypeNameHandling.None, SerializationBinder, abandono de BinaryFormatter y endurecimiento de ViewState"
Fecha de actualización: 2026-12-03
Nota previa: "[[14 - ysoserial.net por dentro]]"
Nota siguiente: "[[16 - Detección y evasión en deserialización de lenguajes compilados]]"
Area: "[[Deserialización avanzada.base|Deserialización avanzada]]"
---
---

.NET no tiene un filtro universal de deserialización como el JEP 290 de Java: <mark style="background: #FF5582A6;">la defensa es **por formatter**</mark>, y eso significa que una app con varios serializadores puede estar bien protegida en uno y abierta en otro. Para el atacante, esto es una pista: no basta con ver un `SerializationBinder` en un sitio para descartar la deserialización en toda la app.

# Json.NET: el `TypeNameHandling` y su binder

El caso más común hoy. La regla:

- `TypeNameHandling.None` (**el default**) es seguro: Json.NET no lee el tipo del dato.
- `All`/`Objects`/`Auto` con entrada no confiable es explotable (ver [[11 - El gadget ObjectDataProvider]]).

Si el polimorfismo es imprescindible, la mitigación correcta es un `SerializationBinder` (hoy `ISerializationBinder`) que **allow-liste** los tipos esperados y rechace todo lo demás:

```csharp
public sealed class MiBinder : ISerializationBinder {
    static readonly HashSet<string> Permitidos = new() { "MiApp.Modelo.Pedido", ... };
    public Type BindToType(string asm, string type) {
        if (!Permitidos.Contains(type)) throw new SecurityException($"Tipo no permitido: {type}");
        return Type.GetType($"{type}, {asm}");
    }
    public void BindToName(Type t, out string asm, out string name) { asm = null; name = t.FullName; }
}
```

<mark style="background: #ADCCFFA6;">Igual que en Java, allow-list, no blacklist</mark>: una denegación de tipos "malos conocidos" la evade cualquier gadget en un tipo permitido.

# Abandonar los formatters inseguros

La guía oficial de Microsoft es tajante: **no usar `BinaryFormatter`** (eliminado en .NET 9), ni `NetDataContractSerializer`/`SoapFormatter`/`ObjectStateFormatter` con datos no confiables. Alternativas seguras:

- `System.Text.Json` — sin *type handling* polimórfico por defecto.
- `DataContractSerializer` / `XmlSerializer` — exigen **tipos conocidos** declarados de antemano (`[KnownType]`), así que el dato no elige la clase.

<mark style="background: #8000E1A6;">La única defensa completa es la misma que en Java: no deserializar datos no confiables con un formatter que acepte el tipo en el dato</mark>. Todo lo demás es reducir superficie.

# Endurecer el ViewState

Como el `__VIEWSTATE` es inevitablemente datos que vuelven del cliente (ver [[13 - ViewState de ASP.NET de punta a punta]]), la defensa es proteger la clave:

- **`machineKey` fuerte y aleatoria**, nunca la de ejemplo del producto ni una compartida entre entornos.
- Mantener **`ViewStateMac` activado** (default en 4.5+) y **cifrar** (`decryption`).
- Aislar la clave por aplicación (`IsolateApps`) para que filtrar una no comprometa a las vecinas.
- **Rotar** la clave ante cualquier sospecha de filtración (`web.config` expuesto, backup accesible).

# Lo que el atacante lee entre líneas

> [!warning]+ Señales de que la defensa es incompleta
> - `TypeNameHandling != None` **sin** `SerializationBinder`, o con un binder de **blacklist**.
> - Un binder presente en un endpoint pero ausente en otro helper de serialización (defensa parcial).
> - `BinaryFormatter`/`LosFormatter` todavía en uso "porque es interno" — si el dato cruza una frontera de confianza, no lo es.
> - `machineKey` embebida en el repositorio o en la imagen de contenedor.

> [!info]+ Paralelo y diferencia con Java
> Java tiene un filtro **transversal** (`ObjectInputFilter`/JEP 290) que cubre `ObjectInputStream`, aunque con default abierto (ver [[08 - Defensa en Java - ObjectInputFilter, JEP 290 y sus límites]]). .NET **no** tiene equivalente: cada formatter se defiende por su cuenta. Esto hace el inventario de sinks aún más crítico en .NET — no hay un único interruptor que apagar.

> [!info]+ Fuentes
> [«Deserialization risks in use of BinaryFormatter and related types» (Microsoft Learn)](https://learn.microsoft.com/en-us/dotnet/standard/serialization/binaryformatter-security-guide), [Json.NET `TypeNameHandling` (Newtonsoft)](https://www.newtonsoft.com/json/help/html/SerializeTypeNameHandling.htm) y [OWASP Deserialization Cheat Sheet — sección .NET](https://cheatsheetseries.owasp.org/cheatsheets/Deserialization_Cheat_Sheet.html).
