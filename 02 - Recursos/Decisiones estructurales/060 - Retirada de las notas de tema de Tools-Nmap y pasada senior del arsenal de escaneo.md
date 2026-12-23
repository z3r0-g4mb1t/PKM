---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-22
Estado: Aceptada
---
## Contexto

El ADR 058 creó `Red Team/Pentesting/01 - Descubrimiento y escaneo de red/` como sub-tema *tool-agnostic* con 13 notas. Dos de ellas —`11 - Detección y evasión del escaneo` y `12 - Arsenal de descubrimiento y escaneo`— resultaron duplicar punto por punto a dos notas que el ADR 022 había añadido a `02 - Recursos/🛠️ Tools/01 - Recon y escaneo/Nmap/`: `08 - Detección de escaneos y evasión moderna` y `09 - Arsenal de herramientas de escaneo`. Mismo enfoque, misma estructura (cinco puntos de evasión numerados en una, fases de herramienta en la otra).

El duplicado lo introdujo la ampliación de diciembre, no el ADR 022: en 2026-08 esas dos notas eran el único sitio del vault donde vivía ese contenido.

## Decisión

**1 · Retirar `Tools/Nmap/08` y `Tools/Nmap/09`.** Son contenido de *tema*, no de herramienta: "cómo se detecta un escaneo" y "qué herramienta usar en cada fase" no son propiedades de Nmap. La regla del vault («las herramientas siempre a `Tools/<función>/<Herramienta>/`») implica la recíproca: en la carpeta de una herramienta solo va contenido de esa herramienta. Antes de borrarlas se fundió en las notas `11` y `12` del sub-tema todo lo que aportaban y no estaba: la distinción entre los hallazgos `Recon:EC2/Portscan` y `Recon:EC2/PortProbeUnprotectedPort` de GuardDuty, VPC Traffic Mirroring, el encuadre de detección por comportamiento (Darktrace/Vectra), la OPSEC de infraestructura sacrificable, y en el arsenal `uncover`, `nmap-parse-output`, `db_import` y la matriz de precisión frente a pérdida de paquetes. La cadena de Nmap queda en `00`-`07` y los 43 enlaces entrantes se redirigieron a `11` y `12`.

**2 · Pasada senior sobre el arsenal de escaneo.** Las 8 notas de Nmap se reescribieron o ampliaron contra la documentación primaria del proyecto. Las otras 7 herramientas (Masscan, ZMap, RustScan, sx, Smap, Firewalk, ProjectDiscovery) tenían ya la estructura correcta —mecanismo, uso, rendimiento, pipeline, evasión, detección, regla operativa—, así que **no se reescribieron, pero sí se re-verificaron sus 33 notas una por una contra fuente primaria** (`--help`, README del tag publicado, código fuente y API de GitHub). Esa re-verificación no fue cosmética: destapó diez erratas de contenido y una decena de capacidades que las notas no mencionaban, todas corregidas (ver Consecuencias).

## Alternativas descartadas

- **Reenfocar `Nmap/08` y `09` a contenido solo-Nmap** (telemetría concreta de nmap en `08`, integración de nmap con otras herramientas en `09`) — habría conservado dos notas con poco que decir una vez quitado lo transversal, y dejaba el Level 2 de Nmap con dos notas de relleno.
- **Dejar el solape** — las dos notas de Nmap eran más antiguas y menos completas; el lector que llegara a ellas se habría llevado la versión peor sin saberlo.
- **Reescribir de cero las 33 notas de las otras herramientas** — su estructura ya cubría los tres ejes; reescribirlas habría sido *churn*. Lo que necesitaban era re-verificación claim por claim, y ahí aparecieron las erratas reales. La lección es que **la métrica equivocada era la densidad y la correcta la caducidad**: una nota de herramienta bien estructurada envejece por dentro —una opción nueva, un default que cambia, un repositorio que se para— sin que su forma lo delate.

## Consecuencias

- `Tools/Nmap/` pasa de 10 a **8 notas**, todas con fuentes primarias citadas por-claim y fecha de consulta.
- **ADR 022 queda parcialmente superado** y lleva un callout que lo dice; el resto de aquella decisión sigue vigente.
- **Tres erratas de versión corregidas** por la re-verificación contra la API de GitHub: Smap pasa de `v0.2.0-rc` (abril 2026) a `v1.0.0-beta` (2026-08-15); el último commit de masscan en `master` pasa de «abril de 2026» a 2026-10-05; y Fireprox, que la nota daba como «último push en abril de 2023», lleva sin tocarse desde **2022-09-06** y no tiene ningún *release* publicado. La tabla de versiones de ProjectDiscovery se actualizó entera y ahora distingue las piezas vivas de `alterx` (sin release desde 2025-12) y `notify` (desde 2024-11).
- Las 6 herramientas que no enlazaban al sub-tema nuevo ya tienen enlace entrante, cerrando la integración que el ADR 058 dejó a medias.
- **Sobre la densidad de las otras 7 herramientas**: medidas en palabras de solo-teoría promedian 427–603 frente a las 1.052 de Nmap, lo que a primera vista parecía deuda. Revisadas una por una, **no lo es**: son notas deliberadamente densas en tablas, comandos y callouts —que por convención del vault no cuentan para la métrica— y ya explican el *porqué* y no solo el *qué* (masscan documenta sus SYN cookies con SipHash-2-4 y la permutación BlackRock2 citando el código fuente; httpx explica por qué el hash MMH3 del favicon permite encontrar el origen tras un CDN). La métrica de teoría es la equivocada para una nota de herramienta; el criterio correcto es si explica cómo sacarle partido real, y lo cumplen.
- **Pero la densidad no era el riesgo: lo era la caducidad.** La re-verificación posterior de esas 33 notas encontró **diez erratas de contenido**, todas corregidas y con la fuente primaria citada:

| Nota | Afirmaba | Es |
| - | - | - |
| `sx/00` | «no documenta soporte IPv6» | `master` trae `sx ndp`, `sx icmp discover` y dual-stack; solo falta en v0.6.0 |
| `RustScan/01` | `--top` = los 1.000 puertos más comunes | usa la lista `ports` del fichero de configuración, no una lista de frecuencia |
| `ZMap/02` | «los 31 módulos de protocolo» | 30 documentados en el README, **44** compilados en `modules/` |
| `Masscan/05` | ventana TCP 1024 en la firma del paquete | **1025** (`\x04\x01`); el comentario del propio código fuente es el que falla |
| `PD/07` | 19 motores, con BinaryEdge, GreyNoise, ODIN, Onyphe y NerdyData | **15**, y esos cinco ya no están; `scanmalware` es nuevo |
| `Firewalk/01` | hping recibió un push en julio de 2024 | último commit **2014-12-26**; el `pushed_at` de 2024 no trajo código |
| `PD/10` | título «Fireprox … desde 2023» | 2022, como ya decía su propio cuerpo |
| `RustScan/00` | Nmap se lanza con sus opciones por defecto | RustScan **añade siempre** `-Pn -vvv -p $PORTS` |
| `RustScan/00`, `/02` | único del arsenal que corre sin root | también `naabu -s connect` y Smap |
| `ZGrab2`, `RustScan` | «commits en julio de 2026» | 2026-12-21 y 2026-12-22 |

- **Capacidades que las notas no mencionaban**, añadidas con su ejemplo: sondas UDP y `-sV` nativo de naabu; `--proxy` SOCKS5, `--interval`, `--stop-after` y `--closed` de RustScan; `ndp`, `icmp discover` y `--exclude` de sx; `-ct` y `-ctl` de tlsx; `-e/-exclude` de httpx; `-mh` de dnsx; el *footgun* de `-r 0` y la diferencia `--probes`/`--retries` en ZMap; el choque de `--threads 1000` con el `ulimit` en ZDNS; y que masscan manda los reintentos **aunque ya haya recibido respuesta**.
- **Una errata más fuera del arsenal de escaneo**: `02 - Footprinting/22` daba `hashcat -m 23600` como el modo para VNC. El 23600 es *AxCrypt 2 AES-256* y hashcat **no tiene** modo VNC; lo correcto es descifrar la contraseña almacenada (clave DES fija) con `vncpwd`, o atacar el desafío/respuesta con `john --format=VNC`.
- **Higiene de formato**: 13 bloques de código sin etiqueta pasaron a `text`, y se normalizó la densidad de marcas —las cinco notas de Nmap ampliadas habían llegado a 18–32 marcas (la de evasión, 32), lo que anula el propósito de marcar; quedan en 13–15.
