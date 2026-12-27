---
tags:
  - Evasion
  - Windows
  - EDR
  - Tipo/Introduccion
Descripción: "Esta área trata de operar contra sistemas protegidos — los que encuentras en cualquier cliente real, no en el lab"
Fecha de actualización: 2026-12-26
Nota previa: ""
Nota siguiente: "[[01 - Mapa de telemetría de Windows]]"
Area: "[[Fundamentos de evasión.base|Fundamentos de evasión]]"
---

Esta área trata de operar contra sistemas **protegidos** — los que encuentras en cualquier cliente real, no en el lab. La pieza que más duele en la post-explotación es el <mark style="background: #ADCCFFA6;">**EDR** (*Endpoint Detection and Response*): software instalado en workstations y servidores que recoge datos de seguridad del host (*telemetría*), los correla con lógica de detección y **responde**</mark> (alerta, bloquea o engaña). No es un antivirus: el AV clásico decide *fichero a fichero* con firmas estáticas; el EDR razona sobre **secuencias de comportamiento** en todo el endpoint y reenvía todo a un backend central donde un SOC caza al atacante. Evadir el AV es evitar una firma; evadir el EDR es no generar la constelación de eventos que dispara la alerta.

> [!info]+ Fuente base del área
> Todo este bloque parte del libro **Matt Hand, *Evading EDR*** (No Starch Press, 2023) — el mapa definitivo de cómo está construido un EDR por dentro. El libro es de 2023: cada técnica se contrasta con el estado del arte 2026 y lo desfasado se señala. Cita por-capítulo en cada nota.

# Los cuatro elementos de un EDR

## El agente

El <mark style="background: #ADCCFFA6;">agente es la aplicación que controla los sensores, hace análisis básico local y reenvía la telemetría al servidor central</mark> (que correla eventos de *todos* los agentes del entorno). Cuando algo le llama la atención, tiene **tres respuestas** posibles — y conviene conocer las tres, porque cambian tu tradecraft:

| Respuesta | Qué hace | Qué significa para ti |
| --- | --- | --- |
| **Log / alerta** | Manda el evento al dashboard o SIEM | La operación sigue, pero el reloj corre: un SOC maduro te caza |
| **Block** | Devuelve fallo a la API que llamaste | Tu acción no se ejecuta y sabes que fallaste |
| **Deceive** | Devuelve valores **falsos** (direcciones erróneas, máscaras de acceso alteradas) | <mark style="background: #FF5582A6;">Lo más peligroso: crees que funcionó y sigues operando sobre datos manipulados</mark> |

El modo *deceive* es el menos conocido y el más traicionero: gastas horas "depurando" tu herramienta sin saber que el EDR te está sirviendo basura a propósito.

## Telemetría

<mark style="background: #ADCCFFA6;">Telemetría es el dato crudo que genera un sensor o el propio host</mark>: cada acción —abrir un fichero, crear un proceso, tocar el registro— produce un *datapoint*. Hand usa la analogía del **radar**: cada evento es un *blip* en la pantalla. Un blip aislado casi nunca basta para decidir; por eso al EDR le interesa que la telemetría sea lo más **completa** posible, y a ti lo contrario: <mark style="background: #FFB86CA6;">tu objetivo defensivo-inverso es **prevenir, limitar o normalizar** el flujo de telemetría</mark> (que no se genere, que no se recoja, o que se confunda con tráfico legítimo) para forzar un *falso negativo*.

## Sensores

Si la telemetría son los blips, los sensores son el radar que los produce: <mark style="background: #ADCCFFA6;">componentes que se sitúan *inline* de algún proceso del sistema, interceptan el dato y lo reenvían al agente</mark>. Como van en el camino crítico, deben ser **rapidísimos**: un sensor que añada 5 ms a cada consulta de registro, con miles de consultas por segundo, mete segundos de lag y ahuyenta al cliente. Esa presión por el rendimiento es una **grieta explotable** — hay telemetría que el EDR *podría* recoger pero no recoge para no penalizar al host.

Los sensores son de dos clases:
- **Nativos del SO**: event log, [[14 - Event Tracing for Windows|ETW]], contadores del kernel.
- **Propios del EDR**: [[04 - Function-hooking DLLs|hooking DLLs]], [[07 - Notificaciones de creación de proceso e hilo|drivers de kernel]], [[12 - Minifilter drivers de filesystem|minifilters]], [[13 - Filtros de red y WFP|network filters]].

## Detecciones

<mark style="background: #ADCCFFA6;">Una detección es la lógica que correla telemetría discreta con un comportamiento</mark>. Puede ser una condición única (hash de malware conocido) o una secuencia compleja (*un hijo de `chrome.exe` que habla por TCP/88 con el DC*). Vive en el **agente** (respuesta inmediata pero análisis limitado) o en el **backend** (muchas reglas pero con delay), o en ambos. Esa dualidad importa: una detección de backend depende del canal agente→servidor, y ese canal es en sí mismo un objetivo de evasión ([[02 - Cómo se construye una detección|configuration bypass]]).

# Niveles de diseño del agente

No todos los EDR son iguales. Hand los clasifica en tres niveles de sofisticación:

- **Básico** — scanner estático + driver de kernel + hooking DLL + servicio agente. Ve creación de procesos, llamadas a APIs sensibles (`CreateRemoteThread`) y firmas de ficheros. **No** ve creación/borrado de ficheros ni red.
- **Intermedio** — <mark style="background: #FFB8EBA6;">donde cae la **mayoría** de EDR que encontrarás</mark>. Añade [[13 - Filtros de red y WFP|network filter drivers]], [[12 - Minifilter drivers de filesystem|minifilters]], consumidores [[14 - Event Tracing for Windows|ETW]] y [[20 - ELAM drivers|ELAM]]. Cubre red, filesystem y provee redundancia (si un sensor falla, otro recoge el testigo).
- **Avanzado** — hipervisores (interceptan syscalls, virtualizan componentes, sandbox), *adversary deception*. Poco común aún; más orientado a prevención que a detección.

```mermaid
flowchart TD
  subgraph EP[Endpoint]
    P[Proceso de usuario] -->|APIs hooked| H[Hook DLL]
    IMG[Imagen PE / memoria] --> SC[Static scanner]
    P --> IMG
    H -->|telemetría de API| DRV[Driver de kernel]
    P -->|callbacks de kernel| DRV
    FS[Filesystem] --> MF[Minifilter]
    NETs[Pila de red] --> NF[Network filter]
    OSa[SO y apps] --> ETWc[Consumidor ETW]
    ELAMd[ELAM driver] --> DRV
    DRV --> AS[Servicio agente]
    MF --> AS
    NF --> AS
    ETWc --> AS
    SC --> AS
  end
  AS -->|telemetría agregada| SRV[(Backend EDR)]
  SRV --> SOC[SOC / SIEM]
```

# Qué ha cambiado en 2026

El libro describe el *hooking* de userland como pieza central del nivel básico. Hoy **varios EDR punteros pesan cada vez menos en el hooking** (ruidoso y evadible desde userland) y se apoyan en fuentes que el atacante no controla desde su proceso:

- <mark style="background: #8000E1A6;">**Microsoft Defender for Endpoint** apenas usa hooking DLL</mark>: se sostiene sobre [[16 - EtwTi y Protected Processes|ETW-TI]] (eventos de kernel firmados), callbacks de kernel y minifilter. Por eso las evasiones de userland (unhooking, syscalls directos) no lo tocan.
- **CrowdStrike Falcon**, **SentinelOne** y **Cortex XDR** operan con driver propio de kernel + ETW; el hooking de userland, cuando existe, es complementario.
- **Elastic Defend** es open-source en su lógica y publica sus [reglas de detección](https://github.com/elastic/detection-rules) — la mejor ventana pública a cómo piensa un EDR (lo usamos en [[02 - Cómo se construye una detección]]).

> [!important]+ La consecuencia operativa
> <mark style="background: #FFB86CA6;">No existe "la evasión de EDR"</mark>. Cada sensor se evade a su manera y ningún producto usa el mismo conjunto. Una técnica que ciega el hooking de userland es inútil contra un EDR que recoge lo mismo por ETW-TI o por su driver. Evadir es un ejercicio **por-sensor y por-producto**: hay que saber *quién* recoge *qué* dato — el mapa de la nota siguiente.

# Lo que viene: Windows Endpoint Security Platform

El cambio estructural con más consecuencias del área, y no aparece en ninguna fuente anterior a 2026. Tras el incidente global de CrowdStrike de julio de 2024, Microsoft arrancó un programa para **sacar a los antivirus del kernel**: la **Windows Endpoint Security Platform (WESP)** ofrece a los vendors un conjunto de APIs en **modo usuario** con las que construir el agente sin cargar un driver propio.

| Hito | Fecha |
| --- | --- |
| Disponible desde la actualización no-crítica para Windows 11 25H2 / 26H2 | 28 de octubre de 2026 |
| Anuncio de disponibilidad general (Ignite) | 17 de noviembre de 2026 |
| Primeros productos (Bitdefender Free, Sophos Endpoint) | Q4 2026 |
| ESET | Febrero de 2027 |
| Defender sobre WESP (vista previa) | Q1 2027 |

Tres matices que importan más que las fechas:

- <mark style="background: #FFB8EBA6;">**No hay plazo de migración obligatorio.**</mark> Es una plataforma alternativa, no un cierre del kernel. Los drivers de los agentes actuales siguen funcionando, y van a seguir funcionando durante años.
- **El kernel no desaparece debajo.** Elastic Security Labs analizó la plataforma y encontró que <mark style="background: #FF5582A6;">sigue habiendo un driver de kernel por debajo</mark>: lo que cambia es quién lo escribe (Microsoft) y qué superficie expone (APIs estables, no código del vendor en anillo 0).
- **Para un operador, la pregunta cambia de sitio.** Si el agente deja de tener driver propio, desaparecen las vías de [[23 - BYOVD y kill del EDR|ataque al driver del vendor]] y de localización del callback, pero aparecen unas APIs documentadas y unos canales de telemetría comunes — es decir, un objetivo **más homogéneo y mejor documentado**. Si ese intercambio favorece al atacante o al defensor es todavía una pregunta abierta, y es de las pocas del área que merece la pena seguir de cerca.

Fuentes: Matt Hand, *Evading EDR* cap. 1 · [Elastic detection-rules](https://github.com/elastic/detection-rules) · [MITRE ATT&CK](https://attack.mitre.org) · [Microsoft Defender for Endpoint docs](https://learn.microsoft.com/en-us/defender-endpoint/) · [Microsoft — *Windows Endpoint Security Platform*](https://techcommunity.microsoft.com/blog/windows-itpro-blog/windows-endpoint-security-platform-general-availability/4475516) · [Elastic Security Labs — análisis de la plataforma](https://www.elastic.co/security-labs).
