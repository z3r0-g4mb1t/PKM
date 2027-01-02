---
tags:
  - Web/Red-Team
  - Deserializacion
  - Pentesting/Explotacion
Descripción: "El vector de deserialización .NET más explotado en real: cómo se firma el __VIEWSTATE con machineKey, cómo se falsifica con ysoserial.net y de dónde sale la clave"
Fecha de actualización: 2026-12-03
Nota previa: "[[12 - El gadget TypeConfuseDelegate y BinaryFormatter]]"
Nota siguiente: "[[14 - ysoserial.net por dentro]]"
Area: "[[Deserialización avanzada.base|Deserialización avanzada]]"
---

El ViewState de ASP.NET es la deserialización .NET que de verdad cae en engagements reales, no en labs: ASP.NET Web Forms sigue corriendo bajo una enorme cantidad de aplicaciones corporativas, y <mark style="background: #FFB86CA6;">el `__VIEWSTATE` es un objeto serializado que viaja al cliente y vuelve en cada *postback*</mark> — reachable por diseño, sin segundo orden ni condiciones raras. Lo único que lo protege es una firma; si la clave cae, es RCE.

# Qué es el __VIEWSTATE

Web Forms guarda el estado de la página entre *postbacks* en un campo oculto `__VIEWSTATE` (Base64). Lo serializa `ObjectStateFormatter` (que envuelve a `LosFormatter`), un formatter que **acepta tipo en el dato** → es un sink de deserialización en toda regla. Si pudieras poner tu propio objeto ahí, un gadget (`TypeConfuseDelegate`, `ObjectDataProvider`) daría RCE.

# Lo que lo protege: machineKey

ASP.NET firma e (opcionalmente) cifra el ViewState con la configuración `machineKey` del `web.config`:

- `validationKey` + `validation` (alg, p. ej. HMACSHA256) — **MAC** que detecta manipulación. Desde **.NET 4.5, `ViewStateMac` está forzado por defecto**: sin firma válida, el servidor rechaza el ViewState antes de deserializarlo.
- `decryptionKey` + `decryption` (p. ej. AES) — cifrado opcional del contenido.

```xml
<machineKey validationKey="A1B2..." decryptionKey="C3D4..."
            validation="HMACSHA256" decryption="AES" />
```

<mark style="background: #FF5582A6;">Todo el ataque se reduce a conseguir el `machineKey`</mark>. Con la `validationKey` puedes firmar un ViewState forjado; si además hay cifrado, necesitas la `decryptionKey`.

# El ataque: forjar con ysoserial.net

El plugin `ViewState` de ysoserial.net construye un `__VIEWSTATE` firmado (y cifrado si procede) que incrusta un gadget:

```shell-session
$ ysoserial.exe -p ViewState -g TypeConfuseDelegate -c "powershell -enc <b64>" \
    --generator="CA0B0334" \
    --validationkey="A1B2..." --validationalg="HMACSHA256" \
    --path="/vulnerable.aspx" --apppath="/"
```

Al enviar ese valor como `__VIEWSTATE`, el servidor valida la firma (correcta, porque tienes la clave), pasa a `ObjectStateFormatter.Deserialize` → dispara el gadget → RCE. Parámetros clave:

- `--generator` = el valor `__VIEWSTATEGENERATOR` de la página (identifica el control; viaja en el HTML).
- `--path`/`--apppath` entran en el cálculo del MAC; tienen que coincidir con la página objetivo.

# De dónde sale el machineKey

Esta es la parte que separa el lab del engagement real:

- **Divulgación de `web.config`** — vía LFI, path traversal, source leak, backup (`web.config.bak`, `.old`), o el propio decompilado si la clave está embebida. El hallazgo más limpio.
- **Claves por defecto / de ejemplo** — productos que **envían una `machineKey` estática** en su configuración de muestra y la gente no la cambia. `blacklist3r` mantiene una base de claves conocidas y las prueba contra un ViewState capturado.
- **`ViewStateMac` desactivado** (apps pre-4.5 con `EnableViewStateMac=false`, o `MAC` roto como en CVE-2020-0688 de Exchange) → **ni siquiera hace falta la clave**: se deserializa sin firma.

> [!important]+ 2026 — la clase "static machineKey" sigue viva
> `CVE-2025-53690` (Sitecore) es exactamente esto: una `machineKey` estática distribuida en la documentación/plantillas del producto permitió forjar ViewState y lograr RCE masiva; está en el **catálogo KEV de CISA**. Es el mismo patrón que ya se vio con Telerik UI y otros: una clave compartida o por defecto convierte una feature en RCE preautenticada. Buscar siempre si el producto objetivo documenta o incluye una `machineKey`.

> [!warning]+ Captura primero, forja después
> El orden completo para conseguir la clave, de lo más barato a lo más caro, está en [[18 - Playbook de deserialización avanzada]]. Antes de forjar, **captura un `__VIEWSTATE` legítimo** de la app y pásalo por `blacklist3r`: si la clave es conocida/por defecto, te la da directamente y te ahorras buscar el `web.config`. Y confirma si va cifrado (necesitarás `decryptionKey`) o solo firmado.

> [!info]+ Fuentes
> Plugin ViewState: [pwntester/ysoserial.net](https://github.com/pwntester/ysoserial.net). Recuperación de claves: [Blacklist3r (NotSoSecure)](https://github.com/NotSoSecure/Blacklist3r). Técnica de referencia: [«Exploiting ViewState Deserialization», Soroush Dalili / PortSwigger](https://portswigger.net/kb/issues/00400a00_asp-net-viewstate-without-mac-enabled) y el aviso de `CVE-2025-53690` en el [KEV de CISA](https://www.cisa.gov/known-exploited-vulnerabilities-catalog).
