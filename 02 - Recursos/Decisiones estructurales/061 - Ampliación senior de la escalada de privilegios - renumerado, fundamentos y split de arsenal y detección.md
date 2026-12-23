---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-23
Estado: Aceptada
---

## Contexto

`Pentesting/09 - Escalada de privilegios Linux` y `10 - Escalada de privilegios Windows` venían de la extracción de CPTS (julio 2026) con 25 y 26 notas. Medición: **28.500 palabras en 51 notas = 559 de media, incluyendo frontmatter, código y callouts** — unas 250-500 de teoría real por nota, frente al estándar del vault de 1000-1500. Era la única área que incumplía su propio listón de forma sistemática.

El problema no era la precisión (el contenido estaba razonablemente al día) sino la **densidad y la capa explicativa**: notas que nombran mecanismos sin explicarlos (`SeImpersonate` sin niveles de impersonación, `cap_setuid=ep` sin los cinco conjuntos, el orden de búsqueda de DLLs sin `KnownDLLs` ni `SetDefaultDllDirectories`), y notas de Arsenal y Detección que eran tablas de nombres con columna "para qué" — justo el antipatrón que el `CLAUDE.md` prohíbe en el eje 3.

## Decisión

Ampliación senior de las dos áreas, Linux primero y Windows después, con tres movimientos estructurales:

1. **Nota fundacional por SO**, insertada como `01`: `El modelo de privilegios de Linux` (UID real/efectivo/guardado/fs, transición en `execve`, modo de ejecución segura `AT_SECURE`, los cinco conjuntos de capabilities y su fórmula) y su equivalente Windows previsto. Convierte las notas de técnica en corolarios deducibles en vez de payloads memorizados.
2. **Notas nuevas para los huecos**: `14 - Abuso de systemd`, `16 - Namespaces, cgroups y primitivas de /proc`, `26 - SELinux y AppArmor como obstáculo`. En Windows: *token internals*, tareas programadas y COM hijacking, y CVEs recientes de Windows.
3. **Split de las dos notas-catálogo**: Detección → `27 - Telemetría y detección` + `28 - Reducción de huella y evasión`; Arsenal → `29 - enumeración y explotación local` + `30 - contenedores, Kubernetes y credenciales`.

Linux pasa de 25 a **31 notas**, con renumerado completo para que el orden de la cadena Zettelkasten siga reflejando las familias del índice.

Decisiones menores asociadas:

- `17 - Técnicas misceláneas` → `22 - Técnicas misceláneas en Linux`, porque el número 22 chocaba con la nota homónima de Windows y el vault no tiene **ningún** nombre de nota duplicado.
- Todo dato de herramienta (flags, leyendas de color, subcomandos) se cita de su README o man-page oficial con fecha de consulta; nada de salidas de consola inventadas.

## Alternativas descartadas

- **Solo profundizar las 51 notas existentes, sin notas nuevas ni splits.** Menos trabajo estructural, pero deja Arsenal y Detección como notas-mamut de 3000+ palabras, que es exactamente lo que el vault parte en notas atómicas. Descartada.
- **Añadir las notas nuevas al final de cada carpeta en vez de en su posición temática.** Evita renombrar 22 ficheros y reescribir ~150 wikilinks, pero rompe la correspondencia entre el orden de estudio de la cadena y las familias del índice, que es el valor del numerado. Descartada: las referencias externas eran solo 3 ficheros, así que el renumerado estaba contenido.
- **Fundamentos dentro de la nota `00`.** La `00` ya es índice + metodología a 1042 palabras; meterle el modelo de privilegios la habría llevado a 2500 y habría mezclado dos funciones distintas (mapa vs. mecanismo).
- **Nota única de "Defensas" por SO** en lugar de partir detección y evasión. Se descartó porque telemetría (qué emite cada técnica) y evasión (qué hacer al respecto) se consultan en momentos distintos del engagement y tienen lectores distintos: una mira al SOC, la otra al operador.

## Consecuencias

- Linux: 24 ficheros renombrados, ~150 wikilinks reescritos, cadena `prev`/`next` recosida y verificada sobre 31 notas (invariante `X.next=Y ⇒ Y.prev=X`). Sin enlaces internos rotos.
- Las carpetas **no estaban trackeadas en git** al empezar; se hizo copia de seguridad fuera del vault antes de renombrar. Conviene commitearlas.
- `mapeo-paths.md` actualizado con el recuento nuevo. `📋 Temario.md` referencia la carpeta, no notas sueltas, así que no requiere cambio.
- Erratas corregidas de paso: `wmic` dado por "deprecado pero presente" cuando Microsoft completó su **eliminación** en 2026 (7 notas de Windows afectadas); el payload de `cap_dac_override` que se copiaba desde una shell sin la capability y no podía funcionar; `lse.sh -l2` por `-l 2`; `auditctl -w` presentado como forma vigente cuando su propio manual lo marca deprecado.
- **Pendiente y flaggeado**: GTFOBins cambió de dominio (`gtfobins.github.io` → `gtfobins.org`, 301) y de taxonomía (ahora *función* × *contexto*, sin "función suid"). Corregido en las 9 notas de `09 - Escalada de privilegios Linux`; y también en las **9 notas de otras áreas** que la usaban (`05 - Shells y Payloads`, `06 - Command Injection`, `04 - Transferencia de archivos`, `12 - Ataque a redes empresariales`). Solo quedan dos apariciones del dominio antiguo en el vault, ambas intencionadas: este ADR y la explicación del 301 en la nota de arsenal.

## Estado final (2026-12-23)

Las dos áreas quedan ejecutadas y verificadas. **62 notas** en total (31 + 31), todas por encima del suelo de densidad del vault, cadena `prev`/`next` comprobada en ambas con la invariante `X.next=Y ⇒ Y.prev=X`, y cero wikilinks rotos dentro de las dos carpetas.

Mapeo de Windows (24 ficheros renombrados vía directorio de *staging*, porque el mapeo no era monótono y un `mv` directo habría pisado ficheros):

- Desplazamiento `+1` de `01`–`12` para hacer sitio al fundamento.
- `14 - Servicios vulnerables` → `16`, `13 - Kernel exploits` → `17`: intercambio deliberado, para que los fallos de código queden juntos y después de los de configuración.
- `24 - Detección y evasión` → `27 - Telemetría y detección en Windows`, con la mitad de evasión extraída a la nueva `28`.
- `25 - Arsenal de herramientas` → `29 - Arsenal - enumeración y análisis`, con credenciales y abuso de privilegios extraídos a la nueva `30`.
- `22 - Técnicas misceláneas` → `25 - Técnicas misceláneas en Windows`, para no colisionar con su homóloga de Linux.

**Dos problemas encontrados durante la ejecución y resueltos:**

1. El renumerado de Linux había dejado **14 wikilinks rotos en 8 ficheros de otras áreas** (`00 - Fases del Pentesting`, `02 - Footprinting`, `06 - Ataques a contraseñas`, `12 - Ataque a redes empresariales`, `Desarrollo ofensivo (GO)` y la propia carpeta de Windows). La verificación original se había hecho **dentro** del área, que es insuficiente: un renumerado exige comprobar el vault entero. Corregidos.
2. La nota nueva `14` de Windows (tareas programadas y autoruns) **duplicaba** contenido de `25 - Técnicas misceláneas`. Se reescribió la `25` para quedarse con `AlwaysInstallElevated`, el secuestro de sesión con `tscon`, la reparación de MSI y las instantáneas de volumen, delegando tareas y `Run` en la `14`.

**Integración de enlaces entrantes.** Las 15 notas net-new nacieron sin ninguna referencia desde fuera de su área, que es media integración. Se añadieron enlaces entrantes desde siete notas existentes (`08 - Post-explotación`, `18 - Servicios de gestión y contenedores`, `01 - Mapa de telemetría de Windows`, `12 - Credential hunting en Windows`, `09 - Prevención de Command Injection`, `44 - Movimiento lateral`, `45 - LAPS y DPAPI de dominio`), cada uno en el punto del texto donde la referencia aporta algo y no como lista al final.

**Decisión de alcance sobre la evasión de Windows.** La nueva `28` cubre AMSI y la ejecución en memoria **al nivel que necesita la escalada**, y delega el tratamiento profundo en el área `Evasión de defensas`. No se duplicó porque esa área ya tiene 22 notas escritas sobre *hooking*, *syscalls* y *callbacks* de kernel; sus secciones de AMSI y ETW siguen siendo carpetas vacías con notas fantasma deliberadas (proyecto en pausa), así que la `28` tiene que ser autosuficiente mientras tanto. Si ese proyecto se retoma, la `28` debe recortarse y apuntar allí.

**Lo que sigue pendiente, flaggeado:**

- Las dos carpetas de privesc **siguen sin trackear en git**. La copia de seguridad está en el scratchpad de sesión, que no es duradero.
- Ocho wikilinks rotos **preexistentes** en `01 - Mapa de telemetría de Windows`, hacia las notas fantasma del proyecto EDR. Son deliberados según `CLAUDE.md` y se dejan como están.
- `CVE-2026-41651` (PackageKit) no se pudo verificar contra fuente primaria y **no se incorporó** a la nota de CVEs de userland; solo entró `CVE-2026-13085`, confirmada contra Red Hat.

## Ronda de verificación final (2026-12-23)

Un repaso completo sobre las 62 notas ya escritas, contrastando contra fuente primaria las afirmaciones que aún se apoyaban en conocimiento propio. **Cinco correcciones reales**, todas en datos que yo mismo había redactado mal o incompletos, no en la fuente de HTB:

1. **SDDL de servicios.** Las notas presentaban `CC`=`SERVICE_QUERY_CONFIG`, `RP`=`SERVICE_START`, etc. como si Microsoft lo documentase así. No es cierto: la página oficial de *ACE Strings* clasifica esas nueve letras bajo *"Directory service object access rights"* y **no menciona los servicios en ningún punto**. El mapeo funciona porque los valores numéricos coinciden uno a uno (`ADS_RIGHT_DS_CREATE_CHILD` = `0x1` = `SERVICE_QUERY_CONFIG`, y así las nueve), cosa que se verificó contra `ADS_RIGHTS_ENUM` y *Service Security and Access Rights*. La nota 13 ahora explica el mecanismo en vez de dar la tabla como dogma, y añade el descriptor por defecto de un servicio para que el lector sepa con qué comparar.
2. **CVE-2026-46300 (*Fragnesia*) está en el catálogo KEV** desde el 2026-10-28, con un plazo de CISA de **tres días**. La nota 25 de Linux afirmaba que CVE-2026-31431 era «la única de la lista con explotación activa confirmada», lo cual era falso. Corregido con una columna KEV en la tabla maestra y las tres pertenencias verificadas una a una vía API del NVD.
3. **CVE-2026-31431 no es lo que decía el apodo.** El registro del NVD lo describe como una reversión en `algif_aead` (*"Revert to operating out-of-place"*), CWE-669/CWE-1288. El apodo *Copy Fail* y el rango «kernels desde 2017» venían de resúmenes de terceros y se han retirado.
4. **El «uso en ransomware» de CVE-2024-1086 no es verificable por la vía que usaba.** Ese dato vive en el campo `knownRansomwareCampaignUse` del JSON de KEV, que la API del NVD no expone. La afirmación se ha sustituido por lo comprobable (pertenencia a KEV desde 2024-05-30) con una nota explicando dónde está el dato que falta.
5. **COM hijacking tenía una precondición sin documentar.** Microsoft advierte que *"If an application is run with administrator rights and User Account Control is disabled, the COM runtime ignores per-user COM configuration"*. Es decir: con `EnableLUA=0` el vector de elevación **no funciona**, justo en la máquina que parecía más laxa. Añadido a la nota 14 con la comprobación.

Correcciones menores de la misma ronda: los niveles de integridad se presentaban como SID literales atribuidos a una página que solo publica **RID** — ahora se dan ambos con la derivación explicada; la consulta KQL de la nota 27 estaba etiquetada como `sql`; y la sección de *hardening* de la 27 recomendaba «subir el nivel de UAC», que contradice lo que la nota 12 explica sobre UAC y no cierra nada — reescrita como tabla de «qué cierra cada control y qué **no**».

**Huecos de contenido cerrados en la misma pasada**, todos del patrón «se nombra una herramienta sin explicar cómo sacarle partido», que era el encargo explícito: el flujo real de `pktmon` (filtros antes de arrancar, `--pkt-size 0` porque trunca a 128 bytes, y `etl2pcap` sin el cual el `.etl` no lo abre nada); la precondición de instantánea de volumen en HiveNightmare, que un usuario sin privilegios no puede crear; por qué el share SMB de DnsAdmins falla hoy (SMBv1 retirado, invitado deshabilitado desde 1709) y la alternativa de la ruta local; el método para juzgar un grupo **personalizado** que no sale en ninguna lista, con el filtro LDAP `1.2.840.113556.1.4.1941` para pertenencia anidada; y qué hacer **después** de un exploit de kernel (migrar de proceso antes de que muera, el token revertido, y cómo se gestiona un BSOD).

Estado al cierre: **62 notas, 84.756 palabras**, todas ≥1000, ambas cadenas verificadas, cero enlaces rotos en las dos áreas y cero en los siete ficheros tocados fuera de ellas. Los únicos enlaces rotos que quedan en el radio de trabajo son los ocho fantasmas deliberados del proyecto EDR en pausa, que se dejan como están.
