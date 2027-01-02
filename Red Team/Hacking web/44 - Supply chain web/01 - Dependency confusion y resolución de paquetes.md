---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Supply-Chain
Descripción: "Cómo npm resuelve un nombre a un registro según sus propias docs, por qué el scope pinning no cubre los nombres sin scope, y cómo se busca sin publicar nada"
Fecha de actualización: 2026-12-29
Nota previa: "[[00 - Introducción a la supply chain web]]"
Nota siguiente: "[[02 - Inyección en workflows de CI-CD]]"
Area: "[[Supply chain web.base|Supply chain web]]"
---

El *dependency confusion* no es un bug de npm: es cómo npm resuelve nombres, documentado. Entenderlo exige leer sus reglas de resolución, y ahí hay un hallazgo que casi ninguna guía menciona.

# Cómo resuelve npm un nombre, según sus docs

La documentación del registro lo dice sin ambigüedad:

> *"The registry URL used is determined by the scope of the package."*
>
> *"If no scope is specified, the default registry is used."*
>
> — [npm — registry](https://docs.npmjs.com/cli/v11/using-npm/registry)

Y la de `npm install` completa la regla para los nombres con scope:

> *"The package will be downloaded from the registry associated with the specified scope."*
>
> *"If no registry is associated with the given scope the default registry is assumed."*

Lo que resulta de juntar las tres frases:

| Nombre | Registro que se consulta |
| - | - |
| `@miorg/utils` **con** `@miorg:registry=` en `.npmrc` | El registro mapeado |
| `@miorg/utils` **sin** mapeo | <mark style="background: #FF5582A6;">El registro **por defecto** (npmjs.com)</mark> |
| `internal-utils` (sin scope) | <mark style="background: #FF5582A6;">Siempre el registro por defecto</mark> |

<mark style="background: #8000E1A6;">Las dos últimas filas son el ataque entero</mark>: si una organización instala un paquete interno cuyo nombre no está registrado en el registro público, y ese nombre no está mapeado a su registro privado, cualquiera que registre ese nombre públicamente decide qué código se descarga.

# El "arreglo" que no está documentado como arreglo

El consejo universal es "usad scopes". Verificado contra la documentación de npm el 2026-12-21, el estado real es más incómodo:

> [!warning]+ npm no documenta el scope como frontera de seguridad
> **Ninguna** de las páginas de npm (scope, npmrc, registry, npm-install) usa el término *dependency confusion*, ni presenta el *scope pinning* como su mitigación. Lo que sí dicen de los scopes:
>
> - *"Each npm user/organization has their own scope, and only you can add packages in your scope."* — control sobre **quién publica en tu scope del registro público**, no sobre a qué registro resuelve un cliente.
> - Son *"a good way to signal official packages for organizations"* — <mark style="background: #FFB8EBA6;">señalización, no control de acceso</mark>.
> - *"Scopes have a many-to-one relationship with registries… a scope only ever points to one registry."*
>
> O sea: el scope ayuda porque permite **mapear** ese scope a tu registro, pero el mapeo es lo que protege, no el scope. Y el mapeo solo existe si alguien escribió la línea. Es una inferencia razonable, no una afirmación de npm, y conviene presentarla así en un reporte.

La línea que de verdad cierra el vector:

```ini
@myscope:registry=https://mycustomregistry.example.org
//mycustomregistry.example.org/:_authToken=MYTOKEN1
```

Y una nota de las docs de `.npmrc` que importa para entender por qué el token va junto al registro: los ajustes de autenticación *"must all be scoped to a specific registry"*, lo que *"ensures that `npm` will never send credentials to the wrong host"*. <mark style="background: #ADCCFFA6;">Es la misma idea aplicada a credenciales: el cliente no sabe a quién le habla salvo que se lo digas</mark>.

> [!important]+ El punto ciego que queda incluso con scopes
> **Un nombre sin scope nunca consulta un registro privado.** Da igual cuántos `@scope:registry` tengas: `internal-utils` va al registro por defecto siempre. Por eso la auditoría no consiste en "¿usan scopes?" sino en **listar todas las dependencias sin scope y comprobar cuáles no existen públicamente**.

# Cómo se busca sin publicar nada

La parte reportable se hace entera sin tocar ningún registro:

1. **Conseguir la lista de dependencias.** No hace falta acceso al repo: salen del bundle publicado. Un `package.json` filtrado, un `/_next/static/chunks/` con los nombres de módulos, o un source map con `sources` ([[29 - Recon de JavaScript]] y [[04 - Metodología y arsenal para frameworks SSR]]).
2. **Separar las que no tienen scope** — son las candidatas.
3. **Comprobar cuáles no existen en el registro público**: una petición `GET https://registry.npmjs.org/<nombre>` que devuelva `404` significa que el nombre está libre.
4. **Buscar la configuración**: si encuentras un `.npmrc` publicado (pasa más de lo que parece) o un lockfile, ya sabes a qué registro resuelve cada cosa.

> [!tip]+ El matiz del lockfile
> Las docs de npm señalan que, cuando el lockfile se creó con un registro personalizado, *"packages will be installed from that registry even after you change to another registry"*. <mark style="background: #FFB86CA6;">Un lockfile con URLs del registro privado protege contra el vector</mark> — y su ausencia, o un lockfile que apunta al registro público para un paquete con pinta de interno, es exactamente la señal que buscas.


> [!tip]+ El hermano: cuando el nombre **sí** estuvo registrado
> La dependency confusion explota un nombre que nunca se registró. Hay una variante que explota uno que se registró y **volvió a quedar libre** tras un renombrado de organización, con el agravante de que el paquete sí existe, tiene reputación y acumula descargas reales. Se trata en [[07 - Repo jacking - reclamación de namespaces abandonados]], con las cifras medidas en el Terraform Registry y en Packagist.

Esos cuatro pasos son la fase de dependencias del [[09 - Playbook de supply chain web|playbook]], que encadena además con el repo jacking.

# El equivalente en otros ecosistemas (verificado)

El patrón es del cliente de paquetes, no de npm. Lo interesante es que **cada proyecto lo trata de forma distinta en su documentación**, y eso cambia cómo se redacta el reporte.

## pip: es el único que lo nombra

Mientras npm no usa el término, pip sí — y describe el mecanismo exacto:

> *"Base URL of the Python Package Index"* (`--index-url`) frente a *"Extra URLs of package indexes to use in addition to --index-url"* (`--extra-index-url`)
>
> <mark style="background: #FF5582A6;">*"There is no priority in the locations that are searched."*</mark> — se consultan **todos** los índices y se elige *"the 'best' match for the requirements (in terms of version number…)"*
>
> — [pip install](https://pip.pypa.io/en/stable/cli/pip_install/)

Esas dos frases juntas **son el ataque**: <mark style="background: #8000E1A6;">no gana el índice privado, gana la versión más alta</mark>. Publicar `internal-utils 99.0.0` en PyPI basta para que pip lo prefiera a la `1.2.3` del índice interno, sin ninguna ambigüedad de orden que explotar.

Y pip lo advierte, aunque en un sitio raro:

> *"Using the `--extra-index-url` option to search for packages which are not in the main repository (for example, private packages) is unsafe."*
>
> *"This is a class of security issue known as dependency confusion"*

> [!warning]+ Dónde está (y dónde no está) ese aviso
> La advertencia vive en el **ejemplo 10** de la página, *"Install from alternative package repositories"*. **Las descripciones de las opciones no la llevan**, y la página [Secure installs](https://pip.pypa.io/en/stable/topics/secure-installs/) no menciona `--extra-index-url`, ni la prioridad de índices, ni dependency confusion — sus mitigaciones son `--require-hashes` y `--only-binary :all:`.
>
> O sea que <mark style="background: #FFB8EBA6;">quien lee la documentación de la opción que va a usar no ve el aviso</mark>. Es un dato útil para el reporte: la configuración insegura es la que la documentación enseña en su descripción.
>
> La conclusión operativa: la mitigación en Python **no** es `--extra-index-url` a un índice privado. Es `--index-url` a un índice que haga de proxy de PyPI, o fijar hashes.

## Maven: sí se puede forzar, y está documentado

> *"You can force Maven to use a single repository by having it mirror all repository requests."*
>
> — [Maven, mirror settings](https://maven.apache.org/guides/mini/guide-mirror-settings.html)

Se consigue con `<mirrorOf>*</mirrorOf>`, con la condición que el propio documento pone: *"The repository must contain all of the desired artifacts, or be able to proxy the requests."* Detalles que importan al auditar un `settings.xml`:

| Elemento | Comportamiento documentado |
| - | - |
| `<mirrorOf>` | *"The `id` of the repository that this is a mirror of"* |
| Varios mirrors | *"Maven will not aggregate the mirrors but simply picks the first match"* |
| `*` | *"matches all repo ids"* |
| `external:*` | *"matches all repositories except those using localhost or file based repositories"* |
| `!repo1` | Exclusión combinable con comodín |

<mark style="background: #FFB8EBA6;">Una trampa de sintaxis que el propio documento señala</mark>: `<mirrorOf>!repo1, *</mirrorOf>` —con espacio— *"will not mirror anything"*, mientras que `!repo1,*` sin espacio *"will mirror everything but repo1"*. Un espacio decide si la protección existe.

**Maven no nombra dependency confusion ni la cadena de suministro** en ninguna de estas páginas.

## NuGet: lo vende como seguridad, sin nombrar el ataque

Es el mecanismo más estricto de los cuatro:

> *"Package Source Mapping is a tool that can be used to improve your supply chain security."*
>
> *"With Package Source Mapping, you can filter, per package, which source(s) NuGet will search."*
>
> El problema que ataca: *"it may not be deterministic which source the package will be downloaded from."*
>
> — [Microsoft, Package Source Mapping](https://learn.microsoft.com/en-us/nuget/consume-packages/package-source-mapping)

```xml
<packageSources>
  <clear />
  <add key="nuget.org" value="https://api.nuget.org/v3/index.json" />
  <add key="contoso.com" value="https://contoso.com/packages/" />
</packageSources>
<packageSourceMapping>
  <packageSource key="nuget.org">
    <package pattern="*" />
  </packageSource>
  <packageSource key="contoso.com">
    <package pattern="Contoso.*" />
    <package pattern="NuGet.Common" />
  </packageSource>
</packageSourceMapping>
```

La regla es que *"all requested packages must map to one or more sources"*, **incluidas las transitivas**, y gana el patrón más específico. Pero tiene cuatro agujeros que la propia documentación enumera, y son justo donde hay que mirar en una auditoría:

| Agujero documentado | Consecuencia |
| - | - |
| *"When the requested package already exists in the global packages folder, no source look-up will happen and the mappings will be ignored."* | <mark style="background: #FF5582A6;">Una caché local envenenada se usa sin comprobar el mapeo</mark> |
| *"applies only when NuGet downloads packages during restore, install, and update operations"* | Otras operaciones no están cubiertas |
| El tooling antiguo *"will ignore the Package Source Mapping configuration"* | La protección depende de la versión del cliente |
| `dotnet package add` manda peticiones *"to all configured sources, including public ones"* | El nombre interno se filtra al índice público al añadir un paquete |

**Dependency confusion no aparece nombrado** en la página; la única referencia a ataques es el genérico *"against attacks"*.

## Go: el checksum no cubre esto

| Variable | Definición documentada |
| - | - |
| `GOPRIVATE` | *"list of glob patterns of module path prefixes that should be considered private. Acts as a default value for GONOPROXY and GONOSUMDB"* |
| `GONOPROXY` | Prefijos que *"should not be downloaded from a proxy"* |
| `GONOSUMDB` | Prefijos que *"should not be checked using the public checksum database, sum.golang.org"* |
| `GOPROXY` | Por defecto `https://proxy.golang.org,direct`; prueba cada proxy en orden y **solo cae al siguiente con 404 o 410** |

> [!important]+ Lo que la base de checksums **no** hace
> Si el hash no coincide, *"the go command reports a security error and does not install the file"*. <mark style="background: #8000E1A6;">Eso protege el **contenido** de una versión ya registrada, no la **identidad** de la ruta</mark>: la documentación no afirma en ningún punto que `sum.golang.org` impida que se elija un módulo público distinto para una ruta. Decir lo contrario sería una inferencia, no una cita.
>
> Y para la ambigüedad: *"If no modules provide the package or if two or more modules provide the package, the go command reports an error"* — Go falla en vez de elegir, que es lo opuesto a lo que hace pip.

> [!danger]+ No publiques el paquete
> El paso 5 natural —registrar el nombre y esperar a que alguien lo descargue— es publicar código ejecutable en un registro público, y lo descargará gente que no es parte del test. **No se hace salvo autorización explícita y por escrito del programa.** Lo reportable es el nombre libre más la evidencia de que la organización lo consume. Si el programa quiere la prueba, que te la pida.

## Fuentes

- [npm — scope](https://docs.npmjs.com/cli/v11/using-npm/scope) · [npmrc](https://docs.npmjs.com/cli/v11/configuring-npm/npmrc) · [registry](https://docs.npmjs.com/cli/v11/using-npm/registry) · [npm install](https://docs.npmjs.com/cli/v11/commands/npm-install) — **todas las citas verbatim y las reglas de resolución**. Verificado el 2026-12-21: ninguna de estas páginas menciona *dependency confusion* ni presenta el scope como mitigación de seguridad
- [pip install](https://pip.pypa.io/en/stable/cli/pip_install/) — las definiciones de `--index-url` y `--extra-index-url`, la frase *"There is no priority in the locations that are searched"* con la selección por versión, y el aviso de dependency confusion del ejemplo 10. [Secure installs](https://pip.pypa.io/en/stable/topics/secure-installs/) — verificado que **no** menciona el problema
- [Maven — mirror settings](https://maven.apache.org/guides/mini/guide-mirror-settings.html) y [settings.xml](https://maven.apache.org/settings.html) — el forzado con `<mirrorOf>*</mirrorOf>`, los comodines, la trampa del espacio en `!repo1, *`, y verificado que **no** nombran dependency confusion
- [Microsoft — Package Source Mapping](https://learn.microsoft.com/en-us/nuget/consume-packages/package-source-mapping) — el encuadre como *"supply chain security"*, la sintaxis XML verbatim, la regla de las transitivas y los **cuatro agujeros documentados**; verificado que no nombra el ataque
- [Go — Modules Reference](https://go.dev/ref/mod) — `GOPRIVATE`/`GONOPROXY`/`GONOSUMDB` verbatim, el fallback de `GOPROXY` solo con 404/410, el error ante ambigüedad, y que la base de checksums **no** se documenta como protección frente a sustitución de ruta
- Verificado todo el 2026-12-22. **No verificado**: el escrito original de Alex Birsan (2021) que publicó la clase — Medium devuelve `403` a la recuperación automática, así que las cifras de bounty y la lista de empresas que circulan **no se reproducen** aquí
