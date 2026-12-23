---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-22
Estado: Aceptada
---

## Contexto

Pasada de mejora a nivel *Red Team Operator senior* sobre las cuatro zonas de `Red Team/Pentesting/` dedicadas al reconocimiento activo, el ataque a servicios y el pivoting. El diagnóstico inicial, con cifras medidas, fue que el contenido ya estaba por encima del nivel de HTB (tenía encuadre ATT&CK, callouts de errata y ejes de detección y arsenal) pero que **casi todas las notas estaban por debajo del suelo de densidad del propio vault** (~1000-1500 palabras de teoría), y que había huecos de cobertura concretos y verificables.

El [[058 - Descubrimiento y escaneo de red como sub-tema propio y renumerado de Pentesting|ADR 058]] cubrió la creación del sub-tema de descubrimiento y escaneo. Este ADR recoge las decisiones estructurales de las otras tres zonas.

## Decisión

**1 · Pivoting (`08 - Pivoting y túneles/`): expandir en el sitio y renumerar solo la cola.** 17 → 23 notas. Se midieron **36 enlaces entrantes externos** a la cadena `00`-`13`, así que no se tocó: se renumeró únicamente la cola (`14`→`20`, `15`→`21`, `16`→`22`) para abrir hueco al bloque net-new `14`-`19` (SSH avanzado, web shell, C2 moderno, cloud y entornos gestionados, encadenado de pivots, MTU y rendimiento).

**2 · Servicios comunes (`07 - Ataque a servicios comunes/`): reordenado temático completo.** 12 → 14 notas. Aquí los enlaces entrantes eran solo **12 ficheros** en total, así que salió rentable reordenar de verdad en lugar de dejar huecos: la nota de bases de datos SQL se partió en `07 - Ataque a MSSQL` y `08 - Ataque a MySQL y PostgreSQL`, y se insertó el hueco real detectado, `06 - Ataque a LDAP`.

**3 · Footprinting (`02 - Footprinting/`): inserción con renumerado de cola.** 22 → 23 notas. Con 20 y 23 ficheros apuntando a Detección y Arsenal respectivamente, se renumeraron solo esas dos (`20`→`21`, `21`→`22`) para insertar `20 - MSRPC y el endpoint mapper`, el único hueco de servicio que quedaba sin cubrir en todo el vault (cero menciones previas).

**4 · Los huecos de NFS, SNMP y NoSQL no se cubren en el área de ataque.** Se detectaron como ausentes del sub-tema de servicios, pero ya están cubiertos en Footprinting con enumeración y ataque inline desde el ADR 032. Se cross-linkean en lugar de duplicarse.

**5 · Corrección de la errata de `Descripción`** en las cuatro zonas: campos sin comillas (Footprinting `20`/`21`, Pivoting `16`), truncados con `…` por pasarse de 180 caracteres (5 notas de pivoting) y los que simplemente repetían la primera frase del cuerpo.

## Alternativas descartadas

- **Renumerar la cadena entera de pivoting (`00`-`22`)** para dejar el bloque senior en su lugar temático — descartada: 36 enlaces entrantes externos, y el beneficio era puramente estético.
- **Dejar huecos de numeración en servicios** (`06`-`08`, `10`-`11` vacíos) como se hizo en pivoting — descartada aquí porque el coste de enlaces era seis veces menor y el orden temático resultante (ficheros → directorio → bases de datos → acceso remoto → infraestructura) es claramente mejor.
- **Crear notas de ataque para NFS, SNMP, Redis y Elasticsearch** en el área de servicios — descartada: duplicaría el contenido de Footprinting `06`, `10` y `17`, que ya traen enumeración y ataque juntos por decisión del ADR 032.
- **Rellenar las notas operativas que quedan por debajo de 700 palabras** (Oracle TNS, IMAP-POP3, IPMI, SNMP) — descartada: son notas de procedimiento, densas en comandos verificados, y `CLAUDE.md` pide explícitamente menos extensión en las operativas. Rellenarlas sería añadir paja.

## Consecuencias

- **Enlaces**: los renombrados se propagaron con `sed` por todo el vault usando `@` como delimitador (nunca `|`, que destruye los wikilinks con alias). Verificado: **0 enlaces rotos** en las cuatro zonas; los `ROTO` que aparecen al auditar con un script ingenuo son falsos positivos por los pipes escapados (`\|`) dentro de tablas.
- **Cadenas Zettelkasten**: las cuatro recosidas y verificadas (una sola cabeza, una sola cola, bidireccionalidad completa).
- **Volumen**: pivoting 8.780 → 27.239 palabras, servicios 10.146 → 17.064, footprinting 14.017 → 18.475.
- **Erratas de contenido corregidas**: el `Solo TCP` de sshuttle (el método `tproxy` sí soporta UDP), el flujo pre-v0.6 de ligolo-ng (ahora v0.9.3 con `interface_create`), el nicho de `rpivot` (cubierto por `chisel --proxy` y `ligolo --socks`), y la atribución de `root_squash` al acceso anónimo en NFS, que es incorrecta.
- **ADR 032 y 058 siguen siendo válidos**; este los amplía, no los reemplaza. Las referencias a la numeración antigua dentro de ADR anteriores **no se han reescrito**, por ser registro histórico.
- `📋 Temario.md` y `references/mapeo-paths.md` actualizados en las tres filas afectadas.
