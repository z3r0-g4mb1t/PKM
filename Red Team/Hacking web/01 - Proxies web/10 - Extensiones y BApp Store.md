---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Proxies
Descripción: "Las extensiones que cambian el rendimiento real en 2026, con la configuración de las cuatro que nadie explica"
Fecha de actualización: 2026-12-21
Nota previa: "[[09 - Escáner de vulnerabilidades - Burp y ZAP Scanner]]"
Nota siguiente: "[[11 - OPSEC y evasión de detección]]"
Area: "[[Proxies web.base|Proxies web]]"
---
<mark style="background: #ADCCFFA6;">Lo que de verdad hace a Burp imbatible es su ecosistema de extensiones.</mark> El **BApp Store** (Burp) y el **Marketplace** (ZAP) añaden capacidades que el core no trae: descubrir parámetros ocultos, atacar tokens, automatizar IDOR, encontrar clases enteras de vulnerabilidades. Conocer las imprescindibles separa al que "usa Burp" del que lo exprime.

# BApp Store

`Extensions > BApp Store`, ordenable por `Popularity`. Instalas con un clic (algunas requieren `Jython`/`Jruby` o son Pro-only):

![BApp Store de Burp con extensiones ordenables por popularidad; Active Scan++ destacado.](Proxies-web/burp_bapp_store.png)

# Las extensiones que importan (bug bounty 2026)

| **Extensión**                                  | **Para qué**                                                                               | **Tema del PKM**                                                               |
| ---------------------------------------------- | ------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------ |
| *Param Miner*                                  | Descubre parámetros y cabeceras ocultos (cache poisoning, mass assignment)                 | [[09 - Bypass de autenticación - modificación de parámetros\|param tampering]] |
| *Turbo Intruder*                               | Fuzzing rapidísimo y scriptable; *single-packet attack* HTTP/2                             | [[02 - El single-packet attack (modernización 2023)\|race conditions]]         |
| *Autorize*                                     | Reenvía cada petición con sesión de menor privilegio → detecta IDOR/bypass automáticamente | [[13 - Herramientas para IDOR\|authz testing]]                                 |
| *JWT Editor*                                   | Editar, firmar y atacar JWT en Repeater/Intruder                                           | [[06 - Herramientas JWT y prevención\|JWT]]                                    |
| *Active Scan++*                                | Extiende el scanner con checks adicionales                                                 | [[09 - Escáner de vulnerabilidades - Burp y ZAP Scanner\|scanner]]             |
| *Backslash Powered Scanner*                    | Descubre clases de vulnerabilidad **desconocidas** por comportamiento                      | —                                                                              |
| *Collaborator Everywhere*                      | Inyecta payloads OOB en todo el tráfico (SSRF/blind)                                       | [[04 - Blind SSRF\|OOB]]                                                       |
| *Hackvertor*                                   | Transformaciones/encoding por etiquetas dentro de la petición                              | [[06 - Codificación y decodificación\|encoding]]                               |
| *Retire.js* · *Software Vulnerability Scanner* | Detecta librerías JS y componentes vulnerables                                             | —                                                                              |
| *InQL*                                         | Auditoría de GraphQL                                                                       | [[00 - Introducción a las API Attacks\|APIs]]                                  |

<mark style="background: #FF5582A6;">Una tabla de nombres no sirve de nada.</mark> La configuración real de las tres que más rendimiento dan —**Param Miner**, **Turbo Intruder** y **Autorize**, con comandos y qué significa cada opción— está desarrollada en [[09 - Arsenal para lógica de negocio|el arsenal de lógica de negocio]]. Aquí van las cuatro que nadie explica y que sí cambian cómo trabajas.

## Hackvertor: encoding dentro de la petición

El problema: pruebas un payload que necesita ir en base64, dentro de un JSON, dentro de un parámetro URL-encodeado. Cada vez que lo tocas, recodificas tres capas a mano.

Hackvertor lo resuelve con **etiquetas que Burp expande al enviar**. Escribes en la petición:

```text
<@base64>PAYLOAD_EN_CLARO<@/base64>
```

y lo que viaja es el base64. <mark style="background: #8000E1A6;">Editas el payload en claro y el encoding se recalcula solo</mark>, en Repeater y en Intruder. Soporta anidar, que es el caso real: `<@urlencode><@base64>payload<@/base64><@/urlencode>`.

Complementa, no sustituye, al [[06 - Codificación y decodificación|Decoder e Inspector]]: esos son para *leer* lo que ya tienes; Hackvertor es para *construir* lo que vas a mandar.

## JWT Editor: el flujo, no el botón

Instalarlo te da una pestaña en Repeater que parsea el token. Lo que hay que hacer con ella, en orden:

1. **Leer el `alg` y el `kid`.** Son el punto de entrada de casi todo ([[04 - Confusión de algoritmos JWT|confusión de algoritmos]]).
2. **Probar `alg: none`** con firma vacía. Si el servidor lo acepta, has terminado.
3. **Probar la confusión `RS256 → HS256`**, firmando con la clave pública del objetivo como secreto HMAC. La extensión permite cargar esa clave y usarla como secreto — justo el paso que a mano es tedioso.
4. **Atacar el `kid`**: [[05 - Más ataques JWT - jku, kid y x5c|inyección de ruta o de SQL]] en ese campo.
5. **Modificar el payload** (`sub`, `role`, `scope`) sin tocar la firma, por si no se verifica en absoluto.

Detalle operativo: mantiene un almacén de claves propio, así que la clave que saques de un `/.well-known/jwks.json` se carga una vez y se reutiliza en toda la sesión.

## Collaborator Everywhere: potente y peligroso

Inyecta payloads *out-of-band* en cabeceras de **todo** el tráfico que pasa por el proxy, y te avisa si alguno provoca una interacción. Es como se encuentran [[04 - Blind SSRF|SSRF ciegos]] que ninguna prueba dirigida habría tocado.

> [!danger]+ Léelo antes de activarlo
> <mark style="background: #FF5582A6;">Inyecta en todo lo que navegues, incluido lo que esté fuera de scope.</mark> En un programa de bug bounty eso es testing no autorizado contra terceros, y es motivo de expulsión. Antes de encenderlo: define el **scope de la suite** con precisión y limita la extensión a él. Y asume que deja rastro — un payload de Collaborator en un log es una firma inequívoca de que alguien está probando OOB ([[11 - OPSEC y evasión de detección|OPSEC]]).

## Backslash Powered Scanner: qué significa "clases desconocidas"

El scanner normal busca firmas de bugs conocidos: manda un payload de XSS y mira si vuelve reflejado. Backslash Powered hace otra cosa: <mark style="background: #ADCCFFA6;">manda entradas que **deberían** romper un parser y clasifica la respuesta según si el objetivo trató la entrada como dato o como código</mark>.

Si una barra invertida provoca un comportamiento distinto a dos barras invertidas, hay un *escape* interpretándose en algún sitio, aunque todavía no sepamos de qué tipo de inyección se trata. Reporta esos indicios como "interesantes", no como vulnerabilidades. <mark style="background: #FFB8EBA6;">Eso lo hace valioso y ruidoso a la vez</mark>: es la herramienta para encontrar inyecciones en formatos raros —plantillas propietarias, lenguajes de expresión, parsers hechos en casa— y hay que investigar cada hallazgo a mano. No esperes un veredicto.

> [!important]+ El orden de instalación importa
> Dos reglas prácticas. **Jython/JRuby primero**: muchas extensiones son Python 2 o Ruby y fallan al cargar si no has configurado el intérprete en `Settings → Extensions`, y el error no siempre lo dice con claridad. Y **no instales veinte de golpe**: cada extensión con un *handler* pasivo procesa todo el tráfico, y media docena vuelven a Burp notablemente lento en un objetivo grande. Carga lo que vas a usar en esta sesión y desactiva el resto.

> [!info]+ Bambdas y extensiones propias
> Para personalizar Burp sin escribir una extensión completa están las **Bambdas** —snippets de Java que filtran el historial, añaden columnas calculadas y definen Match & Replace dinámicos—, desarrolladas con ejemplos compilables en [[02 - Bambdas - filtrar y clasificar tráfico con código|su nota dedicada]]. Y cuando ninguna extensión pública sirve porque el objetivo firma cada petición, el camino es [[04 - Extensiones propias con la Montoya API|escribir una con la Montoya API]]. La BApp Store marca además las extensiones que consumen la **plataforma de IA** de Burp, y existe el **servidor MCP oficial** para pilotar Burp desde un agente (ver [[Burp Suite.base|ficha de Burp]]).

# ZAP Marketplace

`Manage Add-ons > Marketplace`. Add-ons en estado `Release` (estable) o `Beta/Alpha`. Útiles: el **Ajax Spider**, y wordlists como **FuzzDB** que enriquecen el [[08 - Fuzzing web - Burp Intruder y ZAP Fuzzer|fuzzer]] (`fuzzdb > attack > os-cmd-execution` para command injection). ZAP, al ser open-source, recibe muchas de las features que en Burp son de pago.

> [!info]+ Fuentes
> - [BApp Store](https://portswigger.net/bappstore) · [ZAP Marketplace](https://www.zaproxy.org/addons/) · [Bambdas](https://portswigger.net/burp/documentation/desktop/bambdas)
