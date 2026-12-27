---
tags:
  - Evasion
  - Windows
  - EDR
  - Tradecraft
Descripción: "La capa que decide si tu fichero llega siquiera a ejecutarse: reputación de SmartScreen, firma de código y los contenedores que rompen la marca de procedencia"
Fecha de actualización: 2026-12-26
Nota previa: "[[26 - Ejecución in-process de .NET y CLR]]"
Nota siguiente: "[[28 - Guardrails de ejecución y alcance del payload]]"
Area: "[[Tradecraft moderno.base|Tradecraft moderno]]"
---

Todo el área hasta aquí asume que tu código **llega a ejecutarse**. En acceso inicial esa suposición es falsa: <mark style="background: #ADCCFFA6;">entre el fichero descargado y su primera instrucción hay una capa de **procedencia y reputación** que no mira el contenido en absoluto</mark>, y que bloquea binarios perfectamente limpios por el simple hecho de ser nuevos, no firmados y venir de internet.

Es la capa que menos se estudia y la que más operaciones de *phishing* mata. Y tiene tres piezas: la marca de procedencia (MOTW), la firma de código, y la reputación acumulada.

# Mark-of-the-Web: qué es y quién lo respeta

<mark style="background: #ADCCFFA6;">MOTW es un **Alternate Data Stream** de NTFS llamado `Zone.Identifier` que las aplicaciones que descargan contenido escriben en el fichero para marcar de dónde viene</mark>:

```text
PS> Get-Content .\instalador.exe -Stream Zone.Identifier
[ZoneTransfer]
ZoneId=3
ReferrerUrl=https://ejemplo.invalido/descargas/
HostUrl=https://ejemplo.invalido/descargas/instalador.exe
```

`ZoneId=3` significa «internet». La marca no hace nada por sí sola: su valor está en **quién la lee**.

| Consumidor | Qué hace al ver `ZoneId=3` |
| --- | --- |
| **SmartScreen** | Evalúa reputación del fichero y del publicador; bloquea o avisa si es desconocido |
| **Office** | Abre el documento en **Vista Protegida** y, desde 2022, **bloquea las macros VBA por defecto** |
| **Windows Script Host** | Avisa o bloquea según política |
| **AMSI y antimalware** | Elevan el nivel de escrutinio del contenido |
| **Explorer** | Muestra «este fichero proviene de otro equipo» y la pestaña de desbloqueo |

> [!important]+ El cambio que redefinió el acceso inicial
> El bloqueo por defecto de **macros VBA en documentos con MOTW** (Microsoft, 2022) acabó con la vía de entrada dominante durante una década. La industria ofensiva se movió entonces a **contenedores** —ISO, IMG, VHD, archivos comprimidos— precisamente porque el contenido extraído de ellos no siempre heredaba la marca. <mark style="background: #FFB86CA6;">Toda la historia reciente del acceso inicial es la historia de romper la propagación de MOTW</mark>, y entenderla así es más útil que memorizar la técnica de moda.

# Los contenedores que rompen la propagación

El principio: <mark style="background: #8000E1A6;">MOTW es un ADS de NTFS, así que cualquier formato cuyo contenido no se extraiga *como fichero NTFS* desde una aplicación que propague la marca deja el contenido limpio</mark>.

| Contenedor | Estado |
| --- | --- |
| **ISO / IMG** | Al montarse, el volumen no llevaba ADS, así que el contenido salía sin marca. Fuentes ofensivas sitúan el parche de propagación en **noviembre de 2022**; no he localizado el advisory de Microsoft que lo confirme, así que <mark style="background: #FFB8EBA6;">verifícalo contra la build del objetivo antes de descartarlo</mark>, y ten en cuenta que en versiones antiguas de Windows sigue funcionando |
| **VHD / VHDX** | Las mismas fuentes reportan que **siguen sin propagar**. Mismo criterio: comprobar, no asumir |
| **7-Zip** | Histórico de fallos reales: **CVE-2025-0411** (el contenido extraído no heredaba la marca) se corrigió en la versión **24.09** (19 de noviembre de 2024), y existe el ajuste explícito *«Propagate Zone.Id stream»*. En 2026, **CVE-2026-58052** (ver abajo) |
| **LNK dentro de contenedor** | Un acceso directo no es ejecutable a ojos de muchos consumidores, y su destino se resuelve sin la marca |
| **Formatos antiguos** (CAB, algunos ZIP de terceros) | Depende por completo de la herramienta que extraiga |

> [!example]+ CVE-2026-58052: el bug más instructivo de esta familia
> Merece desglosarse porque es **exactamente** el patrón de diferencial de *parser* de [[09 - WAF por dentro - motores, reglas y anomaly scoring|la nota 09]], trasladado al sistema de ficheros.
>
> 7-Zip tiene una guarda que **descarta** cualquier ADS que venga **dentro** del archivo y se llame `Zone.Identifier`, para que un atacante no pueda inyectar su propio marcador. El fallo: <mark style="background: #FF5582A6;">la comprobación casa el nombre **exacto**, y un registro RAR5 llamado `:Zone.Identifier:$DATA` no casa</mark>. Pero NTFS **sí** lo resuelve al mismo *stream*, porque `$DATA` es el tipo de *stream* por defecto y forma parte de la sintaxis canónica de un ADS.
>
> Resultado: el archivo trae su propio `Zone.Identifier` con `ZoneId=0` (equipo local), 7-Zip lo escribe sin reconocerlo, y el fichero extraído sale **marcado como local** en lugar de como descargado. No es que la marca no se propague: es que la **sobrescribes** con la que tú eliges.
>
> | Dato | Valor |
> | --- | --- |
> | Mecanismo | Colisión de nombre de ADS vía la variante `:$DATA` en RAR5 |
> | Severidad | 4,8 (medio, CVSS 4.0, según VulnCheck) |
> | Versiones afectadas | <mark style="background: #FFB8EBA6;">**En disputa entre fuentes**: NVD y Debian citan «hasta 26.01» en unas entradas y «hasta 26.02» en otras; el CVE Record dice 26.01 y anteriores</mark> |
> | Corregido en | 26.03 según cve.day; el tracker de Debian marca 26.04 |
> | Explotación | Sin explotación conocida *in the wild*; PoC pública en GitHub |
>
> Dado el desacuerdo sobre el rango, la regla operativa es la de siempre en esta nota: **comprueba la versión concreta del objetivo**, no el rango publicado. Fuente primaria: [NVD — CVE-2026-58052](https://nvd.nist.gov/vuln/detail/CVE-2026-58052) y el [CVE Record](https://www.cve.org/CVERecord?id=CVE-2026-58052).

> [!warning]+ No te emociones: MOTW es una capa de tres
> Romper la propagación solo desactiva **esta** capa. El fichero resultante sigue pasando por el [[17 - Scanners de firmas y YARA|escáner estático]], por el [[12 - Minifilter drivers de filesystem|minifilter]] al escribirse y por toda la cadena de comportamiento. Y la propia técnica tiene firma: *«proceso de usuario monta una ISO»* y *«ejecutable lanzado desde una unidad montada recientemente»* son detecciones maduras en Defender y en Elastic. <mark style="background: #FF5582A6;">Has quitado una barrera de tres y has añadido un indicador nuevo</mark>.

# Firma de código: para qué sirve de verdad

Firmar no te hace invisible. Lo que hace es **cambiar de categoría**:

- Sube el nivel de confianza que el *image-load callback* reporta en `ImageSignatureLevel` ([[11 - Image-load y registro - KAPC injection|nota 11]]).
- Es una característica de peso en los clasificadores de ML del [[17 - Scanners de firmas y YARA|escáner]]: un binario firmado por un publicador conocido entra por un camino distinto.
- Es el requisito de entrada para acumular **reputación** en SmartScreen.
- Puede ser el requisito para ejecutar en absoluto bajo [[29 - Control de aplicaciones - WDAC, AppLocker y Smart App Control|control de aplicaciones]].

| Tipo de firma | Qué consigue | Qué cuesta |
| --- | --- | --- |
| **Autofirmada** | Pasa comprobaciones ingenuas de «¿está firmado?» | Nada; no suma reputación ni valida cadena |
| **OV** (*organization validated*) | Cadena válida; empieza a acumular reputación | Identidad legal verificable; <mark style="background: #FFB8EBA6;">desde mediados de 2023 los requisitos base del CA/Browser Forum obligan a custodiar la clave en **hardware** (HSM o token)</mark> |
| **EV** (*extended validation*) | Reputación inmediata en SmartScreen | Validación más estricta, clave en hardware, coste alto |
| **Robada / de empresa comprometida** | Firma legítima de un tercero real | Se revoca en días cuando se detecta, y deja un rastro de atribución impecable |
| **Attestation signing / Azure Trusted Signing** | Firma de Microsoft para drivers y binarios | Proceso con Microsoft; no disponible para un implante |

> [!danger]+ La parte legal, que aquí no es un detalle
> Usar un certificado robado, comprado en un mercado ilícito o suplantando a una organización real **no es evasión, es falsificación de identidad** y queda fuera de cualquier regla de enfrentamiento razonable. En un red team legítimo se firma con un certificado **propio y atribuible al equipo** (o no se firma), y si el objetivo del ejercicio es probar la resistencia a binarios firmados, se acuerda con el cliente. Ver [[01 - Reglas, legalidad y conducta]].

## El flanco técnico: Authenticode y el relleno

Existe una familia de fallos en la verificación de Authenticode por la que se puede **añadir datos** a un binario firmado sin invalidar la firma, aprovechando campos de relleno de la estructura de firma. El caso canónico es **CVE-2013-3900**: Microsoft publicó la corrección pero la dejó como **opt-in**, activable con un valor de registro (`EnableCertPaddingCheck`), porque aplicarla por defecto rompía software legítimo. Microsoft ha ido reeditando el advisory a lo largo de los años. <mark style="background: #FF5582A6;">Traducción operativa: en la gran mayoría de hosts, la comprobación estricta **no** está activa</mark>, y comprobar si lo está es una línea de tu inventario y un hallazgo de informe si no lo está.

# Reputación: la capa que no puedes falsear

Es el muro final y el menos negociable. SmartScreen evalúa el fichero y el publicador contra un servicio de reputación: <mark style="background: #ADCCFFA6;">un binario **nuevo** —hash nunca visto, publicador sin historial— se bloquea o se marca con una advertencia modal aunque sea completamente limpio</mark>. Es la razón por la que un loader «FUD» sigue fallando en un *phishing* real.

Formas de no chocar con ella, de mejor a peor:

1. **No entregar un ejecutable nuevo.** El acceso inicial moderno va por credenciales (phishing de OAuth, AiTM), por explotación de servicios expuestos, o por abuso de aplicaciones ya instaladas — no por «descarga y ejecuta este .exe».
2. **Living off the land.** Lo que ya está en el host tiene reputación por definición.
3. **Ejecutar sin fichero**: contenido que se interpreta en lugar de ejecutarse, siempre que haya un anfitrión disponible (y asumiendo el coste de [[18 - AMSI - cómo funciona y cómo se evade|AMSI]]).
4. **Acumular reputación de verdad**: un publicador real, con binarios firmados distribuidos durante meses. Es lo que hacen los actores con recursos y lo que no va a hacer un ejercicio de dos semanas.
5. **Certificado EV**, que otorga reputación inicial. Caro, atribuible y quemable una sola vez.

> [!info]+ Por qué esto está en el área de evasión
> Porque es el primer filtro y porque **no es un sensor**: no hay telemetría que silenciar, no hay hook que quitar, no hay proveedor ETW que parchear. <mark style="background: #8000E1A6;">La reputación es un bypass **perceptual imposible**: la única forma de evadirla es no presentarle nada que evaluar</mark>. Es, con diferencia, la defensa de endpoint con mejor relación coste/eficacia que existe hoy, y es la que explica por qué el acceso inicial se desplazó de los binarios a la identidad.

Fuentes: [Microsoft — *Mark of the Web and the Attachment Manager*](https://learn.microsoft.com/en-us/previous-versions/windows/internet-explorer/ie-developer/compatibility/ms537628(v=vs.85)) · [Microsoft — *Macros from the internet are blocked by default in Office*](https://learn.microsoft.com/en-us/deployoffice/security/internet-macros-blocked) · [Microsoft — *Microsoft Defender SmartScreen overview*](https://learn.microsoft.com/en-us/windows/security/operating-system-security/virus-and-threat-protection/microsoft-defender-smartscreen/) · [Microsoft — *Security advisory ADV / CVE-2013-3900, WinVerifyTrust signature validation*](https://msrc.microsoft.com/update-guide/vulnerability/CVE-2013-3900) · [CA/Browser Forum — *Baseline Requirements for Code-Signing Certificates*](https://cabforum.org/working-groups/code-signing/documents/) · [NVD — CVE-2025-0411 (7-Zip MOTW)](https://nvd.nist.gov/vuln/detail/CVE-2025-0411) · [7-Zip — historial de versiones](https://www.7-zip.org/history.txt) · [v4resk/red-book — *MOTW bypass*](https://github.com/v4resk/red-book/blob/main/redteam/evasion/motw-bypass.md).
