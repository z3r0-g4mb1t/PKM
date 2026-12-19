# PKM · Segundo cerebro de seguridad ofensiva

[![Notas: más de 2.000](https://img.shields.io/badge/notas-m%C3%A1s%20de%202.000-f38ba8)](#qué-hay-dentro)
[![Hecho con Obsidian](https://img.shields.io/badge/Obsidian-vault-7c3aed?logo=obsidian&logoColor=white)](https://obsidian.md)
[![Idioma: español](https://img.shields.io/badge/idioma-espa%C3%B1ol-fab387)](#cómo-se-lee-una-nota)
[![Licencia: CC BY-NC-SA 4.0](https://img.shields.io/badge/licencia-CC%20BY--NC--SA%204.0-89b4fa?logo=creativecommons&logoColor=white)](LICENSE)

**Más de 2.000 notas en español sobre cómo se ataca un sistema, por qué cae y qué rastro dejas al hacerlo.**

Es mi base de conocimiento de pentesting y bug bounty: hacking web, Active Directory, Wi-Fi, seguridad de IA, evasión, OSINT y desarrollo ofensivo. La escribo para tenerla abierta al lado durante una auditoría, no para aprobar un examen.

![Panel de entrada del vault, con el recuento de notas y las áreas principales](<03 - Archivos/Images/README/home.png>)

[Por qué existe](#por-qué-existe) · [Qué hay dentro](#qué-hay-dentro) · [Por dónde empezar](#por-dónde-empezar) · [Cómo se lee una nota](#cómo-se-lee-una-nota) · [Cómo se navega](#cómo-se-navega) · [Copiloto de auditoría](#el-vault-como-copiloto-de-auditoría) · [Instalación](#instalación) · [Cómo se mantiene](#cómo-se-mantiene) · [Licencia](#licencia-y-alcance)

## Por qué existe

Casi todos los apuntes de hacking se paran en el mismo sitio: el comando que funcionó en el laboratorio. Fuera de él hacen falta más respuestas, así que cada tema de este vault intenta cubrirlas todas:

| La pregunta | Dónde se responde |
| - | - |
| ¿Cómo funciona por debajo? | En los fundamentos, separados del ataque: [Redes](https://github.com/z3r0-g4mb1t/PKM/tree/main/Redes) e [Ingeniería](https://github.com/z3r0-g4mb1t/PKM/tree/main/Ingenieria) |
| ¿Cómo se explota hoy? | En las notas de técnica, que parten de un curso o un libro y se amplían con RFC, código fuente, CVE e investigación reciente |
| ¿Qué ve el defensor y cómo se evade? | En 113 notas de detección y evasión |
| ¿Con qué herramienta, y por qué esa? | En 107 notas de arsenal y las fichas de 66 herramientas |
| ¿Cómo se arregla? | En 66 notas de defensa, que es lo que acaba en el informe |

## Qué hay dentro

El grueso es Red Team, con 1.437 notas. Cifras a 19 de diciembre de 2026:

| Área | Notas | Qué cubre |
| - | -: | - |
| [Hacking web](https://github.com/z3r0-g4mb1t/PKM/tree/main/Red%20Team/Hacking%20web) | 579 | Del recon al encadenamiento: XSS, SQLi, SSRF, desync HTTP/1-2-3, deserialización, OAuth, GraphQL, whitebox y lógica de negocio |
| [Pentesting](https://github.com/z3r0-g4mb1t/PKM/tree/main/Red%20Team/Pentesting) | 197 | El engagement completo: contrato y alcance, footprinting, credenciales, pivoting, escalada en Linux y Windows, informe |
| [AI Hacking](https://github.com/z3r0-g4mb1t/PKM/tree/main/Red%20Team/AI%20Hacking) | 183 | Prompt injection, RAG, MCP, sistemas multiagente, navegadores agénticos, evasión de modelos y privacidad |
| [Hacking Wi-Fi](https://github.com/z3r0-g4mb1t/PKM/tree/main/Red%20Team/Hacking%20Wi-Fi) | 135 | De WPS y WEP a WPA3, KRACK, FragAttacks, Wi-Fi 7 y redes corporativas |
| [Desarrollo ofensivo en Go](https://github.com/z3r0-g4mb1t/PKM/tree/main/Red%20Team/Desarrollo%20ofensivo%20%28GO%29) | 94 | Herramientas propias: escáneres, C2, shellcode, PE, criptografía |
| [Active Directory](https://github.com/z3r0-g4mb1t/PKM/tree/main/Red%20Team/Active%20Directory) | 79 | Kerberos, ACL, ADCS, delegación, trusts, identidad híbrida con Entra ID y OPSEC |
| [OSINT](https://github.com/z3r0-g4mb1t/PKM/tree/main/Red%20Team/OSINT) | 58 | Personas, empresas, infraestructura, brechas, GEOINT y contra-OSINT |
| [Hacking de protocolos](https://github.com/z3r0-g4mb1t/PKM/tree/main/Red%20Team/Hacking%20de%20protocolos) | 49 | Análisis, reversing y fuzzing de protocolos de red |
| [Proyectos](https://github.com/z3r0-g4mb1t/PKM/tree/main/Red%20Team/Proyectos) | 31 | Diseños de herramientas en Go y Python que todavía no existen. Están en fase de idea |
| [Evasión](https://github.com/z3r0-g4mb1t/PKM/tree/main/Red%20Team/Evasi%C3%B3n%20de%20defensas), [C2](https://github.com/z3r0-g4mb1t/PKM/tree/main/Red%20Team/Command%20and%20Control%20%28C2%29) y [doctrina](https://github.com/z3r0-g4mb1t/PKM/tree/main/Red%20Team/Doctrina%20pentesting) | 32 | Perímetro, EDR, infraestructura de mando y mentalidad de operador |

Alrededor están el [arsenal de herramientas](https://github.com/z3r0-g4mb1t/PKM/tree/main/02%20-%20Recursos/%F0%9F%9B%A0%EF%B8%8F%20Tools) (211 notas, de Nmap y Burp a Sliver y Garak), [Ingeniería](https://github.com/z3r0-g4mb1t/PKM/tree/main/Ingenieria) (122), [Blue Team](https://github.com/z3r0-g4mb1t/PKM/tree/main/Blue%20Team) (39) y [Redes](https://github.com/z3r0-g4mb1t/PKM/tree/main/Redes) (28).

Nada de esto vive aislado. Así se ve el grafo de enlaces entre notas:

![Grafo de enlaces del vault coloreado por área](<03 - Archivos/Images/README/grafo.png>)

<sub>Rojo: web · Turquesa: Wi-Fi · Morado: IA · Naranja: Active Directory · Amarillo: pentesting · Rosa pálido: resto de Red Team · Verde: recursos y herramientas · Azul: Blue Team · Gris: ingeniería, redes y otros</sub>

## Por dónde empezar

Dos mil notas no se leen en orden. Elige la puerta que más te interese:

| Si te interesa… | Empieza por | Y sigue con |
| - | - | - |
| Ver el nivel en cinco minutos | [HTTP Request Smuggling](<Red Team/Hacking web/25 - HTTP/Attacks/06 - Introducción a HTTP Request Smuggling.md>) | [KRACK y la reinstalación de clave](<Red Team/Hacking Wi-Fi/10 - Ataques a nivel de trama/01 - KRACK y la reinstalación de clave.md>) |
| Bug bounty y web | [Playbook del recon web](<Red Team/Hacking web/02 - Reconocimiento Web/34 - Playbook y árbol de decisión del recon web.md>) | [Anatomía de una cadena de explotación](<Red Team/Hacking web/40 - Encadenamiento de exploits/00 - Anatomía de una cadena de explotación.md>) |
| Active Directory | [Playbook de un compromiso de AD](<Red Team/Active Directory/15 - Playbook/78 - Playbook de un compromiso de AD.md>) | [NTLM Relay](<Red Team/Active Directory/03 - Ataques de credenciales/21 - NTLM Relay.md>) |
| Atacar sistemas de IA | [Prompt injection y por qué no tiene parche](<Red Team/AI Hacking/01 - Prompt Injection/01 - Prompt injection y por qué no tiene parche.md>) | [Qué es MCP y por qué cambia la superficie de ataque](<Red Team/AI Hacking/05 - MCP y seguridad de agentes/00 - Qué es MCP y por qué cambia la superficie de ataque.md>) |
| Evasión y OPSEC | [Perfilar el perímetro antes de escanear](<Red Team/Evasión de defensas/00 - Evasión de perímetro de red/01 - Perfilar el perímetro antes de escanear.md>) | [Cómo te ve el defensor](<Red Team/Evasión de defensas/00 - Evasión de perímetro de red/08 - Cómo te ve el defensor.md>) |
| Defender | [Defensa en profundidad para sistemas de IA](<Blue Team/07 - Defensa de sistemas de IA/00 - Defensa en profundidad para sistemas de IA.md>) | [Telemetría del recon](<Red Team/Hacking web/02 - Reconocimiento Web/35 - Telemetría del recon - qué ve el defensor.md>) |
| Empezar desde cero | [Qué es un pentest](<Red Team/Pentesting/00 - Fases del Pentesting/00 - Qué es un pentest y tipos de evaluación.md>) | [El proceso, fases y estándares](<Red Team/Pentesting/00 - Fases del Pentesting/02 - El proceso de pentesting, fases y estándares.md>) |

## Cómo se lee una nota

Cada nota trata un solo concepto y todas tienen la misma forma. La cabecera dice qué resuelve, cuándo se revisó y qué va antes y después; el cuerpo mezcla explicación, comandos y diagramas.

| Cabecera | Cuerpo |
| - | - |
| ![Cabecera de una nota con etiquetas, descripción, fecha y enlaces a la nota previa y siguiente](<03 - Archivos/Images/README/nota-cabecera.png>) | ![Cuerpo de una nota con un diagrama y fragmentos resaltados en color](<03 - Archivos/Images/README/nota-cuerpo.png>) |

Los resaltados tienen un código fijo, así que puedes repasar una nota leyendo solo los colores:

| Color | Significa |
| - | - |
| 🟦 Azul | Definición: qué es esto |
| 🌸 Rosa | Matiz o condición que cambia el resultado |
| 🟧 Naranja | Impacto: qué consigue el atacante |
| 🟪 Morado | Consecuencia: qué implica lo anterior |
| 🟥 Coral | Hallazgo accionable o punto crítico |

El texto está en español y los términos de la industria se quedan en inglés (`wordlist`, `false positive`, `web shell`), igual que en un informe real.

## Cómo se navega

**Desde la Home.** Al abrir el vault aparece un panel con las áreas, el progreso por certificación, el plan de estudio y un buscador que filtra por nombre y descripción de la nota. Debajo están los cuatro ejes que cruzan todas las áreas: arsenal, detección y evasión, defensa y puertas de entrada.

![Buscador de la Home con resultados para «smuggling» y los ejes transversales del vault](<03 - Archivos/Images/README/buscador-y-ejes.png>)

**Por índices.** Cada tema tiene su tabla `.base` ([Obsidian Bases](https://help.obsidian.md/bases)), que se rellena sola a partir de los metadatos de las notas. Hay 283.

![Índice de los ataques HTTP, con la descripción, las etiquetas y la fecha de cada nota](<03 - Archivos/Images/README/indice-base.png>)

**Por cadenas.** `Nota previa` y `Nota siguiente` convierten cada tema en un recorrido, al estilo de un [Zettelkasten](https://es.wikipedia.org/wiki/Zettelkasten).

**Por decisiones.** El recon web tiene además un mapa que va de «tengo un dominio» a «esto es reportable», con el comando y la nota de cada paso.

![Fragmento del mapa de decisión del recon web, en la fase de expansión de superficie](<03 - Archivos/Images/README/canvas-recon.png>)

## El vault como copiloto de auditoría

Dos mil notas no caben en la cabeza en mitad de una auditoría, y están ordenadas por tema (XSS, SSRF, ADCS…) cuando en el momento piensas por situación: «terminé el recon, ¿ahora qué?», «¿qué pruebo en este parámetro?». Para cerrar ese hueco, el vault incluye una skill de [Claude Code](https://claude.com/claude-code), `pkm-copilot`, que lee las notas y responde a la situación con **qué probar, el comando, qué obtienes y la nota que lo respalda**.

No navega ni escanea: solo lee el vault y sugiere —validar es cosa tuya—. Funciona porque cada nota lleva una descripción de una frase que hace de índice, y porque sabe que el reporting, el pivoting o la OPSEC viven en áreas aparte del tema del bug.

> **Tú:** app PHP, un parámetro GET se refleja dentro de `value="..."` de un `<input>`, ¿qué pruebo?
>
> **Copiloto:** rompe el atributo con `"><svg onload=alert(1)>`; si la comilla vuelve como `&quot;`, el contexto está cerrado → prueba un *event handler* dentro del propio atributo; si filtran `()`, entidades HTML. Y cita las notas de contextos de inyección, evasión de filtros y robo de sesión para el impacto.

Cómo se usa, con ejemplos de web, Active Directory, Linux e IA, en la [guía del copiloto](<02 - Recursos/Copiloto de auditoría - guía de uso.md>).

## Instalación

Puedes leer las notas aquí mismo, pero en GitHub los `[[enlaces]]` internos, los índices `.base` y el mapa de recon no funcionan. Para usarlo de verdad:

```shell-session
$ git clone --depth 1 https://github.com/z3r0-g4mb1t/PKM.git
```

1. En [Obsidian](https://obsidian.md), elige **Abrir carpeta como vault** y selecciona `PKM`.
2. Obsidian te preguntará si confías en el autor. Los plugins y el tema viajan en `.obsidian/`, y la Home ejecuta JavaScript a través de Dataview; échale un ojo antes de aceptar, como harías con cualquier repositorio ajeno.
3. Si aceptas, se abrirá la Home. Si prefieres no activar los plugins, las notas y los índices funcionan igual y solo pierdes el panel.

Con `--depth 1` te ahorras el historial, aunque la descarga sigue siendo de varios cientos de MB. Está probado con Obsidian 1.15 en Windows.

## Cómo se mantiene

Trato el vault como un proyecto de software:

- **Las decisiones quedan escritas.** Hay 53 [registros de decisión](https://github.com/z3r0-g4mb1t/PKM/tree/main/02%20-%20Recursos/Decisiones%20estructurales) (ADR) con el contexto, las alternativas descartadas y las consecuencias de cada cambio de estructura.
- **Las reglas son explícitas.** El formato, los criterios de calidad y la regla de verificación están en [`CLAUDE.md`](CLAUDE.md): toda cifra, comando, flag o CVE se comprueba contra la fuente que lo origina.
- **La deuda se ve.** La Home señala las notas viejas, las que no tienen fecha y las cadenas rotas.
- **La IA es una herramienta más.** Trabajo con Claude Code para investigar, redactar y auditar, guiado por [10 skills propias](https://github.com/z3r0-g4mb1t/PKM/tree/main/.claude/skills) que aplican esas reglas.

El contenido se organiza por tema, no por curso, pero también cubre estos paths de Hack The Box. La tabla mide **módulos con notas escritas**, no certificaciones obtenidas:

| Path | Módulos con notas |
| - | - |
| CPTS · Penetration Tester | 27 de 27 |
| CWES · Web Penetration Tester | 18 de 18 |
| CWEE · Senior Web Penetration Tester | 15 de 15 |
| COAE · AI Red Teamer | 12 de 12 |
| CWPE · Wi-Fi Penetration Tester | 10 de 10 |
| CAPE · Active Directory Penetration Tester | 2 de 15 |

No cuentan los módulos introductorios que me salté a propósito: uno en CPTS y dos en CWES. El detalle está en el [temario](<📋 Temario.md>).

## Uso responsable

Todo esto es para aprender, defender y auditar sistemas **con autorización por escrito** o dentro del alcance de un programa de bug bounty. Usarlo contra sistemas ajenos sin permiso es delito. Lo que hagas con ello es responsabilidad tuya.

## Licencia y alcance

Mis notas están bajo [**CC BY-NC-SA 4.0**](LICENSE): puedes copiarlas, adaptarlas y compartirlas citándome, sin uso comercial y con la misma licencia en lo que derives.

Eso **no** cubre el material de terceros que convive en el repositorio:

- **[HTB Academy](https://academy.hackthebox.com).** Buena parte de las notas parte de sus módulos, reelaborada, ampliada y actualizada. El material original y las imágenes que proceden de ellos son de Hack The Box.
- **Libros de la Biblioteca.** Los derechos de cada obra son de sus autores y editoriales.
- **Plugins y temas de Obsidian**, bajo `.obsidian/`, cada uno con la licencia de su autor.

## Contribuciones

Es un vault personal y no acepto pull requests. Si encuentras una errata, un enlace roto o algo técnicamente incorrecto, abre un [issue](https://github.com/z3r0-g4mb1t/PKM/issues) y lo reviso.
