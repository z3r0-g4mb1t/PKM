---
tags:
  - Evasion
  - Windows
  - EDR
  - Tipo/Deteccion
Descripción: "Cómo decide un scanner que tu binario es malicioso — hash, YARA, imphash, entropía y ML — y el procedimiento real para localizar y quitar la firma que te quema"
Fecha de actualización: 2026-12-26
Nota previa: "[[16 - EtwTi y Protected Processes]]"
Nota siguiente: "[[18 - AMSI - cómo funciona y cómo se evade]]"
Area: "[[Scanners AMSI y ELAM.base|Scanners, AMSI y ELAM]]"
---

El escáner estático es el sensor más antiguo y el que peor reputación tiene en los foros ofensivos («el AV no detecta nada»). Es un error de calibración: <mark style="background: #ADCCFFA6;">el escáner ya no decide por hash, decide por un **ensemble** de señales —patrones de bytes, estructura del PE, tabla de importaciones, entropía, metadatos de firma y clasificadores de ML— con una consulta a la nube encima</mark>. Y es el primer sensor que te encuentras: si no pasas de aquí, el resto del área es teoría.

Esta nota explica **cómo** decide y, sobre todo, cuál es el procedimiento concreto para averiguar qué de tu binario le molesta y quitárselo. Es trabajo de ingeniería, no de descargar un *crypter*.

# Cuándo escanea, exactamente

Saber el *cuándo* condiciona el diseño del loader más que el *cómo*:

| Momento | Disparador | Sensor que lo provoca |
| --- | --- | --- |
| **On-write** | Al cerrar el handle tras escribir un fichero | [[12 - Minifilter drivers de filesystem\|Minifilter]] (`IRP_MJ_CREATE`/`WRITE`) |
| **On-open / on-execute** | Al abrir o mapear la imagen | Minifilter + [[11 - Image-load y registro - KAPC injection\|image-load callback]] |
| **On-load de script** | Al evaluar contenido de script o un ensamblado en memoria | [[18 - AMSI - cómo funciona y cómo se evade\|AMSI]] |
| **En memoria** | Escaneo periódico o disparado de regiones del proceso | Escáner de memoria del agente → [[22 - Sleep obfuscation y escáneres de memoria\|nota 22]] |
| **On-demand / programado** | `MpCmdRun`, tarea programada, orden del SOC | Agente |

<mark style="background: #FFB86CA6;">El escaneo *on-write* es el que mata la mayoría de operaciones torpes</mark>: tu payload se detecta antes de ejecutarse, en el instante en que lo dejas caer en `%TEMP%`. Es también el que desaparece por completo si nunca tocas disco.

# Las seis señales de un escáner moderno

| Señal | Qué es | Coste de evadirla |
| --- | --- | --- |
| **Hash** (`SHA256`, `Authentihash`) | Identidad exacta del fichero | Trivial: un byte |
| **Patrón de bytes / YARA** | Secuencias concretas en offsets o en cualquier parte | Medio: hay que **encontrar** el patrón |
| **Imphash** | Hash de la tabla de importaciones (orden y nombres de las APIs) | Medio: *API hashing* y resolución dinámica |
| **Rich header / metadatos del linker** | Huella del toolchain que compiló el binario | Bajo-medio: cambiar compilador o limpiarlo |
| **Entropía** | Desorden de las secciones; un payload cifrado o empaquetado sube el valor | Medio: *encoding* de baja entropía |
| **Clasificador ML** | Modelo sobre cientos de características del PE | Alto: no sabes qué pesa |

Las dos primeras son **frágiles** en el sentido de [[02 - Cómo se construye una detección|la nota 02]]; las cuatro últimas son robustas y te obligan a cambiar cómo está construido el binario, no solo su contenido.

> [!warning]+ La trampa de la entropía, que casi todo el mundo se come
> La reacción intuitiva a «me detecta el payload» es cifrarlo o empaquetarlo. <mark style="background: #FF5582A6;">Un empaquetador sube la entropía de la sección a ~7,9 bits/byte, y «sección de alta entropía en un PE sin firmar» es, en sí misma, una característica de peso en cualquier clasificador</mark>. Has cambiado una firma concreta por una señal genérica y has empeorado tu posición. Si necesitas ocultar un blob, usa codificación de **baja** entropía (mapear a palabras de un diccionario, a texto base-N con distribución natural, a datos que parezcan un recurso legítimo: una imagen, un JSON de configuración) o guárdalo fuera del binario.

# Qué es realmente una regla YARA

Es el formato con el que se expresan las firmas de patrón, y leerlo bien te dice exactamente qué cambiar:

```yara
rule Generic_Cobalt_Beacon_Config
{
    meta:
        author = "ejemplo"
        description = "Bloque de configuración de Beacon en memoria"
    strings:
        $magic   = { 00 01 00 01 00 02 }               // cabecera del bloque de config
        $pipe    = "\\\\.\\pipe\\msagent_" ascii wide  // nombre de pipe por defecto
        $ua      = "Mozilla/5.0 (Windows NT 6.1" ascii // user-agent del perfil por defecto
    condition:
        uint16(0) == 0x5A4D and 2 of them
}
```

Tres lecciones operativas salen de leer esto:

1. **La condición importa tanto como los strings.** `2 of them` significa que quitar *uno* de los tres indicadores basta para no casar. No hace falta reescribir el binario.
2. **`ascii wide` cubre las dos codificaciones.** Pasar una cadena a UTF-16 no engaña a una regla bien escrita.
3. **Las firmas apuntan a lo que no cambias por pereza**: nombres de pipe por defecto, user-agents por defecto, GUIDs de proyecto, rutas de PDB. <mark style="background: #8000E1A6;">La mitad de las detecciones de tooling público se evitan configurando el perfil en lugar de tocar código</mark>.

# El procedimiento: localizar la firma por bisección

Esto es lo que separa el trabajo serio del ensayo y error. Defender expone un escáner de línea de comandos, y eso permite automatizar una **búsqueda binaria sobre el fichero**: se trunca el binario por la mitad, se escanea, y se repite sobre la mitad que siga dando positivo hasta aislar los bytes exactos que disparan.

```powershell
# El motor que usan las herramientas de bisección por debajo
& "$env:ProgramFiles\Windows Defender\MpCmdRun.exe" -Scan -ScanType 3 -File C:\ruta\payload.exe -DisableRemediation
```

| Herramienta | Qué hace | Nota de uso |
| --- | --- | --- |
| **`ThreatCheck`** (rasta-mouse) | Bisección contra Defender o AMSI; devuelve el offset y un *hexdump* del bloque que quema | El estándar de facto; `-f payload.exe -e Defender` o `-e AMSI` |
| **`DefenderCheck`** (matterpreter) | El original de la idea, solo Defender | Más simple, aún útil |
| **`GoCheck`** | Reimplementación en Go, con soporte de AMSI y de ficheros grandes | Más rápido en binarios pesados |
| **`AMSITrigger`** | Equivalente para scripts: localiza la línea exacta que AMSI marca | Imprescindible para PowerShell → [[18 - AMSI - cómo funciona y cómo se evade\|nota 18]] |

El flujo real es iterativo y conviene hacerlo bien:

1. Escanea el binario completo y confirma el positivo, **anotando el nombre de la detección**. Un nombre concreto (`Trojan:Win32/Rozena`) sugiere firma estática; un nombre genérico y con sufijo de aprendizaje automático sugiere clasificador — y contra un clasificador la bisección te dará resultados inconsistentes, porque no hay un bloque único que quitar.
2. Ejecuta la bisección y mira el bloque devuelto. Normalmente es una cadena legible, una tabla de importaciones reconocible o una secuencia de shellcode conocida.
3. **Arregla la causa, no el síntoma.** Si el bloque es la cadena `"GetProcAddress"`, la solución no es ofuscar esa cadena: es resolver las APIs por hash para que la cadena no exista. Si es un trozo de shellcode, es que estás usando un stager público sin tocar.
4. Repite. <mark style="background: #FFB8EBA6;">Siempre hay más de una firma</mark>: quitar la primera destapa la segunda.

> [!danger]+ No hagas esto contra la nube
> `MpCmdRun` con protección en la nube activa **envía muestras a Microsoft**. Si hacés bisección de tu loader real con *Cloud-delivered protection* y *Automatic sample submission* encendidos, estás subiendo veinte variantes de tu implante al mayor pipeline de clasificación del mundo, y a los pocos días se detecta en todas partes. <mark style="background: #FF5582A6;">Haz la bisección en una VM aislada, sin red, con `Set-MpPreference -DisableBlockAtFirstSeen $true -MAPSReporting 0 -SubmitSamplesConsent 2`, y con snapshots</mark>. Lo mismo vale, con más razón, para VirusTotal: subir ahí tu payload es publicarlo.

# Lo que ataca cada señal

- **Contra hash**: cualquier cambio. No merece atención.
- **Contra YARA/patrón**: bisección + eliminación del IOC de raíz. Cadenas fuera del binario (cifradas en tiempo de compilación y descifradas en *stack*), nombres por defecto cambiados, shellcode propio o fuertemente modificado.
- **Contra imphash**: **API hashing** — no importar nada y resolver `GetProcAddress` equivalentes recorriendo el `PEB`→`InLoadOrderModuleList` y comparando un hash del nombre de la función. Es lo que hace todo *loader* decente, y de paso elimina las cadenas de nombres de API.
- **Contra Rich header / PDB**: compilar con otro toolchain, eliminar el *Rich header*, y **nunca** dejar la ruta de PDB (`/DEBUG:NONE`, o limpiar la sección). Una ruta `C:\Users\<tu_nombre>\source\repos\implant\…` en un binario entregado a un cliente es una anécdota que se cuenta en conferencias.
- **Contra entropía**: *encoding* de baja entropía, o no llevar el payload dentro (descargarlo y mantenerlo solo en memoria).
- **Contra ML**: parecerse a software legítimo. Binario grande con funcionalidad real, secciones y recursos normales, versión e iconos, y —la palanca de verdad— **firma válida** ([[27 - Firma, reputación y Mark-of-the-Web|nota 27]]). La ofuscación agresiva empuja en la dirección contraria.

> [!info]+ Ofuscación en tiempo de compilación, bien entendida
> Las cadenas de herramientas basadas en LLVM (*Obfuscator-LLVM* y sus derivados, `Alcatraz`, los *passes* de `Polaris`) hacen aplanamiento de flujo de control, sustitución de instrucciones y cifrado de cadenas **en el compilador**, no sobre el binario terminado. Es muy superior a un *packer*, porque no añade una capa de desempaquetado reconocible ni dispara entropía. A cambio: binarios mucho más grandes y lentos, y el propio patrón de flujo aplanado es detectable si se abusa. Úsalo quirúrgicamente, sobre las funciones que importan.

# Lo que no resuelve esta nota

El escáner estático es la primera puerta, no la última. Aunque tu fichero pase limpio:

- El **escáner de memoria** mira el proceso vivo, donde el payload ya está descifrado → [[22 - Sleep obfuscation y escáneres de memoria|nota 22]].
- **AMSI** mira el contenido en el momento de evaluarlo, no en disco → [[18 - AMSI - cómo funciona y cómo se evade|nota 18]].
- Las **detecciones comportamentales** no miran tu binario en absoluto: miran lo que hace. Un loader indetectable que abre un handle a `lsass.exe` sigue disparando el [[10 - Object callbacks y robo de handles|object callback]].

<mark style="background: #8000E1A6;">Conseguir un «FUD» es el principio de la operación, no el final</mark>. Y tiene fecha de caducidad: la firma que hoy no existe se escribe en cuanto alguien recoja tu muestra.

Fuentes: Matt Hand, *Evading EDR* cap. 9 · [VirusTotal — *YARA documentation*](https://yara.readthedocs.io/) · [Microsoft — *Command line arguments for `MpCmdRun.exe`*](https://learn.microsoft.com/en-us/defender-endpoint/command-line-arguments-microsoft-defender-antivirus) · [Microsoft — *Cloud protection and sample submission*](https://learn.microsoft.com/en-us/defender-endpoint/cloud-protection-microsoft-antivirus-sample-submission) · [rasta-mouse/ThreatCheck](https://github.com/rasta-mouse/ThreatCheck) · [matterpreter/DefenderCheck](https://github.com/matterpreter/DefenderCheck) · [RythmStick/AMSITrigger](https://github.com/RythmStick/AMSITrigger) · [hasherezade/pe-sieve](https://github.com/hasherezade/pe-sieve).
