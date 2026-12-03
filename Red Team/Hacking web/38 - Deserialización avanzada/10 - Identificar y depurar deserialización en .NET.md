---
tags:
  - Web/Red-Team
  - Deserializacion
  - Pentesting/Enumeracion
Descripción: "Localizar el sink de deserialización en ensamblados decompilados y confirmar su alcanzabilidad depurando en vivo con dnSpyEx sobre w3wp/el proceso .NET"
Fecha de actualización: 2026-12-03
Nota previa: "[[09 - Serialización en .NET - formatters y decompilación]]"
Nota siguiente: "[[11 - El gadget ObjectDataProvider]]"
Area: "[[Deserialización avanzada.base|Deserialización avanzada]]"
---
---

Con los ensamblados decompilados sobre la mesa, el trabajo es el mismo que en cualquier whitebox: encontrar el sink y probar que un dato del atacante llega a él. La diferencia es que en .NET se puede **depurar el proceso en vivo** para cerrar la duda de alcanzabilidad sin montar un exploit completo, que es justo lo que las guías de "identificar funciones vulnerables" de HTB enseñan por encima y aquí se baja al detalle.

# Paso 1 — Localizar el sink en el código decompilado

Sobre los `.dll`/`.exe` abiertos en dnSpyEx/ILSpy, se busca por nombre de API. El barrido base:

```text
.Deserialize(            → BinaryFormatter, NetDataContractSerializer, SoapFormatter, JavaScriptSerializer
.ReadObject(             → DataContractSerializer / NetDataContractSerializer
LosFormatter / ObjectStateFormatter   → ViewState y Altserialization
TypeNameHandling         → Json.NET polimórfico (en JsonSerializerSettings)
JavaScriptTypeResolver   → JavaScriptSerializer peligroso
XamlReader.Parse         → sink de XAML (ObjectDataProvider)
```

<mark style="background: #ADCCFFA6;">El sink más valioso en .NET moderno no es `BinaryFormatter` (muerto en .NET 9) sino `TypeNameHandling`</mark>, que suele estar centralizado en un helper de serialización o en la configuración global de un `JsonSerializer`. Encontrarlo en un punto implica que **todos** los endpoints que usan ese helper son candidatos.

# Paso 2 — Trazar la entrada (taint)

Un sink inalcanzable no es un hallazgo. Para cada sink, remontar hacia atrás hasta la entrada no confiable (trazado inverso, como en [[02 - Code review - alcance, priorización y lectura]]):

- **Directa**: cuerpo de la petición, parámetro, cookie, cabecera.
- **ViewState**: el `__VIEWSTATE` llega del navegador en cada postback — reachable por diseño (ver [[13 - ViewState de ASP.NET de punta a punta]]).
- **Segundo orden**: el blob viene de BBDD, caché (Redis, `Session` persistida), cola o fichero que un usuario escribió antes. Es lo que más se escapa.

<mark style="background: #FFB8EBA6;">Anotar qué rol/condición hace falta para alcanzar el sink</mark> — anónimo, autenticado, admin — porque decide la severidad.

# Paso 3 — Depurar en vivo con dnSpyEx

Aquí está la ventaja de .NET. En vez de deducir la alcanzabilidad leyendo, se confirma ejecutando:

1. **Adjuntar** dnSpyEx al proceso: `w3wp.exe` (IIS clásico, ASP.NET Framework), `dotnet.exe`/el ejecutable (Kestrel/.NET Core), o el servicio.
2. **Breakpoint** en la línea del `Deserialize`/`ReadObject`.
3. Enviar una petición de prueba con un blob benigno (p. ej. un objeto serializado trivial) y ver si el breakpoint salta → el input llega al sink.
4. Inspeccionar el objeto entrante, el stack y, con *edit-and-continue*, **parchear localmente** para iterar el payload sin reiniciar.

<mark style="background: #8000E1A6;">Que el breakpoint salte con tu input es la prueba de alcanzabilidad: a partir de ahí el único trabajo restante es la cadena de gadgets</mark>, no averiguar si el camino existe.

> [!warning]+ machineKey antes que nada en ViewState
> Si el sink es ViewState, el camino está garantizado (el `__VIEWSTATE` siempre vuelve al servidor), pero hace falta el `machineKey` para firmar. Antes de depurar, buscar la clave en `web.config` (vía LFI, source leak, o el propio decompilado si está embebida), en configuraciones de ejemplo y en la base de claves por defecto de `blacklist3r`. Sin `machineKey` válido, el servidor rechaza el ViewState antes de deserializar.

> [!info]+ Diferencia con Java
> En Java no sueles tener el bytecode de la app a mano ni un depurador adjunto en producción; trabajas más a ciegas (URLDNS, GadgetProbe). En .NET, la decompilación + dnSpyEx te dan visibilidad casi de whitebox incluso partiendo de un binario. Aprovéchalo: confirma el sink depurando antes de invertir en el exploit.

> [!info]+ Fuentes
> Depuración de ensamblados: [dnSpyEx](https://github.com/dnSpyEx/dnSpy). Recuperación de `machineKey`: [blacklist3r (NotSoSecure/g0tmi1k)](https://github.com/NotSoSecure/Blacklist3r). Metodología de taint: nota [[02 - Code review - alcance, priorización y lectura]] del vault.
