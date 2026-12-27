---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-26
Estado: Aceptada
---

## Contexto

El área `Red Team/Active Directory/` llevaba tres ADR de ampliación (028-031) y estaba **estructuralmente sana**: 79 notas, 16 Level-2, cadena 00→78 íntegra. El problema era de **profundidad**, y medible: 40 de las 79 notas por debajo de 800 palabras contando código y frontmatter, concentradas justo en los ataques núcleo (`DCSync` 428, `Golden ticket` 567, `Kerberoasting` 636, `Enumeración de ACLs` 295). Se repetía además el anti-patrón de "nombrar la herramienta sin enseñarla": la nota de arsenal lista ~40 herramientas sin un solo comando, y varias notas remiten a *queries* o utilidades que nunca muestran.

A eso se sumaban huecos factuales de 2026 que no estaban en ninguna de las 79 notas, y un solape no detectado con `Pentesting/10 - Escalada de privilegios Windows/01` (reescrita tres días antes en ADR 061), que cubre SID, anatomía de token y *access check* sin que ninguna de las dos notas enlazara a la otra.

## Decisión

Ampliación senior por bloques, **de fundamentos hacia arriba**, con cuatro criterios fijados en interrogatorio previo (`pkm-design-grilling`): (1) orden ascendente desde `00 - Fundamentos de AD`; (2) se permiten notas nuevas insertadas en su sitio temático, con renumerado; (3) `Tools/` entra en alcance, creando las que faltan y profundizando las seis existentes; (4) el eje de defensas va **inline** en cada nota de ataque, con los sub-temas 12 y 13 como referencia transversal.

**Bloque 1 ejecutado**: los fundamentos pasan de 4 notas a 6, y la cola del área se desplaza `+2` (las antiguas `04`-`78` son ahora `06`-`80`).

- `00 - El modelo de identidad de Windows y AD` — se le **quita** el solape de internos de token con `Pentesting/10/01` (ahora cross-linkeadas en ambos sentidos) y se profundiza en lo que solo existe con dominio: RID privilegiados ampliados (`516`, `525`, `526`/`527`), la trampa de leer `Authenticated Users` como "usuarios", y la familia de **identidades aseveradas** `S-1-18-x`.
- `01 - Descriptores de seguridad de objetos de AD` — **net-new**. ACE específicos de objeto y sus dos GUID, los cinco GUID de derechos extendidos que importan, **lectura de un descriptor en SDDL** (ausente en todo el vault para objetos de AD), orden canónico, herencia y el mecanismo `AdminSDHolder`/SDProp, hasta ahora repartido en migajas por las notas 15, 63 y 64.
- `02 - Dónde viven las credenciales` — añade **el directorio como almacén**: `msDS-ManagedPassword` de gMSA/dMSA, `msLAPS-Password`/`msLAPS-EncryptedPassword`, el historial de NTDS, y el matiz de que leerlos no toca el endpoint. Más el *salt* de las claves AES y lo que **no** se puede robar (WHfB/TPM).
- `03 - NTLM por dentro` — corrige un error, explica el *downgrade* real y añade la tríada firma SMB / firma LDAP / channel binding y los dos bypass de 2026.
- `04 - Kerberos por dentro` — pierde la sección del PAC y gana tiempos de vida, los dos requisitos que lo rompen (reloj y nombres) y el cambio de RC4 de 2026.
- `05 - El PAC por dentro` — **net-new**. Buffers y sus `ulType`, los cuatro checksums, el endurecimiento de KB5020805 y `PAC_REQUESTOR` como la pieza que mató a noPac.

## Alternativas descartadas

- **Expandir en sitio sin notas nuevas** — descartada: `00` habría pasado de 1237 a ~2200 palabras y `04` otro tanto, muy por encima del techo del vault. Partir era lo correcto; el coste fue el renumerado.
- **Append al final (patrón ADR 031)** — descartada: habría puesto los descriptores de seguridad y el PAC en los sub-temas 16-17, lejos de los fundamentos que explican. ADR 031 lo hizo así porque añadía **sub-temas** nuevos; aquí son piezas de un sub-tema existente.
- **Empezar por el núcleo de ataque** (credenciales/ACLs/ADCS, donde están las notas más delgadas) — descartada por el usuario a favor del orden pedagógico ascendente.
- **Fusionar `AD/00` con `Pentesting/10/01`** para resolver el solape — descartada: son altitudes distintas (local frente a directorio) y ambas son cabeza de su cadena. Se resuelve repartiendo alcance y cross-linkeando.

## Consecuencias

- **Renumerado +2 de 78 notas.** Ejecutado con `obsidian eval` + `app.fileManager.renameFile`. Dos gotchas nuevas, no documentadas antes: (1) el `eval` del CLI **se ejecuta dos veces por invocación**, así que una regla numérica (`n → n+2`) se aplica dos veces y desplaza de más — hay que usar un **mapa explícito nombre→nombre**, que es idempotente; (2) la primera pasada **se cortó a la mitad** (70 de 78) sin devolver error. Verificar siempre el estado en disco, nunca fiarse del valor de retorno.
- **`renameFile` no toca los wikilinks dentro de bloques de código** (ya anotado en ADR 030) — aparecieron 6 colgando en `Tools/` (PowerView, impacket, Mimikatz), en `Evasión de defensas` y dentro del propio área. Corregidos a mano.
- **Cadena verificada**: 81 notas, recorrido completo de `00` a `80` sin ciclos ni huérfanas, 0 enlaces rotos en el área y en `Pentesting/10`, todas con `Area`. `dev:errors` limpio.
- `Fundamentos AD.base` recoge las dos notas nuevas solo (filtro por `Area`), sin tocar nada.
- **Pendiente**: bloques 2 en adelante (enumeración y LDAP, credenciales, ACLs, delegación, ADCS, escalada, dominación) y el alcance de `Tools/`, con `NetExec` como hueco mayor — la propia nota de arsenal lo declara imprescindible y no tiene ninguna nota.
