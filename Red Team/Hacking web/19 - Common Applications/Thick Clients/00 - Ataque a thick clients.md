---
tags:
  - Web/Red-Team
  - Thick-Clients
  - Pentesting/Explotacion
  - Tipo/Introduccion
Descripción: "El cliente es código no confiable: flujo canónico para extraer secretos de un binario y el arsenal .NET y Java con su estado de mantenimiento verificado"
Fecha de actualización: 2026-12-14
Nota previa: "[[01 - Shellshock]]"
Nota siguiente: "[[01 - Vulnerabilidades web en thick clients]]"
Area: "[[Common Applications.base|Common Applications]]"
---

<mark style="background: #ADCCFFA6;">Las *thick client applications* se instalan localmente</mark> (Java, C++, .NET, Silverlight), típicas de entornos corporativos (ERPs, CRMs, gestión de inventario). Se consideran **menos seguras** que las web: procesan y almacenan datos en el cliente, que está en manos del atacante.

**Arquitectura**: *two-tier* (cliente ↔ BD directamente — menos seguro) vs *three-tier* (cliente ↔ servidor de aplicación ↔ BD, normalmente por HTTP/S — más seguro, el atacante no habla directo con la BD).

# Vulnerabilidades típicas

Las web puras (XSS, CSRF) no aplican, pero sí muchas otras: <mark style="background: #FF5582A6;">credenciales/datos sensibles *hardcodeados*</mark>, **DLL hijacking**, *buffer overflow*, [[00 - Introducción a SQL Injection|SQL injection]], *insecure storage*, mala gestión de sesión y de errores.

# Fases y herramientas

| Fase | Herramientas |
| - | - |
| **Info gathering** (framework, arquitectura) | CFF Explorer, Detect It Easy, Process Monitor, Strings |
| **Análisis estático** (decompilación) | dnSpy (.NET), JADX (Java), Ghidra, IDA, Radare2, de4dot |
| **Análisis dinámico** (runtime) | x64dbg, OllyDbg, Frida, ProcMon |
| **Red** (tráfico) | Wireshark, tcpdump, TCPView, Burp Suite |

# Workflow real: extraer credenciales hardcodeadas

Un ejecutable sospechoso (`Restart-OracleService.exe`, hallado en un share SMB `NETLOGON`) parece no hacer nada al ejecutarlo:

1. **ProcMon** revela que crea un fichero temporal en `...\AppData\Local\Temp` y lo **borra** de inmediato.
2. Para capturarlo: cambiar los permisos de la carpeta `Temp` para **impedir el borrado** (Properties → Security → Advanced → deseleccionar *Delete* / *Delete subfolders and files*) → re-ejecutar → aparece un `.bat` (nombre aleatorio).
3. El `.bat` reconstruye desde **base64** un `.exe` y también lo borra. Editar el `.bat` quitando los `del` → obtener el `restart-service.exe`.
4. El `.exe` está ofuscado. Con **x64dbg** → *Memory Map* → localizar la región `MAP` (bytes mágicos `MZ`) → *Dump Memory to File* → `strings` confirma que es un **.NET**.
5. <mark style="background: #8000E1A6;">**de4dot** desofusca → **dnSpy** muestra el código fuente</mark> → un `runas.exe` a medida con **credenciales hardcodeadas** para reiniciar el servicio Oracle.

> [!important]+ La lección
> El cliente es código no confiable: <mark style="background: #FFB86CA6;">todo secreto que viva en él (credenciales, tokens, connection strings) está comprometido</mark>. La combinación ProcMon (dinámico) + volcado de memoria + de4dot/dnSpy (estático) es el flujo canónico para .NET; para Java, JADX/JD-GUI; para nativos, Ghidra/IDA + Frida.

# El arsenal, actualizado y verificado

> [!warning]+ Herramientas abandonadas en la tabla clásica
> La lista de herramientas que circula en todo el material de formación arrastra dos proyectos muertos, y usarlos sin saberlo cuesta tiempo. <mark style="background: #FF5582A6;">Comprobado contra la API de GitHub el 2026-12-14</mark>:
>
> | Herramienta | Estado real |
> | - | - |
> | **dnSpy** (`dnSpy/dnSpy`) | <mark style="background: #FF5582A6;">**Archivado** el 2020-12-21</mark>. El original ya no se mantiene |
> | **dnSpyEx** (`dnSpyEx/dnSpy`) | **Activo**: último push 2026-12-12, v6.5.0 sobre .NET 8 y .NET Framework 4.8 |
> | **ILSpy** (`icsharpcode/ILSpy`) | **Activo**: último push 2026-12-14. La alternativa de referencia |
> | **de4dot** (`de4dot/de4dot`) | **Archivado**, último push 2020-08-29 |
> | **de4dot-cex** (`ViRb3/de4dot-cex`) | **Archivado**, último push 2020-03-09. Hay forks vivos, no oficiales |
> | **JD-GUI** (`java-decompiler/jd-gui`) | Sin archivar, pero **último push 2024-07-08**: prácticamente estancado |
> | **jadx** (`skylot/jadx`) | **Activo**: último push 2026-12-12 |
> | **Frida** (`frida/frida`) | **Activo**: último push 2026-12-12 |
>
> Lo práctico: <mark style="background: #8000E1A6;">**dnSpyEx** en lugar de dnSpy, **jadx** en lugar de JD-GUI</mark>, y para desofuscar .NET asumir que de4dot está congelado —sigue funcionando contra los ofuscadores de su época, que son los que aparecen en el material de laboratorio, pero no contra los actuales—.

## Qué usar en cada caso

| Objetivo | Herramienta | Por qué esa |
| - | - | - |
| Binario .NET | **dnSpyEx** | Decompila **y depura**: puntos de ruptura sobre el código decompilado, y edición de métodos en caliente |
| .NET, solo lectura | **ILSpy** | Mantenido por el equipo de SharpDevelop, decompilación más limpia, y hay extensión de VS Code |
| `.jar` / `.apk` | **jadx** | Decompilación a Java legible, interfaz y `jadx-cli` para automatizar |
| Nativo (C/C++, Delphi) | **Ghidra**, **IDA**, **Binary Ninja** | Ghidra es gratuita y su decompilador es competente |
| Comportamiento en ejecución | **Frida** | Enganchar funciones sin recompilar: el salto cualitativo sobre el análisis estático |
| Qué toca el proceso | **Process Monitor**, **Process Hacker** / **System Informer** | Ficheros, registro, red y procesos hijos |
| Depuración y volcado | **x64dbg** | Volcado de regiones de memoria, que es lo que resuelve el empaquetado |
| Identificar el empaquetador | **Detect It Easy** (DIE) | Más actual que PEiD, que lleva años sin mantenerse |

> [!important]+
> La capacidad que de verdad distingue a <mark style="background: #ADCCFFA6;">**dnSpyEx** es que es a la vez decompilador y depurador</mark>: se abre el ejecutable, se pone un punto de ruptura sobre la línea decompilada donde se construye la cadena de conexión, y se lee el valor ya resuelto en tiempo de ejecución. Eso evita tener que desofuscar nada y resuelve los casos en que la credencial se compone en memoria a partir de trozos, que es lo que hace cualquier ofuscador moderno.
>
> Es el mismo razonamiento que en [[03 - Live-debugging de aplicaciones Java|el live-debugging de aplicaciones Java]]: no reconstruir el valor leyendo código, sino detener el proceso en el punto donde el valor ya existe.
>
> Y con **Frida** el principio se extiende a los binarios nativos: un script de diez líneas que engancha la función de cifrado y vuelca su argumento resuelve en minutos lo que la ingeniería inversa estática tarda horas.

# Telemetría: qué ve la organización

Casi nada, y es lo que hace de esta superficie la menos arriesgada del tema. <mark style="background: #FFB8EBA6;">El análisis de un thick client ocurre **en la máquina del analista**</mark>: decompilar, depurar y volcar memoria no genera ni una petición hacia la infraestructura del cliente.

| Acción | Visibilidad para el defensor |
| - | - |
| Descargar el instalador o el `.jar` | Log del servidor de ficheros o del share SMB |
| Decompilar y analizar en local | **Ninguna** |
| Ejecutar el cliente modificado contra el servidor | <mark style="background: #FF5582A6;">Log del servidor: aquí sí empieza el rastro</mark> |
| Usar credenciales extraídas | Log de autenticación del sistema destino |

La frontera está en el paso 3: mientras el análisis sea local, no hay telemetría; en cuanto el cliente modificado habla con el servidor, el tráfico es indistinguible del legítimo —porque *es* el cliente legítimo— salvo por lo que haga.

> [!important]+ Para el informe
> 1. **No poner secretos en el cliente.** Es la única corrección real y hay que decirla sin matices: ofuscar no es proteger, solo encarece el análisis.
> 2. **Arquitectura de tres capas**: el cliente nunca habla directamente con la base de datos. Elimina la necesidad de que exista una cadena de conexión en el cliente.
> 3. **Validación en servidor de todo**, porque cualquier control del cliente es editable ([[01 - Vulnerabilidades web en thick clients|la nota siguiente]] lo demuestra).
> 4. **Firma de código y verificación en el servidor**, no solo en el cliente: una firma que solo valida el propio cliente se quita editando el manifiesto.
> 5. **Revisar qué binarios hay en los shares accesibles** (`NETLOGON`, `SYSVOL`, shares de despliegue): es de donde salen, y suelen ser legibles por cualquier usuario del dominio.

Muchos thick clients son, por dentro, clientes de una API web — y ahí aplican las vulnerabilidades web: [[01 - Vulnerabilidades web en thick clients]].

> [!info]+ Fuentes
> - Estado de los repositorios verificado contra la API de GitHub el 2026-12-14: [`dnSpy/dnSpy`](https://github.com/dnSpy/dnSpy) (archivado 2020-12-21), [`dnSpyEx/dnSpy`](https://github.com/dnSpyEx/dnSpy), [`icsharpcode/ILSpy`](https://github.com/icsharpcode/ILSpy), [`de4dot/de4dot`](https://github.com/de4dot/de4dot) (archivado), [`ViRb3/de4dot-cex`](https://github.com/ViRb3/de4dot-cex) (archivado), [`java-decompiler/jd-gui`](https://github.com/java-decompiler/jd-gui), [`skylot/jadx`](https://github.com/skylot/jadx) y [`frida/frida`](https://github.com/frida/frida).
> - [Frida — documentación](https://frida.re/docs/home/) · [Ghidra](https://ghidra-sre.org/) · [x64dbg](https://x64dbg.com/) · [Detect It Easy](https://github.com/horsicq/Detect-It-Easy) · [System Informer](https://systeminformer.sourceforge.io/), sucesor de Process Hacker.
> - [OWASP — Thick Client Security Testing](https://owasp.org/www-project-web-security-testing-guide/) y la [MASTG](https://mas.owasp.org/MASTG/) para el equivalente móvil.
> - Consultado 2026-12-14.
