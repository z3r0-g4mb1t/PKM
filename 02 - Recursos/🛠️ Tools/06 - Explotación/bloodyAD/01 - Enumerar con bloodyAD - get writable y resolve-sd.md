---
tags:
  - Active-Directory
  - Linux
  - Pentesting/Enumeracion
Descripción: "get writable responde qué objetos y atributos puede modificar tu usuario, que es la pregunta operativa, y resolve-sd traduce el descriptor binario a permisos legibles"
Fecha de actualización: 2026-12-26
Nota previa: "[[00 - bloodyAD - leer y escribir el directorio desde Linux]]"
Nota siguiente: ""
Area: "[[bloodyAD.base|bloodyAD]]"
---

La mayor parte del material enseña a volcar la ACL de un objetivo y leerla a mano. <mark style="background: #ADCCFFA6;">`bloodyAD` invierte la pregunta: en vez de «¿quién puede tocar este objeto?», responde «**¿qué puedo tocar yo?**»</mark>, que es la que de verdad se hace durante un engagement.

# `get writable`: la consulta que debería ser la primera

```shell-session
$ bloodyAD --host dc01 -d inlanefreight.local -u forend -p 'Klmcargo2' get writable
$ bloodyAD --host dc01 -d inlanefreight.local -u forend -p 'Klmcargo2' get writable --detail
$ bloodyAD --host dc01 -d inlanefreight.local -u forend -p 'Klmcargo2' get writable --otype GPO --detail
$ bloodyAD --host dc01 -d inlanefreight.local -u forend -p 'Klmcargo2' get writable --right CHILD
$ bloodyAD --host dc01 -d inlanefreight.local -u forend -p 'Klmcargo2' get writable --bh
```

«Retrieve objects writable by client». Sus cinco opciones:

| Opción | Texto de ayuda |
| --- | --- |
| `--otype {ALL,OU,USER,COMPUTER,GROUP,DOMAIN,GPO}` | «type of writable object to retrieve (default: ALL)» |
| `--right {ALL,WRITE,CHILD}` | «type of right to search (default: ALL)» |
| `--detail` | «displays attributes/object types you can write/create for the object» |
| `--exclude-del` | «if set, exclude deleted objects» |
| `--bh` | «creates a BloodHound-compatible Zip file with the writable objects found» |

Tres de ellas cambian cómo se trabaja:

**`--detail` es lo que lo hace accionable.** Sin él sabes que puedes escribir sobre `mmorgan`; con él sabes **qué atributos**. <mark style="background: #FF5582A6;">Y de eso depende la técnica entera</mark>: poder escribir `servicePrincipalName` es [[28 - Kerberoasting|Kerberoasting dirigido]], `msDS-KeyCredentialLink` es [[32 - Tácticas de abuso de ACLs|shadow credentials]], y `msDS-AllowedToActOnBehalfOfOtherIdentity` es [[37 - Delegación basada en recursos (RBCD)|RBCD]]. Tres ataques distintos bajo el mismo «tienes escritura».

**`--right CHILD` busca lo que nadie busca.** Poder *crear* objetos dentro de un contenedor es un derecho distinto de modificar los existentes, y habilita rutas propias: crear una cuenta de equipo para RBCD, o crear objetos en un contenedor que luego se procesa automáticamente. `WRITE` y `CHILD` responden preguntas diferentes; lanzar solo el defecto `ALL` mezcla ambas y es más difícil de leer.

**`--otype GPO` y `--otype DOMAIN` son los de más impacto.** Escritura sobre una GPO es ejecución en todos los equipos que la aplican ([[51 - Abuso de GPO]]); escritura sobre el objeto dominio es DCSync a un comando de distancia ([[33 - DCSync]]). <mark style="background: #8000E1A6;">Si tienes poco tiempo, lanza esos dos primero</mark> en vez de un `ALL` que devuelve cientos de líneas.

**`--bh` cierra el bucle con el grafo**: genera un zip ingerible por BloodHound con los objetos escribibles encontrados, lo que te deja ver *en el grafo* permisos que tú has confirmado contra el DC, no los de la foto de la recolección ([[01 - Recolección con SharpHound]]).

# Leer un descriptor sin leer binario

```shell-session
$ bloodyAD --host dc01 -d inlanefreight.local -u forend -p 'Klmcargo2' \
      get object mmorgan --attr nTSecurityDescriptor --resolve-sd
$ bloodyAD --host dc01 -d inlanefreight.local -u forend -p 'Klmcargo2' \
      get object mmorgan --attr nTSecurityDescriptor --resolve-sd --transitive
```

- **`--resolve-sd`** — «if set, permissions linked to a security descriptor will be resolved». Sin él recibes el descriptor como blob binario.
- **`--transitive`** — «if set with "--resolve-sd", will try to resolve **foreign SID** by reaching trusts».
- **`--raw`** — «will return attributes as sent by the server without any formatting, binary data will be outputted in base64».

> [!important]+ `--transitive` encuentra las ACE que ninguna otra cosa resuelve
> <mark style="background: #FFB86CA6;">Una ACE concedida a un SID de otro dominio del bosque aparece como un SID sin resolver</mark> — ilegible, y por tanto invisible en la práctica. `--transitive` va a buscar el nombre a través del trust. Son justo los permisos que sobreviven años en un bosque con varios dominios: una delegación hecha para un equipo de otro dominio, que nadie revisó cuando ese equipo cambió. Si estás en un bosque con trusts, lánzalo siempre ([[56 - Primer de trusts de dominio]]).

El `target` de `get object` acepta «sAMAccountName, DN or SID», y hay un detalle útil: «if you give an empty string "" prints rootDSE». El `rootDSE` da la versión del esquema, los contextos de nombres y los controles LDAP soportados, sin autenticación privilegiada ([[13 - LDAP en Active Directory]]).

# Las otras lecturas

```shell-session
$ bloodyAD --host dc01 -d inlanefreight.local -u forend -p 'Klmcargo2' get children
$ bloodyAD --host dc01 -d inlanefreight.local -u forend -p 'Klmcargo2' get search --filter '(objectClass=trustedDomain)' --resolve-sd
$ bloodyAD --host dc01 -d inlanefreight.local -u forend -p 'Klmcargo2' get object forend --attr memberOf --transitive
```

`get search` acepta un filtro LDAP crudo y también `--resolve-sd`, lo que lo convierte en la vía para preguntas a medida sin salir de la herramienta ([[14 - Construir filtros de búsqueda LDAP]]).

> [!info]+ Leer es casi gratis; escribir no
> Todas las consultas de esta nota son lecturas LDAP: no generan `4662` salvo que la SACL del objeto lo audite, y no es el defecto. <mark style="background: #FFB8EBA6;">El riesgo está en el volumen, no en el acto</mark> — un `get writable` sin `--otype` recorre el directorio entero y encaja en el patrón de reconocimiento LDAP masivo que marca MDI. Acota por tipo de objeto. En cuanto pases al verbo `add` o `set`, cada operación deja un `5136` ([[00 - bloodyAD - leer y escribir el directorio desde Linux]]). El detalle de la OPSEC de enumeración LDAP está en [[19 - Detección y evasión de la enumeración LDAP]].

> [!info]+ Fuentes
> Subcomandos, opciones y textos de ayuda citados del [User Guide de CravateRouge/bloodyAD](https://github.com/CravateRouge/bloodyAD/wiki/User-Guide), consultado el 2026-12-26.
