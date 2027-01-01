---
tags:
  - Active-Directory
  - Windows
  - Tipo/Introduccion
Descripción: "Qué es AD CS, las piezas que importan al atacante (CA, plantillas, EKU, inscripción) y por qué un certificado es una credencial que sobrevive al cambio de contraseña"
Fecha de actualización: 2026-12-29
Nota previa: "[[38b - Playbook de abuso de ACLs y delegación]]"
Nota siguiente: "[[40 - Enumeración de ADCS]]"
Area: "[[AD ADCS.base|ADCS]]"
---

<mark style="background: #ADCCFFA6;">Active Directory Certificate Services (AD CS) es la PKI de Microsoft integrada en el dominio</mark>: emite certificados para autenticación, firma, cifrado y más. Está en casi todos los entornos empresariales, y desde la investigación *Certified Pre-Owned* (Schroeder & Christensen, SpecterOps, 2021) es una de las superficies de escalada a `Domain Admin` más fiables y, a menudo, **limpias**. Este sub-tema recorre el catálogo de abusos (`ESC1`-`ESC17`); esta nota explica las piezas para que ese catálogo no sea una lista de siglas.

# Por qué un certificado es una credencial peligrosa

Un certificado de autenticación de cliente permite pedir un **TGT** vía `PKINIT` (ver [[17 - Pass the Certificate]]), es decir, autenticarse en Kerberos **sin contraseña ni hash**. Dos propiedades lo hacen oro para el atacante:

- <mark style="background: #FFB86CA6;">No caduca con el cambio de contraseña</mark>: un certificado emitido para un usuario sigue siendo válido aunque le roten la clave, hasta su fecha de expiración (años). Es persistencia de primera.
- <mark style="background: #FF5582A6;">Si puedes influir en **a nombre de quién** se emite, te emites un certificado de `Administrator`</mark> y te autenticas como él. Ese es el corazón de casi todos los ESC.

# Las piezas que importan

| Pieza | Qué es | Por qué importa al atacante |
| --- | --- | --- |
| **CA empresarial** (Enterprise CA) | El servidor que firma los certificados, integrado en AD | Su clave privada firma **todo**; robarla = forjar cualquier certificado (golden cert) |
| **Plantilla** (certificate template) | Un "molde" que define qué EKU, quién puede inscribirse y si el solicitante elige el sujeto | <mark style="background: #FFB8EBA6;">Una plantilla mal configurada es la vulnerabilidad</mark> (ESC1-4, 9, 13-16) |
| **EKU** (Enhanced Key Usage) | Para qué sirve el certificado (Client Authentication, Any Purpose, etc.) | Solo los que permiten autenticación sirven para suplantar |
| **Inscripción** (enrollment) | El acto de pedir un certificado a la CA | Los permisos de inscripción deciden quién puede abusar una plantilla |
| **SAN** (Subject Alternative Name) | A nombre de quién va el certificado | Si el solicitante puede fijarlo libremente, pide uno como `administrator` (ESC1) |

<mark style="background: #8000E1A6;">La idea unificadora</mark>: casi todos los ESC son variaciones de "la CA emite un certificado de autenticación **a nombre de quien yo quiera**, porque una plantilla o la CA están mal configuradas". Una vez tienes ese certificado, [[17 - Pass the Certificate]] lo convierte en TGT y en NT hash.

> [!tip]+ El mapa entero antes de empezar
> Los 17 ESC ordenados por la condición que los habilita: [[ADCS - árbol de decisión de los 17 ESC.excalidraw|el lienzo del área]].

# Los cuatro grandes grupos de abuso

El sub-tema agrupa el catálogo por **dónde** está el fallo, que es como se enumera y se explota en la práctica:

- **Plantillas** ([[41 - Escalada por plantillas (ESC1-ESC4)]]): el solicitante controla el sujeto, la EKU es demasiado amplia, o la ACL de la plantilla es escribible.
- **CA y endpoints** ([[42 - Escalada por la CA y sus endpoints (ESC6, ESC7, ESC8, ESC11)]]): la propia CA acepta SAN arbitrario, su ACL es abusable, o sus interfaces (web, RPC) son relayables.
- **Mapeo de certificados** ([[43 - Mapeo débil y ESCs modernos (ESC9-ESC17)]]): cómo el DC asocia un certificado a una cuenta, y cómo debilitarlo — hoy, la vía para saltar el *strong mapping* de 2025.
- **Persistencia** ([[44 - Persistencia por ADCS y detección]]): robar certificados o la clave de la CA para persistir (golden certificate).

El árbol de decisión, de "qué controlas" al ESC concreto (lo que `certipy find` destila):

```mermaid
flowchart TD
    Q{¿Dónde está el fallo?}
    Q -->|Plantilla| P{Plantilla}
    Q -->|CA / endpoint| C{CA}
    Q -->|Mapeo de certificado| M[certificado sin SID → mapeo débil<br/>ESC9 / ESC16]
    Q -->|Clave privada de la CA| G[Golden certificate · persistencia]
    P -->|SAN libre + EKU de auth| E1[ESC1]
    P -->|EKU Any Purpose / SubCA| E23[ESC2 / ESC3]
    P -->|ACL de plantilla escribible| E4[ESC4 · 13-15]
    C -->|acepta SAN arbitrario EDITF| E6[ESC6]
    C -->|ACL ManageCA / ManageCertificates| E7[ESC7]
    C -->|endpoint web / RPC sin EPA → relay| E811[ESC8 / ESC11]
```

> [!info]+ El estado de 2026: strong certificate mapping
> Microsoft endureció cómo los DC asocian un certificado a una cuenta (`KB5014754`): desde **febrero de 2025 en Full Enforcement** por defecto, un certificado necesita la **extensión de seguridad con el SID** (OID `1.3.6.1.4.1.311.25.2`) para un mapeo fuerte; el mapeo débil por UPN/SAN ya no basta. <mark style="background: #FF5582A6;">Esto no mató los ESC: los reorientó</mark>. Varios abusos modernos (`ESC9`, `ESC16`) consisten precisamente en **impedir** que el certificado lleve ese SID, forzando al DC a caer en el mapeo débil otra vez. Lo veremos en [[43 - Mapeo débil y ESCs modernos (ESC9-ESC17)]].

> [!info]+ La herramienta: Certipy
> Casi todo el trabajo ofensivo de AD CS se hace con <mark style="background: #ADCCFFA6;">`Certipy`</mark> (Oliver Lyak, `ly4k/Certipy`) desde Linux, y `Certify`/`Certify 2.0` desde Windows. Certipy enumera las vulnerabilidades, pide certificados, los abusa y los convierte en TGT/hash — el navaja suiza del tema. Lo usaremos en cada nota; su estado y flags, en [[40 - Enumeración de ADCS]]. El uso del certificado ya obtenido está en [[17 - Pass the Certificate]].
>
> Fuente base: [SpecterOps — *Certified Pre-Owned*](https://specterops.io/blog/2021/06/17/certified-pre-owned/), [Certipy wiki](https://github.com/ly4k/Certipy/wiki).

> [!info]+ El procedimiento completo
> El procedimiento operativo —de la condición encontrada al ESC que aplica, y qué restaurar al terminar— está en [[44b - Playbook de ADCS]].
