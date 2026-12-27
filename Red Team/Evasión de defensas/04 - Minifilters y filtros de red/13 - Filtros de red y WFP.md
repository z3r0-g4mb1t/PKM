---
tags:
  - Evasion
  - Windows
  - EDR
  - Kernel
Descripción: "La Windows Filtering Platform como sensor de red del EDR: por qué sabe qué proceso abrió cada conexión, y cómo esa misma plataforma se usa para silenciar al agente"
Fecha de actualización: 2026-12-26
Nota previa: "[[12 - Minifilter drivers de filesystem]]"
Nota siguiente: "[[14 - Event Tracing for Windows]]"
Area: "[[Minifilters y red.base|Minifilters y red]]"
---

Un IDS de red ve paquetes; un **filtro de red de host** ve paquetes **con el proceso que los generó pegado al lado**. Esa es toda la diferencia, y es lo que hace del sensor de red del endpoint un problema distinto al [[00 - El perímetro moderno - firewall, NGFW, IDS-IPS, NDR y WAF|perímetro]]. El mecanismo se llama <mark style="background: #ADCCFFA6;">**Windows Filtering Platform** (WFP): un conjunto de APIs y servicios del kernel que permite a un driver inspeccionar, permitir, bloquear o modificar tráfico en varias capas de la pila de red, con **atribución a proceso**</mark>.

El propio Firewall de Windows es un cliente de WFP. Y también lo es el driver de red de cualquier EDR intermedio o superior.

# La arquitectura en cuatro piezas

| Pieza | Dónde vive | Qué hace |
| --- | --- | --- |
| **Filter engine** | Kernel | Evalúa el tráfico contra los filtros en cada capa |
| **Base Filtering Engine** (`BFE`, servicio `bfe`) | Userland | Guarda la configuración, arbitra qué puede añadir cada cliente |
| **Filtros** | Configuración | Condición + acción (`PERMIT`, `BLOCK`, `CALLOUT_*`), con peso y sub-capa |
| **Callout drivers** | Kernel | Drivers de terceros que reciben el tráfico para decidir o inspeccionar — **aquí entra el EDR** |

El tráfico atraviesa un conjunto de **capas** (*layers*), y la capa en la que un producto se engancha determina qué información recibe. Las dos familias que importan:

- **Capas ALE** (*Application Layer Enforcement*) — `FWPM_LAYER_ALE_AUTH_CONNECT_V4`, `FWPM_LAYER_ALE_AUTH_RECV_ACCEPT_V4`, `FWPM_LAYER_ALE_FLOW_ESTABLISHED_V4`. <mark style="background: #FFB86CA6;">Se evalúan una vez por **conexión**, no por paquete, y entregan el PID y la ruta del ejecutable que la originó</mark>. Es donde se engancha casi todo EDR: barato y con la atribución incluida.
- **Capas de flujo y *stream*** — `FWPM_LAYER_STREAM_V4`, `FWPM_LAYER_DATAGRAM_DATA_V4`. Dan el contenido reensamblado del flujo TCP. Son caras y raramente se usan de forma generalizada, pero son el enganche de la inspección TLS en el host.

```mermaid
flowchart LR
  APP["beacon.exe<br/>connect() TCP/443"] --> ALE["ALE_AUTH_CONNECT_V4<br/>PID + ruta + 5-tupla"]
  ALE --> CO["Callout del EDR<br/>permitir / bloquear / notificar"]
  CO --> FLOW["ALE_FLOW_ESTABLISHED<br/>flujo contabilizado"]
  FLOW --> NET[(Red)]
  CO -.->|telemetría| AG[Agente EDR]
  classDef edr fill:#FF5582A6,stroke:#333;
  class CO edr
```

# Qué le entrega al EDR, y qué no

Lo que ve es la **tupla más el contexto de proceso**: IP y puerto de origen y destino, protocolo, PID, ruta de la imagen, token de usuario, y en qué dirección se inició. Con eso se construyen las detecciones que más duelen:

- *Proceso no-navegador estableciendo HTTPS saliente* — la regla que paga el +100 de riesgo del ejemplo de [[03 - Tipos de bypass y la cadena de evasión|la cadena de evasión]].
- *Conexión a TCP/88 desde algo que no es `lsass.exe`* — la detección robusta de [[02 - Cómo se construye una detección|Kerberoasting de Elastic]], que se implementa exactamente aquí.
- *Memoria no respaldada por imagen originando una conexión* — correlación con el [[21 - Call-stack spoofing|call stack]].
- *Beaconing*: periodicidad y tamaño constante de los flujos, que se calcula sobre `ALE_FLOW_ESTABLISHED`.

<mark style="background: #ADCCFFA6;">Lo que **no** ve es el contenido cifrado</mark>. Sin inspección TLS en el host, el payload de tu C2 por 443 es opaco para WFP igual que para el perímetro. Por eso las detecciones de red de endpoint son casi todas **metadatos + atribución**, no contenido.

> [!info]+ Reconocer el sensor desde el host
> ```powershell
> netsh wfp show state file=wfp.xml     # volcado completo: capas, callouts, proveedores
> netsh wfp show filters file=f.xml     # filtros con proveedor, peso y acción
> ```
> El XML trae el `providerKey` y el `displayData` de cada filtro: ahí aparece literalmente el nombre del vendor. Es la contrapartida de `fltmc filters` del [[12 - Minifilter drivers de filesystem|minifilter]], y requiere elevación.

# Evasión: atacar la atribución, no el paquete

Las técnicas de deformación de paquete del [[04 - Fragmentación y evasión a nivel IP y TCP|perímetro]] no sirven aquí: WFP ve el tráfico **antes** de que se fragmente, en el lado del host. Lo que se ataca es la otra mitad del dato.

## 1 · Que el tráfico salga de un proceso creíble

Si la detección es *«proceso X no debería hablar por 443»*, la respuesta es que hable un proceso que sí debería:

- **Inyectar en un navegador o cliente ya conectado.** Caro en telemetría de memoria, barato en telemetría de red.
- **Delegar en un componente del sistema.** `BITS` (`BITSAdmin`/`Start-BitsTransfer`) hace la transferencia desde `svchost.exe` con una política de reintentos legítima; `certutil -urlcache`, `WinHTTP` vía COM, o el propio cliente de Windows Update generan tráfico con atribución impecable. Son LOLBins de red, y su coste es que la *lista* de LOLBins es corta y está vigilada.
- **Usar el proxy corporativo con las credenciales del usuario.** En un entorno con proxy obligatorio, salir por donde sale todo el mundo —con la configuración de WinINET del usuario— elimina la anomalía de destino. Es lo que hace el `set proxy` de un perfil de Beacon bien configurado.

## 2 · No generar tráfico saliente en absoluto

El pivote clásico: <mark style="background: #8000E1A6;">cambiar telemetría de red por telemetría de filesystem</mark>. Un beacon SMB que habla por un *named pipe* no produce ningún evento ALE en el host comprometido (el tráfico lo origina el host intermedio), pero sí produce EID 17/18 y eventos de `NPFS` en el [[12 - Minifilter drivers de filesystem|minifilter]]. No es gratis, es un intercambio — y en un entorno donde el egress está cerrado, es el único intercambio disponible. Mecánica en [[00 - Introducción al pivoting y los túneles|pivoting y túneles]].

## 3 · Esconder la resolución de nombres

La consulta DNS es el primer evento de cualquier conexión y la más barata de correlacionar. **DoH** (DNS over HTTPS) la convierte en un POST a un resolver público, lo que la saca del provider `Microsoft-Windows-DNS-Client`… y la mete en el radar de *«proceso que habla DoH con un resolver que no es el corporativo»*. En flotas donde Edge ya usa DoH, el ruido de fondo existe y la técnica funciona; donde no, cantas más que antes.

# El giro: WFP como arma contra el propio EDR

Aquí está la técnica que convierte este sensor en el más interesante del área, porque invierte el sentido del tiro. <mark style="background: #FF5582A6;">Un administrador puede añadir sus propios filtros WFP — y un filtro que bloquee el tráfico saliente del **agente del EDR** corta el canal agente→backend</mark>. El producto sigue instalado, sigue detectando, sigue generando alertas… y ninguna llega al SOC.

Es exactamente el `configuration bypass` de [[03 - Tipos de bypass y la cadena de evasión|la taxonomía de Johnson]], aplicado al canal de transporte en vez de al sensor. La herramienta de referencia es **`EDRSilencer`**, que enumera los binarios conocidos de los agentes y añade un filtro `BLOCK` por cada uno con `FwpmFilterAdd0`:

```c
// Esquema de lo que hace: un filtro BLOCK en la capa ALE_AUTH_CONNECT,
// condicionado al App ID (ruta NT del ejecutable del agente)
FWPM_FILTER0 filter = {0};
filter.layerKey        = FWPM_LAYER_ALE_AUTH_CONNECT_V4;
filter.action.type     = FWP_ACTION_BLOCK;
filter.weight.type     = FWP_UINT8;  filter.weight.uint8 = 0xF;   // peso alto
filter.displayData.name = L"Custom Outbound Filter";
// condición: FWPM_CONDITION_ALE_APP_ID == \device\harddiskvolume3\...\MsSense.exe
FwpmFilterAdd0(hEngine, &filter, NULL, NULL);
```

> [!danger]+ Esto es ruidoso y está cazado desde 2024
> No lo uses creyendo que es silencioso. Tres razones:
> 1. **La huella es literal.** El `displayData.name` por defecto de `EDRSilencer` es `"Custom Outbound Filter"`, y hay reglas públicas de **Sigma** y **Splunk** que casan por ese nombre exacto en los eventos de seguridad **5447** (*filtro cambiado en caliente*) y **5441** (*filtro presente al arrancar el Base Filtering Engine*). Renombrarlo es una línea de código y aun así queda el patrón.
> 2. **El silencio es en sí mismo la alerta.** Un SOC maduro monitoriza *silent devices*: un endpoint que sigue autenticándose en el dominio pero dejó de enviar telemetría es una alerta de mayor severidad que la que intentabas evitar. Y algunas piezas de telemetría salen **antes** de que el filtro aplique.
> 3. **Requiere administrador** y la auditoría que lo registra (`Audit Filtering Platform Policy Change`) está **desactivada por defecto** — lo que significa que en un cliente con el hardening bien hecho estás grabado, y en uno sin él tu informe tiene un hallazgo que entregar.
>
> <mark style="background: #FFB8EBA6;">Si la persistencia del filtro sobrevive al reinicio es un punto en disputa entre las fuentes públicas</mark>: hay write-ups que afirman que persiste y otros que las reglas se eliminan al reiniciar. Verifícalo en lab contra la build concreta antes de depender de ello en una operación.
>
> Fuentes: [Splunk — *Windows EDRSilencer Custom Outbound Filter Added*](https://research.splunk.com/endpoint/67fea630-445d-4c70-a7d0-584fddb93b86/) · [SigmaHQ — *HackTool - EDRSilencer Execution*](https://detection.fyi/sigmahq/sigma/windows/builtin/security/win_security_hktl_edr_silencer/) · [SnapAttack — *Blinded by Silence*](https://blog.snapattack.com/blinded-by-silence-61fea220fe64).

# Cómo te cazan

| Fuente | Evento | Qué revela |
| --- | --- | --- |
| `Sysmon` | **EID 3** (*NetworkConnect*) | Conexión con proceso, usuario, 5-tupla y nombre resuelto |
| `Sysmon` | **EID 22** (*DnsQuery*) | Consultas DNS por proceso |
| Seguridad de Windows | **5156 / 5157** | Conexión permitida / bloqueada por WFP (volumen enorme, rara vez activo) |
| Seguridad de Windows | **5441 / 5447** | Filtro WFP presente al arranque / cambiado en caliente |
| ETW | `Microsoft-Windows-TCPIP`, `…-DNS-Client`, `…-WinINet` | Redundancia sin driver ([[14 - Event Tracing for Windows\|nota 14]]) |

> [!important]+ Regla operativa
> Contra el sensor de red del endpoint no ganas deformando el paquete: ganas **cambiando quién lo manda y a dónde**. Proceso creíble, destino con reputación, periodicidad con jitter y, si hace falta, mover la conversación a un canal que este sensor no cubre. Atacar la plataforma (WFP silencing) funciona, pero te mete en la categoría de *tampering* — ruidosa, de administrador, y con reglas públicas esperándote.

Fuentes: Matt Hand, *Evading EDR* cap. 6 · [Microsoft — *Windows Filtering Platform architecture*](https://learn.microsoft.com/en-us/windows/win32/fwp/windows-filtering-platform-start-page) · [Microsoft — *Filtering layer identifiers*](https://learn.microsoft.com/en-us/windows/win32/fwp/management-filtering-layer-identifiers-) · [Microsoft — `FwpmFilterAdd0`](https://learn.microsoft.com/en-us/windows/win32/api/fwpmu/nf-fwpmu-fwpmfilteradd0) · [netero1010/EDRSilencer](https://github.com/netero1010/EDRSilencer) · [Splunk Security Content](https://research.splunk.com/endpoint/67fea630-445d-4c70-a7d0-584fddb93b86/) · [Sysmon — Event IDs 3 y 22](https://learn.microsoft.com/en-us/sysinternals/downloads/sysmon).
