---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-26
Estado: Aceptada
---

## Contexto

Pasada final de revisión sobre las 81 notas del área de Active Directory y sus sets de herramientas, con dos objetivos: comprobar la **veracidad** de las afirmaciones cargadas (las que deciden si una técnica se intenta o se descarta) y cerrar lo que quedase incompleto.

El criterio de medida que se venía usando era erróneo: `wc -w` crudo cuenta callouts, tablas y bloques de código, que `pkm-note-format` excluye expresamente del cómputo de teoría. Con el criterio correcto, varias notas dadas por "sobredimensionadas" o "flojas" resultaron estar en rango.

## Decisión

**Medir la teoría excluyendo frontmatter, código, callouts y tablas**, y no actuar sobre el recuento crudo. Con ese criterio, `05 - El PAC por dentro` está en 901 palabras (no 1850) y **no se parte**.

**Corregir cuatro afirmaciones** que no resistían la verificación contra fuente primaria, en vez de dejarlas pasar:

| Afirmación | Qué pasaba | Resolución |
| - | - | - |
| «Repartir el spraying entre DC multiplica los intentos» | El contador es per-DC, pero el bloqueo se decide en el emulador de PDC, al que cada fallo se reenvía | Reescrita la nota `24` con el mecanismo citado de `[MS-ADTS] § 6.1.5.4` |
| «`CVE-2026-70229` funcionaba con channel binding exigido» | CBT solo existe en LDAPS; en 389 en claro no hay canal TLS que atar | Corregido en `49`, `23` y `19`; la `03` ya lo tenía bien |
| «MECM 2509 eliminó el modo HTTP-only» | No confirmable; lo documentado es la deprecación desde la **2103** y el plazo de oct-2022 | Degradada a lo verificable en `54`, retirada la fuente secundaria |
| «Rotar `krbtgt` dos veces» sin fuente | Microsoft **sí** lo documenta, en la guía de recuperación de bosque y por motivos de **replicación**, no de tickets forjados | Citada en `59`, con la ventana obligatoria de **10 horas** añadida a `60` y `71` |

**Aplicar los dos `Tipo/*` que faltaban** en el área: `Tipo/Playbook` en la nota `80` y `Tipo/Defensa` en la `65`. El área era la única del vault con nota de playbook y sin el tag.

## Alternativas descartadas

- **Partir `05 - El PAC por dentro`** siguiendo el recuento crudo — se descartó al medir bien: habría roto una nota coherente por un error de método.
- **Borrar la afirmación de MECM 2509 sin más** — peor que degradarla: la deprecación de HTTP-only es real y útil, lo que no se sostiene es la versión concreta. Se conserva lo verificable y se marca el hueco.
- **Repetir el mecanismo del `badPwdCount` en las cuatro notas que lo tocan** — se dejó la explicación completa en `24` y referencias cortas en el resto, para no tener cuatro copias que mantener.
- **Normalizar los `---` del cuerpo en las notas antiguas de `Tools/`** (SQLMap, Tcpdump, Wireshark) — fuera de scope del área AD; anotado en la deuda de `CLAUDE.md` para decidirlo aparte.
- **Reescribir el Temario** — se corrigieron solo cuatro rutas obsoletas (el área se renumeró y no se propagó), que son referencias dentro de ítems de checklist, no estructura.

## Consecuencias

- Reescrita `24 - Password Spraying` (1398 palabras) y ampliada `26` con los criterios de depuración y priorización de objetivos.
- Ampliado `30 - Primer de abuso de ACLs` con `AdminSDHolder`/SDProp y, sobre todo, con los **huérfanos de `adminCount`**: objetos con la ACL congelada donde un ACE persiste indefinidamente, que es un hallazgo tanto ofensivo como defensivo.
- Reparadas dos notas (`67`, `59`) que una sustitución con `perl` y delimitador `|` había corrompido, anteponiendo filas de tabla al frontmatter. <mark>Lección operativa: no usar `|` como delimitador de `perl -0777 -pi -e s|||` sobre contenido con tablas Markdown</mark>; usar `s{}{}`.
- Corregida en `CLAUDE.md` la entrada de deuda del C2: son **9** wikilinks fantasma, no 2, y su numeración revela un set de Sliver planificado a ~24 notas con 3 escritas.
- Queda como deuda explícita: el rango de versiones afectadas por `CVE-2026-70229` (las fuentes secundarias discrepan y no se consultó MSRC ni NVD) y la versión de MECM que retiró HTTP-only.

## Adenda (2026-12-26): deuda saldada

Las dos verificaciones que quedaron pendientes se resolvieron contra fuente autoritativa, y ambas corrigen lo que se había escrito:

**`CVE-2026-70229`** — del registro de NVD (origen: Microsoft como CNA). El rango que circula, «Server 2016-2025», **se queda corto**: están afectados también **2012 y 2012 R2**, con builds corregidos concretos por versión. Microsoft lo clasifica como `CWE-863` (*Incorrect Authorization*) y lo describe por impacto —«execute code over a network»—, no como bypass de firma; el mecanismo lo explica la investigación, no el aviso. El vector es `AV:N/AC:H/...`: la **complejidad alta** es un dato que ningún resumen menciona y que cambia la expectativa operativa. <mark>El número de KB (`KB5126646`) no se pudo confirmar</mark> y queda marcado como tal en las notas: MSRC no renderiza sin JavaScript, su API CVRF excede el límite de descarga y NVD no incluye referencias a KB. Se usan los **builds** como criterio, que sí son del registro.

**MECM / HTTP-only** — de la página oficial de funciones retiradas. No está «deprecado»: está en la tabla de **«Unsupported and removed features»**, anunciado en marzo de 2021 y con soporte retirado en «the first release after April 1, 2024». Microsoft **no da número de versión** (la redacción es por fecha, a diferencia de otras filas que sí lo dan), y la atribución a la **2509 es falsa** — esa versión existe pero sus notas no mencionan el cambio. Y lo que de verdad importaba: <mark>**la NAA no está deprecada ni retirada**</mark>, sigue documentada como vigente, con **seis casos** en los que es necesaria incluso con eHTTP y PKI, casi todos de despliegue de sistema operativo. La conclusión «la NAA está muerta» era doblemente errónea.

**Separadores `---` en el cuerpo** — **no era deuda, y el diagnóstico estaba mal planteado**. La ADR 037 solo decide el doble `---` pegado al frontmatter; no dice nada de las reglas horizontales del cuerpo, así que no había convención que incumplir. La medición real son **56 notas** en todo el vault, no cuatro, concentradas en `Ingenieria/` y `Desarrollo ofensivo (GO)`. Las cuatro de `Tools/` se normalizaron igualmente —sus diez separadores precedían todos a un encabezado, que ya cumple esa función— pero el cambio **no estaba mandatado** y queda registrado como tal, con copias de los originales por si se revierte. La decisión real pasa a la deuda de `CLAUDE.md`, ya planteada como los dos usos que son distintos: antes de encabezado (redundante) y antes de párrafo de cierre (útil). Eran cuatro notas, no cinco: los dos `---` de `SQLMap/01` están **dentro de un bloque de código** (son salida literal de la herramienta) y contarlos como delimitadores era un falso positivo del script de auditoría. Normalizadas las cuatro reales (`Tcpdump` ×2, `Wireshark` ×2): diez separadores decorativos retirados, todos los cuales precedían a un encabezado que ya cumplía esa función. Verificado con `diff` que no se tocó nada más y que los bloques de código siguen balanceados.

**Lección de método**: un recuento de delimitadores `---` que no excluya los bloques de código produce falsos positivos. Lo mismo que el recuento de palabras sin excluir callouts y tablas. <mark>Las dos métricas de auditoría del vault necesitan ser conscientes del contexto Markdown</mark>, o diagnostican problemas que no existen.

**Stub `IDS-IPS`** — cerrado escribiendo la nota en clave defensiva, con su `.base` Level 2 (la carpeta era la única de Blue Team sin uno, junto a `06 - Asegurar Windows`). El dato que decidió la opción: <mark>el stub **no estaba huérfano**</mark> — `Blue Team/01 - Análisis de red/Análisis del tráfico de red` lo enlazaba en vivo, así que retirarlo habría roto ese enlace. Para evitar duplicar, la nota **cede** la doctrina de colocación de sensores a `Blue Team/04/01`, que ya la cubre, y conserva solo lo propio del motor: cómo medir si el sensor ve lo que crees (SPAN saturado, reensamblado desbordado, `capture.kernel_drops`), el *tuning* como trabajo principal y el triaje de una alerta. Tres enlaces entrantes añadidos, incluido el de la nota ofensiva equivalente, que forma par con ella.
