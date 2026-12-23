---
tags:
  - Web/Red-Team
  - Common-Applications
  - Pentesting/Explotacion
Descripción: "Argo CD, Harbor, Rancher, Nexus y Artifactory: el eslabón donde comprometer una cuenta compromete todo lo que se despliega después"
Fecha de actualización: 2026-12-14
Nota previa: "[[03 - Servidores de aplicaciones Java legacy]]"
Nota siguiente: "[[05 - Plataformas de datos e IA - Jupyter, Airflow y modelos autoalojados]]"
Area: "[[Common Applications.base|Common Applications]]"
---

Esta familia es la de mayor impacto de todo el catálogo, y la razón es estructural: <mark style="background: #FFB86CA6;">son los sistemas que deciden **qué código se ejecuta en producción**</mark>. Comprometer un registro de contenedores o una herramienta de despliegue continuo no da un servidor — da la capacidad de poner código en todos los servidores, de forma legítima, firmada por el propio proceso de la organización.

Es la misma lógica que hace de [[00 - Descubrimiento y enumeración de GitLab|GitLab]] y [[00 - Descubrimiento y enumeración de Jenkins|Jenkins]] objetivos prioritarios, un paso más abajo en la cadena.

> [!info]+ Esta nota ataca las **herramientas** de la cadena de suministro
> Argo CD y Harbor son objetivos en sí: servicios con interfaz y API que se enumeran y explotan. El otro ángulo —atacar **lo que la organización consume** sin tocar ninguna de sus herramientas— está en [[00 - Introducción a la supply chain web|Supply chain web]]: resolución de paquetes, inyección en workflows y abuso de features del edge.

# Argo CD

<mark style="background: #ADCCFFA6;">Argo CD implementa GitOps: vigila un repositorio Git y sincroniza el estado del clúster de Kubernetes con lo que ese repositorio declara</mark>. Para hacerlo tiene credenciales de administración sobre el clúster y credenciales de lectura sobre los repositorios.

```shell-session
# Identificación y versión
$ curl -sk https://argocd.inlanefreight.local/api/version | jq
{"Version":"v2.9.3+6eba5be","BuildDate":"..."}

# Con token: aplicaciones, clústeres y repositorios configurados
$ curl -sk -H "Authorization: Bearer $T" https://argocd/api/v1/applications | jq -r '.items[].metadata.name'
$ curl -sk -H "Authorization: Bearer $T" https://argocd/api/v1/clusters | jq -r '.items[].server'
$ curl -sk -H "Authorization: Bearer $T" https://argocd/api/v1/repositories | jq -r '.items[].repo'
```

| Vector | Detalle |
| - | - |
| `/api/version` | <mark style="background: #8000E1A6;">Versión exacta sin autenticar</mark>, de serie |
| Contraseña inicial de `admin` | El nombre del pod del servidor en versiones ≤ 1.8; después, un secreto de Kubernetes |
| **CVE-2022-29165** | Bypass de autenticación mediante un token JWT con la firma omitida |
| **CVE-2022-24348** | Path traversal en Helm → lectura de secretos de otras aplicaciones |
| Permisos del proyecto | Un usuario con permiso sobre una aplicación puede a veces alcanzar otras |

> [!important]+
> El vector que no es una CVE y es el más importante: <mark style="background: #FF5582A6;">quien puede escribir en el repositorio que Argo CD vigila, despliega en el clúster</mark>. No hace falta tocar Argo CD en absoluto. Un *commit* que añade un `initContainer` con una imagen controlada, o que monta un `hostPath`, se sincroniza solo y se ejecuta con los permisos del clúster.
>
> Eso convierte el acceso de escritura a un repositorio de manifiestos —que suele tener permisos más laxos que el repositorio de código, porque "solo son ficheros YAML"— en ejecución de código en producción. La enumeración de `/api/v1/repositories` existe precisamente para encontrar cuál es ese repositorio.

# Harbor y los registros de contenedores

<mark style="background: #ADCCFFA6;">Harbor es un registro de imágenes de contenedor autoalojado</mark>, con escaneo de vulnerabilidades y control de acceso. El equivalente autogestionado de Docker Hub o ECR.

```shell-session
$ curl -s https://harbor.inlanefreight.local/api/v2.0/systeminfo | jq '{version:.harbor_version, auth:.auth_mode, selfreg:.self_registration}'

# Proyectos públicos: visibles sin autenticar por diseño
$ curl -s "https://harbor.inlanefreight.local/api/v2.0/projects?public=true" | jq -r '.[].name'

# La API del registro OCI, debajo de Harbor
$ curl -s https://harbor.inlanefreight.local/v2/_catalog | jq
```

| Vector | Detalle |
| - | - |
| Credenciales por defecto | `admin:Harbor12345`, la de la documentación de instalación |
| **CVE-2022-46463** | <mark style="background: #FF5582A6;">Bypass de control de acceso: permite leer imágenes de proyectos privados sin autorización</mark> |
| Proyectos públicos | Visibles sin autenticar; a menudo contienen imágenes internas por descuido |
| Registro abierto | `self_registration` activo permite crearse una cuenta |

El valor está **dentro de las imágenes**, y aquí está el *cómo* que falta en la mayoría del material:

```shell-session
# Bajar una imagen y leer sus capas sin ejecutarla
$ skopeo copy docker://harbor/proyecto/app:latest dir:./img && ls ./img

# Lo que de verdad importa: la configuración, con las variables de entorno
$ cat ./img/*.json | jq '.config.Env, .history[].created_by' 2>/dev/null

# Secretos en capas intermedias, incluidos los borrados en capas posteriores
$ trufflehog docker --image harbor/proyecto/app:latest --only-verified
```

<mark style="background: #FFB8EBA6;">El `.config.Env` del manifiesto contiene las variables de entorno que se hornearon en la imagen</mark>, y el `history[].created_by` muestra los comandos de cada capa del `Dockerfile` — incluido el `ARG` con el token que alguien pasó durante la construcción. Un fichero borrado con `RUN rm` en una capa posterior **sigue estando** en la capa donde se creó: ese es el fallo de comprensión que produce la mayoría de las filtraciones en imágenes.

# Rancher

Plataforma de gestión de múltiples clústeres de Kubernetes. Su propiedad decisiva: <mark style="background: #8000E1A6;">un Rancher comprometido es acceso administrativo a **todos** los clústeres que gestiona</mark>, no a uno. Credenciales por defecto `admin:admin` en instalaciones antiguas, y la versión en `/v3/settings/server-version` sin autenticar.

# Nexus y Artifactory

Los dos registros de artefactos de referencia (Maven, npm, PyPI, Docker, y todo lo demás). <mark style="background: #FFB86CA6;">Lo que contienen es cada dependencia que la organización compila dentro de su software</mark>.

| | Nexus Repository | Artifactory |
| - | - | - |
| Credenciales por defecto | `admin:admin123` (y la generada en `admin.password` en 3.17+) | `admin:password` |
| Puerto | 8081 | 8081 / 8082 |
| CVE destacada | **CVE-2019-7238** (RCE sin autenticar, 3.x < 3.14.0) y **CVE-2020-10199/10204** (inyección EL) | Varias de control de acceso |
| Repos anónimos | Lectura anónima activa por defecto en Nexus | Configurable |

El ataque de más impacto no es el RCE: es <mark style="background: #FF5582A6;">**publicar** un artefacto con el nombre de una dependencia interna</mark>. Con permiso de escritura sobre un repositorio alojado, un paquete con el nombre de una librería interna de la organización y una versión superior entra en la siguiente compilación de todo el que dependa de ella. Es *dependency confusion* desde dentro, y no requiere ninguna vulnerabilidad.

# Telemetría

Esta familia está mejor instrumentada que la media, porque opera en entornos donde alguien ya se preocupó de ello: Argo CD emite eventos de Kubernetes por cada sincronización y los registra en su propio log; Harbor lleva un registro de auditoría con cada *push* y *pull*; Nexus y Artifactory registran el acceso a cada artefacto.

Lo que **no** se ve bien es lo que importa: <mark style="background: #ADCCFFA6;">un *pull* de una imagen es la operación más frecuente del sistema</mark> —miles al día— así que descargar una imagen para peinarla en busca de secretos es indistinguible de la operación normal. Y un *commit* en el repositorio de manifiestos seguido de una sincronización de Argo CD es, literalmente, el flujo de trabajo que el sistema existe para ejecutar.

> [!important]+ Para el informe
> 1. **Credenciales por defecto**: `Harbor12345`, `admin123`, `admin:admin`. Es el primer intento en los cinco productos.
> 2. **Revisión obligatoria de los cambios en el repositorio de manifiestos**, con los mismos controles que el código. Es el hueco más grande y el menos vigilado.
> 3. **Desactivar la lectura anónima** en Nexus y los proyectos públicos innecesarios en Harbor.
> 4. **Escaneo de secretos en el pipeline de construcción de imágenes**, no solo en el repositorio de código: lo que entra por `ARG` acaba en la capa.
> 5. **Namespaces reservados** en los registros de paquetes para los nombres internos, que cierra la confusión de dependencias.

Siguiente: [[05 - Plataformas de datos e IA - Jupyter, Airflow y modelos autoalojados|las plataformas de datos e IA]].

> [!info]+ Fuentes
> - [Argo CD — API y seguridad](https://argo-cd.readthedocs.io/en/stable/operator-manual/security/), [CVE-2022-29165](https://github.com/argoproj/argo-cd/security/advisories/GHSA-r642-gv9p-2wjj) y [CVE-2022-24348](https://github.com/argoproj/argo-cd/security/advisories/GHSA-2m7h-86qq-fp4v).
> - [Harbor — API v2.0](https://goharbor.io/docs/latest/build-customize-contribute/configure-swagger/) e [instalación, con la contraseña por defecto](https://goharbor.io/docs/latest/install-config/configure-yml-file/) · [CVE-2022-46463](https://github.com/goharbor/harbor/security/advisories).
> - [OCI Distribution Specification](https://github.com/opencontainers/distribution-spec/blob/main/spec.md) para `/v2/_catalog` · [Image Specification — config y history](https://github.com/opencontainers/image-spec/blob/main/config.md), que documenta que cada capa persiste con independencia de las posteriores.
> - [Sonatype — Nexus security advisories](https://support.sonatype.com/hc/en-us/sections/203012668-Security-Advisories) para CVE-2019-7238 y CVE-2020-10199.
> - [skopeo](https://github.com/containers/skopeo) · [trufflehog](https://github.com/trufflesecurity/trufflehog) (fuente `docker`).
> - Consultado 2026-12-14.
