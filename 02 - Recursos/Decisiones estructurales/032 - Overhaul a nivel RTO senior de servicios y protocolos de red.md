---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-11-28
Estado: Aceptada
---

## Contexto

Revisión de las tres áreas de servicios/protocolos de red del vault con el objetivo de llevarlas a nivel **Red Team Operator senior**, no junior:

- `Red Team/Pentesting/01 - Footprinting/` (19 notas) y `Red Team/Pentesting/06 - Ataque a servicios comunes/` (12) — nivel medio sólido pero densidad baja (Footprinting 390-730 palabras), detección/evasión en modo "micro" y **modernización desigual**: `06/05 - Ataque a SMB (RCE)` usa `crackmapexec` en los 4 comandos mientras Footprinting ya migró a `nxc`; falta ángulo Kerberos/coerción/relay moderno y CVEs 2024-26.
- `Red Team/Hacking de protocolos/` (49 notas) — ya a nivel senior (ADR 019, revisión propia agosto 2026); necesita pasada de verificación de CVEs/versiones y huecos puntuales, no reescritura.
- Fundamentos en `Redes/Protocolos/` e `Ingenieria/Bases de Datos/` — varias notas son **traducciones crudas de HTB** (sintaxis `==…==` en vez de `<mark>`, cabeceras de tabla en inglés, sin callouts, sin FTPS/SFTP, fechas de 2024).

## Decisión

Overhaul profundo de las tres áreas:

1. **Expandir con sustancia senior**, no sólo payloads: tradecraft, OPSEC/telemetría a fondo (más allá del "micro"), vectores modernos (Kerberos, coerción, relay con la suite impacket actual) y CVEs 2024-26 con estado de explotación (KEV).
2. **Dividir en notas atómicas** sin atarse al límite ~1500 palabras (orientativo) cuando el servicio lo merezca — SMB, MSSQL, correo…
3. **Modernizar los fundamentos flojos** de `Redes/Protocolos` e `Ingenieria/BBDD` (convertir `==`→`<mark>`, callouts, bloques con lenguaje, distinciones que los juniors confunden como FTPS/SFTP/TFTP), no sólo cross-linkear.
4. **Ejecución vertical por servicio** (fundamento → enumeración → ataque) con checkpoints de git. `Hacking de protocolos` va como bloque propio al final (verificación + modernización + relleno de huecos).

## Alternativas descartadas

- **Pasada ligera sólo a Footprinting/Ataque**, dejando Protocolos y fundamentos intactos — el usuario quiere las tres a fondo, y los fundamentos flojos rompen la cadena de comprensión del "cómo funciona".
- **Notas *companion* de tradecraft** dejando las base intactas — fragmenta y deja la nota base en nivel junior; se prefiere reescribir y dividir limpio.
- **Mantener 1 nota por servicio, más densa** — topa la profundidad senior alcanzable por servicio.

## Consecuencias

- Muchas notas nuevas (splits) → cadenas Zettelkasten a recoser y `.base` Level 2 a crear/actualizar por sub-tema.
- Se refuerzan los cross-links Footprinting ↔ Ataque ↔ `Redes/Protocolos` ↔ `Ingenieria/BBDD`.
- Impacto en `CLAUDE.md`: actualizar los conteos de notas de las tablas de path (Footprinting #4, Attacking Common Services #11) y anotar la pasada de modernización al cerrar cada área.
- Trabajo multi-sesión, avanzado por checkpoints (un servicio / bloque por checkpoint).
- **Cierre de huecos de servicio (net-new, 2026-11-28)**: el área cubría hasta SQL; se añadieron tres notas de servicio en Footprinting para la familia "puerto abierto → compromiso" que faltaba — `17 - Data stores NoSQL y caché` (Redis/MongoDB/Elasticsearch/Memcached), `18 - Servicios de gestión y contenedores` (Docker API/Kubelet/K8s API/JMX-RMI/AJP-Ghostcat) y `19 - Acceso remoto misceláneo` (VNC/Telnet/X11). Como NFS/SNMP/IPMI, llevan enum+ataque+OPSEC inline (no están en el área de Ataque, sólo cross-link desde `06`). Para insertarlas antes de las transversales se **renumeró** Detección 17→20 y Arsenal 18→21 con `app.fileManager.renameFile` (Obsidian abierto), que reescribió los 35 wikilinks entrantes y la cadena `prev`/`next` sola; verificado 0 enlaces rotos.
- `Hacking de protocolos` (49 notas) se **verificó, no se reescribió**: ya estaba a nivel senior (ADR 019, auto-revisión agosto 2026). Muestreadas 7 notas en las 6 sub-carpetas + confirmado el CVE load-bearing (libssh2 `CVE-2026-55200`). Reescribir contenido ya excelente se descartó por bajo valor y riesgo de degradarlo.
