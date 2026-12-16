---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Enumeracion
Descripción: "Enumerar AD CS con Certipy y Certify: localizar la CA, las plantillas inscribibles y cuáles son vulnerables a cada ESC antes de explotar"
Fecha de actualización: 2026-12-10
Nota previa: "[[37 - Primer de ADCS]]"
Nota siguiente: "[[39 - Escalada por plantillas (ESC1-ESC4)]]"
Area: "[[AD ADCS.base|ADCS]]"
---

Antes de explotar hay que saber **qué hay**: si existe una CA, qué plantillas están publicadas, quién puede inscribirse en ellas y cuáles caen en cada `ESC`. La enumeración de AD CS es rápida y, hecha con cabeza, poco ruidosa — toda la información vive en el contenedor de configuración de AD, consultable por LDAP.

# Certipy find: el escaneo de un comando

Desde Linux, `certipy find` consulta la configuración de AD CS y marca lo vulnerable:

```shell-session
$ certipy find -u forend@inlanefreight.local -p Klmcargo2 -dc-ip 172.16.5.5 -vulnerable -enabled -stdout
```

- <mark style="background: #FFB86CA6;">`-vulnerable`</mark> corre el análisis automático contra los ESC que Certipy sabe detectar; `-enabled` filtra a las plantillas publicadas (inscribibles de verdad); `-stdout` vuelca a consola en vez de escribir ficheros (más sigiloso, no deja artefactos).
- Sin `-stdout`, Certipy guarda un `.json` y un `.txt` con el detalle completo — útil para el informe, pero deja fichero.

> [!warning]+ Qué detecta Certipy y qué no (verifica tu versión)
> `-vulnerable` cubre automáticamente **ESC1-ESC8** y, en versiones recientes (v5), también ESC9/11/13/15/16. Pero <mark style="background: #FF5582A6;">**ESC5, ESC10, ESC12 y ESC14 no se detectan automáticamente**</mark> y requieren revisión manual (ACLs de objetos de la PKI, configuración del DC, YubiHSM, `altSecurityIdentities`). Los flags cambiaron entre v4 y v5 — comprueba siempre `certipy find -h` contra tu versión instalada antes de fiarte de la cobertura. No asumas "si Certipy no lo marcó, no existe".

# Qué buscar en la salida

Cada plantilla vulnerable que Certipy reporta trae el ESC que la afecta y el porqué. Lo que te interesa de un vistazo:

| Campo | Qué mirar |
| --- | --- |
| `Enrollment Rights` | ¿Puedo inscribirme yo (o un grupo al que pertenezco, p. ej. `Domain Users`)? |
| `Client Authentication` | ¿La EKU permite autenticar? (si no, no sirve para suplantar) |
| `Enrollee Supplies Subject` | ¿Elijo yo el sujeto/SAN? → ESC1 |
| `Any Purpose` / `No EKU` | EKU demasiado amplia → ESC2 |
| `[!] Vulnerabilities` | La etiqueta `ESCx` que Certipy ya dedujo |

<mark style="background: #ADCCFFA6;">El patrón ganador: una plantilla donde `Domain Users` puede inscribirse, con `Client Authentication`, y el solicitante fija el SAN</mark> — eso es ESC1, la escalada más limpia a DA que existe. Si aparece, prácticamente has terminado ([[39 - Escalada por plantillas (ESC1-ESC4)]]).

# Desde Windows — Certify

En un host Windows, `Certify` (GhostPack) hace el equivalente. La versión moderna es **`Certify 2.0`** (reescrita en 2025, con más comprobaciones):

```powershell
.\Certify.exe find /vulnerable
```

`certutil` nativo también enumera CAs y plantillas (LOLBAS, útil bajo restricciones):

```cmd
certutil -TCAInfo
certutil -template
```

# Localizar la CA y sus endpoints

Para los ESC que atacan la CA en vez de las plantillas ([[40 - Escalada por la CA y sus endpoints (ESC6, ESC7, ESC8, ESC11)]]) necesitas el nombre de la CA, su host y qué interfaces expone:

- **Nombre y host de la CA**: salen del propio `certipy find` (campo `CA Name` / `DNS Name`).
- **Inscripción web (ESC8)**: `http(s)://<ca>/certsrv/` — compruébalo con un `curl`; su presencia habilita el relay.
- **Interfaz RPC (ESC11)**: el endpoint `ICertPassage` (`MS-ICPR`) de la CA.

> [!success]+ El orden de trabajo
> 1. `certipy find -vulnerable -enabled` → lista de plantillas atacables con su ESC.
> 2. Si hay ESC1/2/3/4 → vía plantilla, la más directa ([[39 - Escalada por plantillas (ESC1-ESC4)]]).
> 3. Si no, mira la CA: SAN arbitrario (ESC6), ACL de la CA (ESC7), endpoints relayables (ESC8/11) → [[40 - Escalada por la CA y sus endpoints (ESC6, ESC7, ESC8, ESC11)]].
> 4. Revisa **a mano** los que Certipy no detecta solo —ESC5, ESC10, ESC12, ESC14 (y confirma 9/13/16 si tu versión es anterior a v5)— mapeo y ACLs → [[41 - Mapeo débil y ESCs modernos (ESC9-ESC16)]].

> [!info]+ Fuentes
> [Certipy wiki — enumeración](https://github.com/ly4k/Certipy/wiki), [GhostPack Certify](https://github.com/GhostPack/Certify), [SpecterOps — Certified Pre-Owned](https://posts.specterops.io/certified-pre-owned-d95910965cd2).
