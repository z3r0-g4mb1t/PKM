---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Recon
  - Tipo/Deteccion
Descripción: "Qué parte del recon no deja rastro alguno, qué parte queda en un log y qué detecta de verdad la regla Sigma canónica, que es mucho menos de lo que parece"
Fecha de actualización: 2026-12-15
Nota previa: "[[34 - Playbook y árbol de decisión del recon web]]"
Nota siguiente:
Area: "[[Reconocimiento Web.base|Reconocimiento Web]]"
---

Todo el sub-tema explica cómo hacer recon. Esta nota es el espejo: <mark style="background: #ADCCFFA6;">qué queda registrado del otro lado, quién lo registra y qué regla concreta lo convierte en una alerta</mark>. Importa por dos motivos opuestos — para operar con la huella que el encargo permita, y para saber qué esperar cuando el informe llegue al SOC del cliente.

La conclusión adelantada: la mitad del recon es **literalmente invisible** para el objetivo, y de la mitad que sí se registra, la detección estándar cubre mucho menos de lo que la gente supone.

# Lo que no deja rastro en el objetivo

<mark style="background: #FFB86CA6;">Ninguna de estas consultas toca un servidor del objetivo</mark>, así que no hay nada que el defensor pueda registrar:

| Actividad | Quién tiene el log |
| - | - |
| `crt.sh`, Censys, Shodan, FOFA | El servicio consultado, no el objetivo |
| DNS pasivo (SecurityTrails, VirusTotal) | El agregador |
| [[13 - Web Archives\|Wayback Machine]], URLScan | El archivo |
| WHOIS / RDAP | El *registry* o el *registrar* |
| [[12 - Search Engine Discovery\|Dorking]] en buscadores | El buscador |

La excepción conceptual: el objetivo puede monitorizar sus **propios** CT logs y ver aparecer un certificado nuevo, pero eso detecta a su propia CA, no a ti. Y si el programa de bug bounty que usas comparte telemetría con el cliente, tus consultas en su plataforma sí son visibles — para el cliente, no para el servidor.

> [!important]+ Lo que sí se registra sin tocar el objetivo
> Consultar **DNS** contra un resolutor público deja huella en ese resolutor, y si el dominio está delegado a los autoritativos del objetivo, <mark style="background: #FFB8EBA6;">una consulta no cacheada llega hasta ellos</mark>. La fuerza bruta de subdominios es especialmente delatora: miles de consultas `NXDOMAIN` consecutivas contra la misma zona son un patrón inconfundible en los logs de cualquier DNS autoritativo. <mark style="background: #FF5582A6;">De las técnicas "pasivas", la fuerza bruta DNS es la que no lo es</mark>.
>
> Lo mismo para la transferencia de zona: un `AXFR` rechazado aparece en el log de BIND como un intento explícito, con tu IP y la zona solicitada. No es un evento ambiguo.

# Lo que queda en el log del servidor web

Una petición de fuzzing deja una línea igual que cualquier otra. Lo que la delata no es el contenido de una línea, es la **forma del conjunto**:

```text
203.0.113.9 - - [15/Dec/2026:10:22:41 +0000] "GET /admin HTTP/1.1" 404 162 "-" "Fuzz Faster U Fool"
203.0.113.9 - - [15/Dec/2026:10:22:41 +0000] "GET /backup HTTP/1.1" 404 162 "-" "Fuzz Faster U Fool"
203.0.113.9 - - [15/Dec/2026:10:22:41 +0000] "GET /.git/config HTTP/1.1" 404 162 "-" "Fuzz Faster U Fool"
```

Cuatro señales, de la más barata de detectar a la más cara:

| Señal | Por qué delata | Qué la mitiga |
| - | - | - |
| **`User-Agent` por defecto** | Cadena literal única por herramienta | Sobrescribirlo (ver [[27 - Evasión en recon y fuzzing]]) |
| **Ráfaga de `404`** | Un cliente legítimo no pide 5.000 rutas inexistentes | Ritmo y volumen |
| **Ausencia de `Referer`** y de peticiones a recursos estáticos | Un navegador real pide el CSS, el JS y el favicon de cada página | Nada barato: es inherente al fuzzing |
| **Intervalo regular** | Firma temporal | *Jitter* |

<mark style="background: #8000E1A6;">La tercera es la más difícil de evadir y la que menos se menciona</mark>: un fuzzer pide HTML y nada más. En un log, 5.000 peticiones a documentos sin una sola petición a un `.css` es una anomalía que no depende del `User-Agent` ni del ritmo.

# Lo que la detección estándar cubre de verdad

Aquí está el dato que cambia la expectativa. El repositorio canónico de reglas de detección, SigmaHQ, tiene en `rules/web/webserver_generic/` exactamente **13 ficheros**, verificados vía la API de GitHub el 2026-12-15:

```text
web_f5_tm_utility_bash_api_request.yml     web_susp_useragents.yml
web_iis_tilt_shortname_scan.yml            web_susp_windows_path_uri.yml
web_java_payload_in_access_logs.yml        web_webshell_regeorg.yml
web_jndi_exploit.yml                       web_win_webshells_in_access_logs.yml
web_path_traversal_exploitation_attempt.yml
web_source_code_enumeration.yml
web_sql_injection_in_access_logs.yml
web_ssti_in_access_logs.yml
web_xss_in_access_logs.yml
```

<mark style="background: #FF5582A6;">De esos 13, solo **tres** apuntan a reconocimiento</mark>: la de `User-Agent`, la de enumeración de código fuente y la de nombres cortos de IIS. Las otras diez son de explotación. No hay ninguna regla genérica de fuerza bruta de directorios, ni de fuzzing de parámetros, ni de enumeración de vhosts.

## La regla del `User-Agent`, con su lista exacta

`web_susp_useragents.yml` — *"Suspicious User-Agents Related To Recon Tools"*, `level: medium`, modificada el **2026-06-11**. Casa sobre `cs-user-agent|contains` con estas trece cadenas:

```yaml
- 'commix/'
- 'feroxbuster/'
- 'Fuzz Faster U Fool'     # ← ffuf
- 'GIS - AppSec Team - Project Vision'
- 'gobuster/'
- 'Nikto/'
- 'Nmap Scripting Engine'
- 'Recon-ng/v'
- 'sqlmap/'
- 'WhatWeb/'
- 'Wfuzz/'
- 'WPScan v'
- 'zgrab/'
```

Sin bloque `filter`, con `condition: selection` y `falsepositives: Unknown`. Es una lista literal: una coincidencia exacta de subcadena, nada más.

> [!warning]+ El hueco de cobertura: falta todo el stack moderno
> Repasa la lista y mira qué **no** está. <mark style="background: #FF5582A6;">Ni `nuclei`, ni `httpx`, ni `katana`, ni `subfinder`, ni `dnsx`, ni `arjun`, ni `x8`</mark> — es decir, prácticamente todo lo que se usa en 2026. La regla cubre la generación de herramientas de 2019-2022.
>
> Dos lecturas, según el sombrero:
> - **Ofensiva**: el `User-Agent` por defecto de `ffuf` (`Fuzz Faster U Fool`) y de `feroxbuster` te delata contra esta regla; el de `nuclei` no, aunque sea la herramienta más ruidosa de las tres. Lo cual **no** es una recomendación de confiarse: los WAF comerciales mantienen listas propias mucho más amplias, y Cloudflare clasifica bots por firma TLS (JA3/JA4) además de por cabecera.
> - **Defensiva**: si el cliente depende de esta regla, tiene un punto ciego grande y documentable. Es un hallazgo de proceso que vale la pena incluir en el informe junto a los técnicos.

## La regla de enumeración de código fuente

`web_source_code_enumeration.yml` — *"Source Code Enumeration Detection by Keyword"*, `level: medium`, autoría de 2019 y última modificación en 2022. Su detección completa es esta:

```yaml
detection:
  keywords:
    - '.git/'
  condition: keywords
```

<mark style="background: #FFB86CA6;">Una sola cadena</mark>. No cubre `.svn/`, ni `.hg/`, ni `.env`, ni `.DS_Store`, ni `web.config`, ni los ficheros `.js.map` — que es exactamente lo que busca el [[29 - Recon de JavaScript|recon de JavaScript]] moderno. Sirve de ejemplo de una verdad incómoda del *detection engineering*: **una regla existente no equivale a cobertura**, y el `level: medium` significa que, aunque dispare, probablemente no genere una alerta prioritaria.

# El escalón que sí duele: la correlación

Las reglas Sigma de arriba son de **evento único**: miran una petición y deciden. Lo que de verdad detecta el recon es la **agregación**, y por eso no vive en un fichero de reglas sino en la configuración del SIEM o del WAF:

| Detección por agregación | Umbral típico |
| - | - |
| Ratio de `404` por IP en una ventana | Decenas por minuto desde un origen |
| Nº de hosts distintos tocados por una IP | Barrido horizontal |
| Nº de `Host` distintos contra una misma IP | <mark style="background: #FFB86CA6;">Firma exacta del fuzzing de vhosts</mark> |
| Peticiones sin `Referer` ni recursos estáticos | Cliente no navegador |
| Firma TLS (JA3/JA4) de cliente no navegador | Independiente de la cabecera |

<mark style="background: #FF5582A6;">La firma TLS es la que invalida la rotación de `User-Agent`</mark>: cambiar la cabecera no cambia cómo tu cliente Go o Rust negocia el handshake, y la huella de `ffuf` es distinta de la de Chrome aunque las cabeceras sean idénticas. Es el motivo por el que una herramienta CLI sigue destacando en una red con Cloudflare delante por mucho `-H "User-Agent: Mozilla/..."` que le pongas.

# Implicación operativa

```text
¿El encargo mide la detección (purple team)?  → recon ruidoso a propósito, y documenta
                                                 qué saltó y qué no: ese es el entregable
¿El encargo exige sigilo?                     → pasivo primero, y del activo solo lo
                                                 dirigido; nada de barridos de 220k
¿Bug bounty?                                  → el sigilo es irrelevante, las reglas del
                                                 programa no: respétalas y no evadas
                                                 el rate limit salvo permiso explícito
```

> [!important]+ Lo que conviene anotar durante el recon
> Independientemente del modo, lleva registro de **tu IP de origen, la ventana horaria y las herramientas usadas**. No es burocracia: cuando el cliente abra un incidente por el tráfico que generaste, ese registro es lo que separa tu actividad autorizada de la de un tercero real que pudiera estar actuando a la vez. Y si aparece actividad que no es tuya, lo sabrás precisamente porque tienes la tuya acotada.

> [!info]+ Fuentes
> - [SigmaHQ — `rules/web/webserver_generic`](https://github.com/SigmaHQ/sigma/tree/master/rules/web/webserver_generic): listado de los 13 ficheros vía la API de GitHub y contenido de [`web_susp_useragents.yml`](https://github.com/SigmaHQ/sigma/blob/master/rules/web/webserver_generic/web_susp_useragents.yml) y [`web_source_code_enumeration.yml`](https://github.com/SigmaHQ/sigma/blob/master/rules/web/webserver_generic/web_source_code_enumeration.yml), consultados el 2026-12-15
> - La contrapartida ofensiva, en [[27 - Evasión en recon y fuzzing]]; la huella específica de ir al origen, en [[28 - Origen real tras WAF, CDN y balanceadores]]

Con esto se cierra el sub-tema por los dos lados. El mapa operativo para usar ante un objetivo real es el [[34 - Playbook y árbol de decisión del recon web|playbook]]; el porqué de cada etapa, el [[00 - Reconocimiento web|inicio del tema]].
