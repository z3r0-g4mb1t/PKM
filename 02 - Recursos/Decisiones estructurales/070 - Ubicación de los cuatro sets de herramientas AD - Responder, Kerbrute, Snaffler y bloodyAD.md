---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-26
Estado: Aceptada
---

## Contexto

La revisión senior del área de Active Directory destapó que varias herramientas centrales del flujo de trabajo se nombraban en las notas sin tener set propio en `02 - Recursos/🛠️ Tools/`: Responder, Kerbrute, Snaffler y bloodyAD. La nota `67 - Arsenal de herramientas AD` las listaba como parte del set profesional, pero el lector no tenía dónde aprender a usarlas — justo el anti-patrón «para hacer X usa la herramienta Y» que motivó el encargo.

El problema no era solo que faltaran, sino **en qué categoría** ponerlas: las cuatro son herramientas de AD, y la regla del vault prohíbe ubicarlas bajo el área temática.

## Decisión

Cuatro sets nuevos, ubicados por **función**, no por área ni por sistema operativo:

| Herramienta | Categoría | Notas | Criterio |
| - | - | - | - |
| Responder | `04 - Red y MITM` | 3 | Es un envenenador de red; convive con Scapy y bettercap |
| Kerbrute | `05 - Credenciales` | 2 | Valida usuarios y rocía contraseñas: su salida es material de credencial |
| Snaffler | `05 - Credenciales` | 2 | Su propósito es cazar credenciales en *shares*, no enumerar la red |
| bloodyAD | `06 - Explotación` | 2 | Su mitad de escritura (`add`/`set`/`remove`) es el punto de la herramienta |

Cada set con su `.base` Level 2 y cadena Zettelkasten autocontenida (`prev` vacío en la primera, `next` vacío en la última), siguiendo el patrón de NetExec (ADR 066).

## Alternativas descartadas

- **Una carpeta `Tools/AD/`** — rompe la clasificación funcional del resto de `Tools/` y duplicaría la pregunta «¿y NetExec, que también es de AD?». La categoría responde *para qué sirve*, no *contra qué*.
- **Snaffler en `01 - Recon y escaneo`** — es lo que su mecánica sugiere (enumera equipos por LDAP y shares por SMB, y su propio README dice que «looks an awful lot like SharpHound»), pero lo que el operador busca al abrirla son credenciales. Gana el objetivo sobre el mecanismo.
- **bloodyAD en `01 - Recon y escaneo`** — su `get writable` es enumeración pura y de las mejores que hay, pero clasificarla ahí escondería que los otros tres verbos **modifican el directorio**, que es una operación de impacto y con requisitos de limpieza.
- **Kerbrute dentro del set de Rubeus o impacket** — son proyectos distintos, con binario, autor y ciclo de vida propios. Un set por proyecto.
- **Fundir Responder en una nota sola** — se descartó al ver que la configuración (`Responder.conf`) decide si el ataque captura o deja relayear, y que el fichero real no coincide con el ejemplo del README. Eso no cabe en una nota junto a los envenenadores.

## Consecuencias

- `Tools.base` los descubre solo (filtra cualquier `.base` bajo la carpeta); no hizo falta registrarlos.
- Enlaces entrantes añadidos desde `09`, `11`, `21`, `31`, `50` y `67` del área de AD: el set no sirve si no se llega a él desde donde se nombra la herramienta.
- `pkm-copilot/references/mapa-del-vault.md` actualizado con las tres categorías afectadas.
- Deuda que queda: los seis sets de AD preexistentes (PowerView, Mimikatz, Rubeus, Certipy, impacket) siguen con 2 notas y el mismo déficit de profundidad que tenían BloodHound y que estos cuatro ya no tienen.
