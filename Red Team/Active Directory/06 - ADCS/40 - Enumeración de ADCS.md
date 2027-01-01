---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Enumeracion
Descripción: "Enumerar AD CS con Certipy y Certify: localizar la CA, las plantillas inscribibles y cuáles son vulnerables a cada ESC antes de explotar"
Fecha de actualización: 2026-12-29
Nota previa: "[[39 - Primer de ADCS]]"
Nota siguiente: "[[41 - Escalada por plantillas (ESC1-ESC4)]]"
Area: "[[AD ADCS.base|ADCS]]"
---

Antes de explotar hay que saber **qué hay**: si existe una CA, qué plantillas están publicadas, quién puede inscribirse en ellas y cuáles caen en cada `ESC`. La enumeración de AD CS es rápida y, hecha con cabeza, poco ruidosa — <mark style="background: #ADCCFFA6;">toda la configuración de la PKI vive en el *Configuration Naming Context* de AD, consultable por LDAP por cualquier usuario autenticado</mark>. No hace falta tocar la CA para saber cómo atacarla.

# `certipy find`: el escaneo de un comando

```shell-session
$ certipy find -u forend@inlanefreight.local -p 'Klmcargo2' -dc-ip 172.16.5.5 -vulnerable -enabled -stdout
```

| Flag | Texto de ayuda de Certipy v5 |
| --- | --- |
| `-vulnerable` | «Show only vulnerable certificate templates **based on nested group memberships**» |
| `-enabled` | Filtra a las plantillas publicadas — las inscribibles de verdad |
| `-stdout` | «Output result as text directly to console» |
| `-text` / `-json` / `-csv` | «Output result as formatted text file» / «as JSON» / «as CSV» |
| `-output <prefijo>` | «Filename prefix for writing results to» |

<mark style="background: #8000E1A6;">El matiz de `-vulnerable` es el que más se pasa por alto</mark>: evalúa los derechos de inscripción resolviendo **pertenencias de grupo anidadas**. Es decir, marca como vulnerable lo que *tú* puedes inscribir con las credenciales que le has dado, no lo que sería vulnerable para cualquiera. Corre `find` sin `-vulnerable` también cuando quieras el inventario completo para el informe: una plantilla que no puedes inscribir hoy sigue siendo un hallazgo si sus permisos son laxos.

Sobre los ficheros: los formatos de salida son **explícitos** (`-text`, `-json`, `-csv`), así que no des por hecho qué escribe en disco — verifica contra tu versión antes de afirmar en un informe que no dejaste artefactos. Con `-stdout` tienes el resultado en consola, que es lo que quieres en un host ajeno.

> [!warning]+ No asumas «si Certipy no lo marcó, no existe»
> El catálogo de ESCs va por delante de la detección automática, y la documentación **no publica una matriz de cobertura**. Lo que sí está documentado:
> - **Detecta y reporta**: `ESC1`, `ESC2`, `ESC3`, `ESC6`, `ESC7`, `ESC8`, `ESC9`.
> - **No detecta**: `ESC5` — la propia wiki dice que no analiza las ACL de los objetos varios de la PKI en AD.
> - **Sin documentar**: la cobertura de `ESC10` a `ESC17`. <mark style="background: #FF5582A6;">Que Certipy soporte «detection and exploitation… across the full range of ESC1-ESC17» no significa que `find` marque los 17 solos</mark>.
>
> Consecuencia práctica: `ESC5`, `ESC10`, `ESC12` y `ESC14` se revisan **a mano** (ACL de objetos de la PKI, registro del DC, `altSecurityIdentities`), y del resto comprueba qué marca *tu* versión con `certipy find -h` en lugar de fiarte de una tabla de terceros ([[43 - Mapeo débil y ESCs modernos (ESC9-ESC17)]]).

# Qué buscar en la salida

| Campo | Qué mirar |
| --- | --- |
| `Enrollment Rights` | ¿Puedo inscribirme yo (o un grupo al que pertenezco, p. ej. `Domain Users`)? |
| `Client Authentication` | ¿La EKU permite autenticar? Sin ella no sirve para suplantar |
| `Enrollee Supplies Subject` | ¿Elijo yo el sujeto/SAN? → ESC1 |
| `Any Purpose` / `No EKU` | EKU demasiado amplia → ESC2 |
| `Requires Manager Approval` | Si es `True`, la plantilla no sirve aunque sea vulnerable: alguien tiene que aprobarla |
| `Server Authentication` + SAN | Combinación de `ESC17`, la de 2026 ([[43 - Mapeo débil y ESCs modernos (ESC9-ESC17)]]) |
| `[!] Vulnerabilities` | La etiqueta `ESCx` que Certipy ya dedujo |

<mark style="background: #ADCCFFA6;">El patrón ganador: una plantilla donde `Domain Users` puede inscribirse, con `Client Authentication`, el solicitante fija el SAN y **sin aprobación de manager**</mark> — eso es ESC1, la escalada más limpia a DA que existe ([[41 - Escalada por plantillas (ESC1-ESC4)]]).

Las dos filas que la gente ignora son las que ahorran tiempo. `Requires Manager Approval` descarta de golpe plantillas que parecen explotables; y `Server Authentication` junto a SAN libre no era interesante hasta 2026, porque no sirve para autenticarse como un usuario — sirve para **suplantar un servidor**, que es otra cosa y abre su propia ruta.

# Desde Windows — Certify

```powershell
.\Certify.exe find /vulnerable
```

`Certify 2.0` (GhostPack, reescrita en 2025) es el equivalente nativo, y es lo que usas cuando no quieres meter Python en el host o cuando operas desde un implante ([[07 - Operar AD desde un C2]]). Para enumerar bajo restricciones, `certutil` es LOLBAS y está firmado:

```cmd
certutil -TCAInfo
certutil -template
```

<mark style="background: #FFB8EBA6;">`certutil -template` es la opción más discreta de todas</mark>: binario de Microsoft, firmado, presente en cualquier Windows y con un uso administrativo legítimo frecuentísimo. No te da el análisis de ESCs, pero te dice qué plantillas hay — suficiente para decidir si merece la pena traer una herramienta que sí levante alertas.

# Localizar la CA y sus endpoints

Para los ESC que atacan la CA en vez de las plantillas ([[42 - Escalada por la CA y sus endpoints (ESC6, ESC7, ESC8, ESC11)]]) necesitas el nombre de la CA, su host y qué interfaces expone:

- **Nombre y host**: del propio `certipy find` (campos `CA Name` / `DNS Name`).
- **Inscripción web (ESC8)**: `http(s)://<ca>/certsrv/` — compruébalo con un `curl`; su presencia habilita el relay.
- **Interfaz RPC (ESC11)**: el endpoint `ICertPassage` (`MS-ICPR`) de la CA.

> [!important]+ `-target` y la autenticación Kerberos
> `find`, `req`, `account` y `relay` aceptan `-target`, que la ayuda describe como «Required for **Kerberos** authentication». Con `-u`/`-p` por NTLM se puede omitir, pero <mark style="background: #FFB86CA6;">en cuanto pases a Kerberos —y en 2026 vas a pasar, porque es lo que no levanta alertas de NTLM— lo necesitas</mark>. Y un aviso que cuesta una sesión de depuración: en `certipy auth` **no existe** `-target`, y su `-password` es «password for the PFX/P12 file», no la de la cuenta.

> [!success]+ El orden de trabajo
> 1. `certipy find -vulnerable -enabled -stdout` → plantillas atacables con su ESC.
> 2. Si hay ESC1/2/3/4 → vía plantilla, la más directa ([[41 - Escalada por plantillas (ESC1-ESC4)]]).
> 3. Si no, mira la CA: SAN arbitrario (ESC6), ACL de la CA (ESC7), endpoints relayables (ESC8/11) → [[42 - Escalada por la CA y sus endpoints (ESC6, ESC7, ESC8, ESC11)]].
> 4. Revisa **a mano** lo que `find` no cubre — ESC5, ESC10, ESC12, ESC14 — y el mapeo de certificados → [[43 - Mapeo débil y ESCs modernos (ESC9-ESC17)]].

> [!info]+ Fuentes
> Flags y textos de ayuda citados de la [referencia de comandos de Certipy](https://github.com/ly4k/Certipy/wiki/08-%E2%80%90-Command-Reference) y su [wiki de escalada](https://github.com/ly4k/Certipy/wiki/06-%E2%80%90-Privilege-Escalation), versión 5.1.0, consultados el 2026-12-26. Subcomandos verificados contra la ayuda: `{account,auth,ca,cert,find,parse,forge,relay,req,shadow,template}`. La wiki **no publica** una matriz de qué ESC detecta `find`, de ahí la cautela de arriba. También [GhostPack Certify](https://github.com/GhostPack/Certify) y [SpecterOps — Certified Pre-Owned](https://specterops.io/blog/2021/06/17/certified-pre-owned/).

> [!info]+ El procedimiento completo
> Qué hacer con cada condición que devuelva esta enumeración: [[44b - Playbook de ADCS]]. Y dónde cae cada una en el árbol: [[ADCS - árbol de decisión de los 17 ESC.excalidraw|el lienzo de los 17 ESC]].
