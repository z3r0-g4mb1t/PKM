---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Recon
Descripción: "El recon profesional vive o muere por el proceso: leer y respetar el scope, elegir el programa, y gestionar los datos para que el diffing destape lo nuevo antes que nadie"
Fecha de actualización: 2026-12-03
Nota previa: "[[32 - Recon visual a escala]]"
Nota siguiente: "[[34 - Playbook y árbol de decisión del recon web]]"
Area: "[[Reconocimiento Web.base|Reconocimiento Web]]"
---
---

Las técnicas anteriores generan **datos**: miles de subdominios, URLs, hosts vivos, capturas. A nivel senior, la diferencia entre encontrar bugs y ahogarse no está en la técnica, sino en el **proceso** que las envuelve: leer y respetar el *scope*, elegir bien el objetivo, y gestionar los datos para que el **diffing** destape lo nuevo antes que el resto de cazadores.

# Scope: la regla que manda sobre todo

<mark style="background: #FF5582A6;">Nada activo sin confirmar que el activo está dentro de alcance</mark>. Un `port scan`, un brute-force o un `nuclei` contra algo fuera de scope viola el contrato de pentest o las reglas del programa — y arruina el pago y el acceso.

Antes de tocar, lee el *scope* y clasifica:

- **In-scope vs out-of-scope**: qué dominios, rangos IP, apps y clases de bug se aceptan y cuáles se excluyen explícitamente.
- **`*.wildcard` vs apex vs host concreto**: `*.target.com` <mark style="background: #FFB8EBA6;">convierte el recon en el juego</mark> (toda la expansión de superficie cuenta); un scope de hosts sueltos pide profundidad, no amplitud.
- **Reglas de compromiso**: límites de *rate*, prohibición de escaneo automático agresivo, de DoS, de ingeniería social; *safe harbor* (protección legal si cumples las reglas).

> [!danger]+ Verifica la titularidad antes de creer que un activo es del objetivo
> Que algo resuelva desde el objetivo no lo hace suyo. <mark style="background: #FF5582A6;">La IP de origen puede ser de un *hosting* compartido; un `CNAME` puede apuntar a un SaaS de terceros; un bucket puede pertenecer a un proveedor</mark> — y todo eso suele estar **fuera de scope**. Contrasta `whois`, `ASN` y el `CNAME` destino antes de lanzar nada ([[28 - Origen real tras WAF, CDN y balanceadores]], [[25 - Cloud asset recon]]). Atacar infraestructura de un tercero tiene consecuencias legales reales.

> [!info]+ Elegir programa (bug bounty)
> La superficie recién expuesta es donde está el bug sin reportar. Favorece: **programas nuevos** o con **scope recién ampliado** (`*.nuevo.target.com` añadido ayer), scope **amplio** (más donde el recon rinde), y programas con **triage rápido y pagos reales**. Un scope enorme muy maduro está trilladísimo; uno nuevo y mediano suele pagar más por hora.

# Gestión de datos: organización y recon continuo

## Organiza la salida

Una estructura por objetivo, un fichero por herramienta, hace el trabajo reproducible y diffeable:

```text
recon/target.com/
├── subs.txt        # subfinder + amass + ct
├── resolved.txt    # dnsx
├── live.txt        # httpx
├── urls.txt        # gau + waybackurls + katana
├── js/             # bundles + jsluice
├── shots/          # gowitness
└── nuclei.txt
```

## `anew`: el motor del diffing

<mark style="background: #ADCCFFA6;">`anew` (TomNomNom) añade a un fichero solo las líneas **nuevas** y las imprime por stdout</mark>. Es la pieza que convierte el recon en un proceso continuo:

```shell-session
$ subfinder -d target.com -silent | anew subs.txt | notify
```

La primera vez llena `subs.txt`; en cada ejecución posterior, <mark style="background: #8000E1A6;">solo emite lo que ha aparecido desde la última vez</mark> —un subdominio nuevo, un host que ahora responde— y `notify` (ProjectDiscovery) te lo empuja a Slack/Discord/Telegram. Programado en `cron`/`axiom`, es **recon continuo**: cazas el activo recién desplegado en cuanto aparece. La monitorización de CT en tiempo real (`certspotter`) y el diffing de [[29 - Recon de JavaScript|bundles JS]] siguen la misma lógica.

## `gf`: clasificar el ruido en candidatos

Un volcado de 100.000 URLs de [[13 - Web Archives|Wayback]] es inútil sin clasificar. <mark style="background: #ADCCFFA6;">`gf` (TomNomNom) aplica patrones que separan las URLs en candidatos por clase de bug</mark>:

```shell-session
$ cat urls.txt | gf ssrf      # params tipo url=, dest=, redirect=, feed=
$ cat urls.txt | gf xss       # params reflejables
$ cat urls.txt | gf sqli | gf lfi | gf redirect
```

De miles de URLs pasas a una lista corta y priorizada de puntos a probar — el puente entre el recon masivo y el testing manual.

## Normalización y dedupe

- `unfurl` — extrae componentes (paths, keys, domains) de listas de URLs.
- `uro` — colapsa URLs casi idénticas (mismo endpoint, distinto valor) para no probar 500 veces lo mismo.
- `qsreplace` — sustituye el valor de cada parámetro por tu payload de prueba.
- `pdtm` — instala y actualiza el stack de ProjectDiscovery de una.

> [!warning]+ Los datos son sensibles — trátalo como tal
> El recon acumula información del objetivo (empleados, infraestructura, a veces datos personales que caen bajo RGPD aunque sean públicos — ver [[OSINT.base|la disciplina OSINT]]). No la incorpores a servicios externos sin permiso, no exfiltres datos reales de clientes, y en el informe **redacta** lo sensible ([[22 - Validación de hallazgos]]). Guardar evidencia mínima y limpia es parte del proceso.

> [!info]+ Fuentes
> - [anew](https://github.com/tomnomnom/anew) · [gf](https://github.com/tomnomnom/gf) · [unfurl](https://github.com/tomnomnom/unfurl) · [qsreplace](https://github.com/tomnomnom/qsreplace)
> - [notify](https://github.com/projectdiscovery/notify) · [pdtm](https://github.com/projectdiscovery/pdtm) · orquestadores en [[14 - Automatización del recon]]

Con el proceso montado —scope claro, datos organizados, diffing en marcha— todo lo visto se une en el mapa operativo que cierra la fase: [[34 - Playbook y árbol de decisión del recon web]].
