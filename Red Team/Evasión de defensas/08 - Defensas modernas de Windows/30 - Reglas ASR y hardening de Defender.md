---
tags:
  - Evasion
  - Windows
  - EDR
  - Tipo/Defensa
Descripción: "Las reglas que bloquean comportamientos antes de que haya nada que detectar, dónde están sus exclusiones y qué añade Exploit Protection con ACG, CIG y CET"
Fecha de actualización: 2026-12-26
Nota previa: "[[29 - Control de aplicaciones - WDAC, AppLocker y Smart App Control]]"
Nota siguiente: "[[31 - Credential Guard, VBS y HVCI]]"
Area: "[[Defensas modernas.base|Defensas modernas]]"
---

<mark style="background: #ADCCFFA6;">**ASR** (*Attack Surface Reduction*) es un conjunto de reglas del motor de Defender que **bloquean comportamientos concretos** en lugar de detectarlos</mark>. No son firmas ni telemetría: son prohibiciones. Y por eso cambian el cálculo de toda el área — contra una regla ASR en bloqueo, tu acción **no ocurre**, y da igual lo sigilosa que fuera.

Es el control de endpoint con mejor relación coste/beneficio que tiene un administrador de Windows, y la razón por la que el inventario de [[04 - Enumerar las defensas del objetivo|la nota 04]] empieza por aquí.

# Cómo se leen y qué significan los modos

Cada regla tiene un GUID y una acción:

```powershell
# Pareja ordenada: GUID -> acción
$p = Get-MpPreference
0..($p.AttackSurfaceReductionRules_Ids.Count-1) | ForEach-Object {
    [PSCustomObject]@{
        Rule   = $p.AttackSurfaceReductionRules_Ids[$_]
        Action = $p.AttackSurfaceReductionRules_Actions[$_]
    }
}
```

| Valor | Modo | Qué implica para ti |
| --- | --- | --- |
| `0` | Desactivada | Vía libre |
| `1` | **Bloquear** | La acción falla |
| `2` | Auditar | La acción ocurre y queda registrada |
| `6` | Advertir | El usuario puede permitirla |

<mark style="background: #FF5582A6;">La diferencia entre `1` y `2` es la diferencia entre «no puedo hacer esto» y «puedo hacerlo y lo saben»</mark>. Son situaciones operativas completamente distintas y conviene no confundirlas en el informe.

# Las reglas que más te afectan

De la lista completa (que está en la referencia de Microsoft y crece con cada release), estas son las que tocan directamente el tradecraft del área:

| Regla | Qué impide | Nota del área |
| --- | --- | --- |
| **Block credential stealing from the Windows local security authority subsystem** · `9e6c4e1f-7d60-472f-ba1a-a39ef669e4b2` | Acceso a la **memoria** de `lsass.exe` | [[10 - Object callbacks y robo de handles\|nota 10]] |
| **Block abuse of exploited vulnerable signed drivers** · `56a863a9-875e-4185-98a7-b882c64b5ce5` | **Escribir** en disco un driver vulnerable conocido | [[23 - BYOVD y kill del EDR\|nota 23]] |
| Block all Office applications from creating child processes | `WINWORD.EXE` → `powershell.exe` | Acceso inicial |
| Block Office applications from injecting code into other processes | Inyección desde Office | [[25 - Inyección moderna y EDR blinding\|nota 25]] |
| Block process creations originating from PSExec and WMI commands | Movimiento lateral clásico | AD |
| Block execution of potentially obfuscated scripts | Scripts ofuscados | [[18 - AMSI - cómo funciona y cómo se evade\|nota 18]] |
| Block persistence through WMI event subscription | Persistencia por WMI | Post-explotación |
| Block executable files from running unless they meet a prevalence, age, or trusted list criterion | Binarios **nuevos** y poco prevalentes | [[27 - Firma, reputación y Mark-of-the-Web\|nota 27]] |

> [!important]+ Dos matices que cambian el plan, y que casi nadie conoce
> 1. **La regla de LSASS bloquea el acceso a la memoria, no la ejecución.** No impide que tu herramienta corra: impide que lea `lsass.exe`. Y es **redundante** si ya está activa la protección LSA (`RunAsPPL`), lo que explica por qué en muchos entornos aparece desactivada sin que eso signifique que LSASS esté desprotegido — hay que mirar las dos cosas ([[31 - Credential Guard, VBS y HVCI|nota 31]]).
> 2. <mark style="background: #FFB86CA6;">**La regla de drivers vulnerables solo impide *escribirlos en disco*, no que carguen los que ya están**</mark>. Si el driver vulnerable ya existe en el host —porque viene con el software del fabricante, que es el caso de media flota corporativa— la regla no hace nada. Es el matiz que decide si [[23 - BYOVD y kill del EDR|BYOVD]] es viable en ese cliente.
>
> Fuente: [Microsoft — *Attack surface reduction rules reference*](https://learn.microsoft.com/en-us/defender-endpoint/attack-surface-reduction-rules-reference).

# La grieta: las exclusiones

Aquí está el bypass que más veces funciona, y es puro **bypass lógico** de [[03 - Tipos de bypass y la cadena de evasión|la nota 03]]: cada exclusión que un administrador añade para que deje de romperle una aplicación es una vía abierta.

```powershell
Get-MpPreference | Select-Object -ExpandProperty AttackSurfaceReductionOnlyExclusions
Get-MpPreference | Select-Object -ExpandProperty ExclusionPath, ExclusionProcess, ExclusionExtension
```

> [!danger]+ `AttackSurfaceReductionOnlyExclusions` es **global**
> No es por regla: <mark style="background: #FF5582A6;">las rutas de esa lista quedan excluidas de **todas** las reglas ASR del dispositivo</mark>. Las exclusiones por regla existen aparte y **solo algunas reglas las soportan** — la de drivers vulnerables sí, mientras que la de LSASS y la de PSExec/WMI tienen soporte limitado. Microsoft avisa explícitamente de que excluir ficheros o carpetas puede reducir gravemente la protección.
>
> Operativamente: una exclusión global de `D:\AppContable\` convierte ese directorio en una zona donde ninguna regla ASR aplica. Encontrarla cuesta una consulta y resuelve la mitad de los bloqueos.

Las otras vías, por orden de utilidad:

- **Reglas en auditoría.** Comprobar el modo antes de dar nada por imposible.
- **Anfitriones no cubiertos.** Las reglas de Office nombran aplicaciones concretas; un intérprete que no esté en la lista no está cubierto. Lo mismo con la regla de PSExec/WMI frente a otros mecanismos de ejecución remota (DCOM, Tareas Programadas, SCM).
- **Delegar la acción.** Si lo que se bloquea es *«Office crea un proceso hijo»*, que lo cree otro: la creación delegada por WMI o LRPC de [[08 - Command-line y PPID spoofing|la nota 08]] produce un padre distinto y la relación vigilada no existe.
- **Cambiar de objetivo.** Contra la regla de LSASS, la respuesta duradera no es evadirla sino no tocar LSASS: [[33 - DCSync|DCSync]], DPAPI, SAM.

# Exploit Protection: lo que rompe la inyección de verdad

Menos conocido que ASR y más relevante para el post-exploit. Es el sucesor de EMET, configurable por proceso o a nivel de sistema (`Get-ProcessMitigation -System`), y sus mitigaciones atacan directamente lo que hace tu loader:

| Mitigación | Qué hace | Qué te rompe |
| --- | --- | --- |
| **ACG** (*Arbitrary Code Guard*) | Impide asignar o modificar páginas ejecutables en el proceso | Mata la inyección de shellcode y el JIT propio |
| **CIG** (*Code Integrity Guard*) | Solo carga imágenes firmadas por Microsoft (o del Store) | Bloquea el sideloading de DLL propia; es el `blockdlls` desde el otro lado |
| **CFG** (*Control Flow Guard*) | Valida los destinos de llamadas indirectas | Rompe cadenas ROP y saltos a shellcode |
| **CET / Shadow Stacks** | Pila sombra en hardware: valida direcciones de retorno | <mark style="background: #8000E1A6;">Rompe el [[21 - Call-stack spoofing\|spoofing de pila]] basado en manipular direcciones de retorno</mark> |
| **Block low integrity images** | No carga imágenes de integridad baja | Bloquea cargas desde descargas |

> [!warning]+ CET y el spoofing de pila
> Es el punto donde el hardware entra en la ecuación. Con **shadow stacks** activas, el procesador mantiene una copia protegida de las direcciones de retorno y comprueba la coincidencia en cada `ret`. <mark style="background: #FF5582A6;">Cualquier técnica que escriba una dirección de retorno falsa en la pila provoca un fallo de control-flow, no un retorno</mark>. No todas las implementaciones de spoofing se rompen igual (las que usan `jmp` en lugar de manipular `ret` sobreviven mejor), pero la tendencia es clara y conviene medirlo en un host con CET activo antes de asumir que tu loader funciona.
>
> Lo mismo con **ACG**: Adam Chester documentó usarla como *mitigación ofensiva* para impedir hooks ([[11 - Image-load y registro - KAPC injection|nota 11]]), y el detalle es que rompe a la mayoría de agentes comerciales porque ellos también necesitan páginas `RWX`. Es un arma de doble filo literal.

# Cómo se reporta

ASR y Exploit Protection son, de todo el área, lo que más valor tiene en un informe, porque las recomendaciones son concretas y gratuitas para el cliente:

- Reglas en auditoría que deberían estar en bloqueo, con el número de equipos.
- Exclusiones globales de ASR y qué permiten exactamente.
- Mitigaciones de Exploit Protection no desplegadas en los procesos de alto riesgo (navegadores, Office, clientes de correo).
- Ausencia de CET/HVCI en hardware que lo soporta.

<mark style="background: #ADCCFFA6;">Cada línea de esa lista vale más que un *privilege escalation* más en el informe</mark>: es una mejora de postura que reduce clases enteras de ataque, no una vulnerabilidad puntual.

Fuentes: [Microsoft — *Attack surface reduction rules overview*](https://learn.microsoft.com/en-us/defender-endpoint/attack-surface-reduction-rules-overview) · [Microsoft — *Attack surface reduction rules reference*](https://learn.microsoft.com/en-us/defender-endpoint/attack-surface-reduction-rules-reference) · [Microsoft — *Customize attack surface reduction rules* (exclusiones)](https://learn.microsoft.com/en-us/defender-endpoint/attack-surface-reduction-rules-deployment-implement) · [Microsoft — *Exploit protection reference*](https://learn.microsoft.com/en-us/defender-endpoint/exploit-protection-reference) · [Microsoft — *Understanding Hardware-enforced Stack Protection* (CET)](https://techcommunity.microsoft.com/blog/windowsosplatform/understanding-hardware-enforced-stack-protection/1247815) · [Adam Chester — *Protecting Your Malware with blockdlls and ACG*](https://blog.xpnsec.com/protecting-your-malware/).
