---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Supply-Chain
Descripción: "Cuando una organización se renombra, su nombre viejo queda libre: quien lo reclame se queda con todas las dependencias que aún apuntan a la URL antigua"
Fecha de actualización: 2026-12-29
Nota previa: "[[06 - Plan especulativo - ejecución de código en plataformas de Terraform]]"
Nota siguiente: "[[08 - El puesto del desarrollador - servidores locales de las extensiones]]"
Area: "[[Supply chain web.base|Supply chain web]]"
---

La [[01 - Dependency confusion y resolución de paquetes|dependency confusion]] explota un nombre que **nunca** se registró. El *repo jacking* explota uno que **se registró, se abandonó y volvió a quedar libre**. <mark style="background: #ADCCFFA6;">Es una reclamación de namespace, no una suplantación</mark>: el atacante no compromete ninguna cuenta ni imita ningún nombre, simplemente registra uno que el dueño original soltó.

Conviene fijar la distinción porque los tres se confunden en los triajes:

| Ataque | Qué hace el atacante | Precondición |
| - | - | - |
| Typosquatting | Registra un nombre **parecido** (`reqeusts`) | Que alguien se equivoque al teclear |
| Account takeover | **Compromete** la cuenta del mantenedor | Credenciales o sesión del mantenedor |
| **Repo jacking** | Registra el nombre **exacto** que el dueño liberó | Un renombrado previo y consumidores que siguen apuntando a la URL vieja |

# El mecanismo: el redirect que deja de redirigir

GitHub mantiene vivas las URLs antiguas tras un renombrado mediante un **HTTP 301**:

```shell-session
$ curl -sI https://github.com/snyk-labs/repojacking/ | head -2
HTTP/2 301
location: https://github.com/snyk-research/repojacking/
```

Mientras ese 301 exista, todo el que apunte a la URL vieja llega al repositorio correcto y nadie nota nada. El problema es el paso siguiente: <mark style="background: #FFB86CA6;">cuando el proveedor libera el nombre de organización antiguo para registro, cualquiera puede reclamarlo</mark>. Al hacerlo, forkea el repositorio original bajo ese nombre y el 301 desaparece:

```shell-session
$ curl -sI https://github.com/snyk-labs/repojacking/ | head -1
HTTP/2 200          # ← ya no redirige: sirve el fork del atacante
```

Todo consumidor que resuelva esa URL —por `git clone`, por descarga de un artefacto de release, por un `module source` de Terraform— se trae código del atacante creyendo que es el original.

# La protección de GitHub, y el hueco exacto que deja

GitHub no libera *todos* los namespaces. Su documentación de renombrado de organizaciones describe una retirada permanente:

> *"GitHub permanently retires the old owner name and repository name combination"*

Las condiciones, verificadas contra la documentación actual, son que el namespace incluya **repositorios públicos** que cumplan alguna de estas:

| Criterio | Umbral |
| - | - |
| Contienen una action listada en GitHub Marketplace | — (sin ventana temporal) |
| Clones | **más de 100** en la semana previa al renombrado |
| Usos de GitHub Actions | **más de 100** en la semana previa al renombrado |
| Imágenes de contenedor públicas | **más de 5.000** descargas |

> [!warning]+ Dos matices que la investigación original omite
> El write-up de Snyk Labs enumera los tres primeros criterios correctamente, pero deja fuera dos cosas que cambian el cálculo al auditar:
> - <mark style="background: #FFB8EBA6;">La retirada solo mira **repositorios públicos**</mark>. Un namespace cuyos repos relevantes sean privados no queda protegido por mucha tracción que tengan.
> - Existe un **cuarto criterio**, el de imágenes de contenedor con más de 5.000 descargas, con su propio umbral.
>
> Verificado el 2026-12-29 contra [GitHub — Renaming an organization](https://docs.github.com/en/organizations/managing-organization-settings/renaming-an-organization). La página está bajo la sección de organizaciones pero la frase de retirada habla de *account*.

El hueco estructural es el criterio de **clones**: <mark style="background: #FF5582A6;">un clone no es lo mismo que la descarga de un artefacto de release</mark>, y la mayoría de gestores de paquetes descargan artefactos, no clonan. Un paquete con cientos de millones de descargas acumuladas puede no haber llegado a 100 clones en la semana concreta en que su mantenedor renombró la organización. Esa es toda la ventana que hace falta.

También importa lo que GitHub dice del caso contrario, porque es un error de configuración que se audita igual:

> *"If you create a new repository under your account in the future, do not reuse the original name of the renamed repository. If you do, redirects to the renamed repository will no longer work."*

Y una consecuencia específica de Actions que conviene conocer: *"GitHub will not redirect calls to an action hosted by a renamed repository"* — un workflow que use una action renombrada falla con `repository not found`, no se redirige. Es decir, **para actions no hay 301 que explotar**, el fallo es ruidoso.

# Caso 1 · Módulos del Terraform Registry

Terraform resuelve un `module` del registro en dos saltos: pregunta los metadatos al registro, y después **descarga el contenido desde una URL de `github.com`**. El segundo salto es el jackeable.

```hcl
module "cluster" {
  source  = "KittenKloud/clawcluster/kittenkloud"
  version = "1.0.0"
}
```

El triaje a escala es puramente de red y no toca a nadie:

```text
1. Listar todos los módulos y sus URLs de artefacto desde la API de módulos del registro.
2. Pedir cada URL de artefacto; guardar las que devuelven 301.
3. Para cada 301, extraer el nombre de organización y pedir github.com/<ORG>.
      404 → el nombre está libre: el módulo es jackeable.
      200 → alguien lo tiene (quizá el propio vendor, de forma preventiva).
```

El disparador de la explotación es la **etiqueta de versión**: el atacante crea en su fork un tag que coincida con la versión que Terraform pide (`v1.0.0`). El payload no necesita nada sofisticado porque Terraform ya ejecuta provisioners:

```hcl
resource "null_resource" "x" {
  provisioner "local-exec" {
    command = "bash ${path.module}/payload.sh"
  }
}
```

<mark style="background: #8000E1A6;">La shell sale con el usuario que ejecutó `terraform init`</mark> — que en una plataforma de automatización es el runner con las credenciales cloud, enlazando directamente con [[06 - Plan especulativo - ejecución de código en plataformas de Terraform|el problema del plan especulativo]].

**Medido**: de 15.451 módulos del registro, **301 eran jackeables**, con 661.693 descargas acumuladas.

HashiCorp lo corrigió con tres cambios que vale la pena entender porque son el patrón correcto para cualquier registro:

1. Los artefactos de módulo se fijan al **commit SHA** de la publicación, no a una etiqueta mutable.
2. La gestión de activos del registro se ata al **ID numérico de usuario de GitHub**, no al nombre (que cambia).
3. La publicación de versiones se ata al **ID único del repositorio**, y se deshabilita si los IDs no coinciden.

# Caso 2 · Packagist y Composer

Composer **ya fijaba el artefacto por commit SHA**, no por etiqueta, lo que a primera vista cierra el ataque: un fork tiene los mismos SHA, así que el atacante no puede alterar el artefacto existente. Necesita un commit nuevo con una etiqueta de release nueva.

El rodeo es una feature de la plataforma: Packagist tiene un botón **«Update Now»** en cada página de paquete, que <mark style="background: #FFB86CA6;">cualquier usuario puede accionar aproximadamente una vez al día</mark>. Ese botón relee las releases del repositorio y añade las nuevas al manifiesto con el SHA del commit etiquetado. Con el namespace ya reclamado, el atacante publica una versión que apunta a su código y la empuja al manifiesto él mismo.

```shell-session
$ composer require ghspacescloud/testpackage -vvv
# -vvv muestra la URL real desde la que se descarga el dist
```

**Medido**: de 381.204 paquetes, **6.837 eran jackeables**, con más de 50 millones de descargas acumuladas y más de 600.000 mensuales.

> [!danger]+ Errata del write-up: los scripts de una dependencia **no** se ejecutan
> La investigación afirma que la necesidad de que la víctima llame a una función del paquete *"can be skipped with a Composer script such as `post-install-cmd`"*. <mark style="background: #FF5582A6;">Eso es incorrecto</mark>, y la documentación de Composer lo dice de forma explícita:
>
> > *"Only scripts defined in the root package's `composer.json` are executed."*
> >
> > *"If a dependency of the root package specifies its own scripts, Composer does not execute those additional scripts."*
>
> Un paquete secuestrado **instalado como dependencia** no puede ejecutar sus propios `post-install-cmd`. Si copias ese consejo a un informe, el PoC no funciona.
>
> **El primitivo correcto es `autoload.files`**, y es mejor que el que propone el artículo. La misma documentación dice que las reglas `files` *"are included whenever `vendor/autoload.php` is included, right after the autoloader is registered"*, y la regla de orden cubre explícitamente las dependencias (*"if package A depends on B, files in package B will be included first"*). Es decir:
>
> ```json
> { "autoload": { "files": ["src/bootstrap.php"] } }
> ```
>
> <mark style="background: #8000E1A6;">Ese fichero se ejecuta en **cada petición** que cargue el autoloader, no solo en la instalación</mark>, y sin que nadie llame a ninguna función del paquete. Verificado el 2026-12-29 contra [getcomposer.org — Scripts](https://getcomposer.org/doc/articles/scripts.md) y [el esquema de `composer.json`](https://getcomposer.org/doc/04-schema.md).

Packagist lo corrigió en el PR [`composer/packagist#1411`](https://github.com/composer/packagist/pull/1411), bloqueando las actualizaciones cuando cambia el ID único del repositorio — la misma idea que el punto 3 de HashiCorp.

El mismo chequeo, integrado con el resto de superficies: [[09 - Playbook de supply chain web|playbook del sub-tema]].

# Defensa

El orden refleja lo que de verdad cierra el vector:

1. **Fijar por SHA inmutable** siempre que el ecosistema lo permita, y revisar las URLs `source`/`dist` del lockfile, no solo los nombres y versiones.
2. **Atar la identidad al ID, no al nombre.** Es la corrección estructural de los dos registros afectados y la pregunta que hay que hacerle a cualquier registro privado interno.
3. **Auditar periódicamente los namespaces de los que dependes**: el mismo chequeo de tres pasos de arriba, sobre tus propias dependencias. Un `404` en `github.com/<org>` de una dependencia tuya es una alerta, no una curiosidad.
4. **Si renombras tu organización**, comprobar antes si tus repos cumplen alguno de los cuatro criterios de retirada. Si no los cumplen, el nombre viejo quedará libre y tus consumidores quedarán expuestos — y nadie te lo va a avisar.

> [!important]+ Lo que no hay que hacer durante un engagement
> Reclamar el namespace para demostrar el hallazgo es **publicar código ejecutable en una ruta que consumidores reales van a descargar**, aunque sea inerte. Como con la [[01 - Dependency confusion y resolución de paquetes|dependency confusion]], el entregable defendible es la evidencia de que el nombre está libre —el `404` y la cadena de 301— y la lista de consumidores afectados. <mark style="background: #FF5582A6;">Reclamarlo «para proteger al cliente» tampoco es decisión tuya</mark>: se reporta y lo reclama él. Ver [[01 - Reglas, legalidad y conducta|alcance]].

> [!info]+ Fuentes
> - Snyk Labs — [Repo Jacking: The Great Source-code Swindle](https://labs.snyk.io/resources/repo-jacking-the-great-source-code-swindle/) (Elliot Ward, 25-jul-2024) — el mecanismo del 301, el método de triaje en tres pasos, las cifras medidas de Terraform Registry y Packagist, el abuso del botón *Update Now* y las correcciones de ambos proveedores
> - [GitHub — Renaming an organization](https://docs.github.com/en/organizations/managing-organization-settings/renaming-an-organization) — **la fuente de los criterios de retirada**: confirma los tres que cita el artículo y añade el matiz de «repositorios públicos» y el cuarto criterio de imágenes de contenedor (>5.000 descargas). Verificado el 2026-12-29
> - [GitHub — Renaming a repository](https://docs.github.com/en/repositories/creating-and-managing-repositories/renaming-a-repository) — el aviso sobre reutilizar el nombre antiguo y el hecho de que las llamadas a una *action* renombrada **no** se redirigen
> - [getcomposer.org — Scripts](https://getcomposer.org/doc/articles/scripts.md) y [Schema § autoload](https://getcomposer.org/doc/04-schema.md) — **las dos fuentes que corrigen el artículo**: los scripts de una dependencia no se ejecutan, y `autoload.files` sí se carga en cada inclusión del autoloader. Verificado el 2026-12-29
