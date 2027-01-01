---
tags:
  - Web/Red-Team
  - Common-Applications
  - Pentesting/Explotacion
Descripción: "Keycloak y los proveedores de identidad autogestionados: el objetivo de mayor valor del catálogo y por qué comprometerlo no se parece a nada anterior"
Fecha de actualización: 2026-12-14
Nota previa: "[[05 - Plataformas de datos e IA - Jupyter, Airflow y modelos autoalojados]]"
Nota siguiente: "[[07 - Telemetría expuesta - Prometheus, exporters y pprof]]"
Area: "[[Common Applications.base|Common Applications]]"
---

Cierra el catálogo el objetivo de mayor valor de todos, y por un motivo cualitativamente distinto. <mark style="background: #FFB86CA6;">Comprometer un proveedor de identidad no da acceso a un sistema: da la capacidad de **ser cualquier usuario** en todos los sistemas que confían en él</mark>, de forma criptográficamente válida y sin tocar ninguno de ellos.

No hay escalada posterior porque no hace falta. Es el final de la cadena.

# Keycloak

<mark style="background: #ADCCFFA6;">Keycloak es el proveedor de identidad open source de referencia</mark> (Red Hat / CNCF): implementa [[15 - OpenID Connect (OIDC) - de OAuth a la identidad federada|OIDC]], [[07 - Introducción a OAuth 2.0|OAuth 2.0]] y [[11 - Introducción a SAML|SAML 2.0]], y actúa como punto único de autenticación para las aplicaciones de la organización.

```shell-session
# La configuración OIDC es pública por diseño: versión indirecta y endpoints
$ curl -s https://sso.inlanefreight.local/realms/master/.well-known/openid-configuration | jq

# Las claves públicas de firma del realm
$ curl -s https://sso.inlanefreight.local/realms/master/protocol/openid-connect/certs | jq

# ¿Qué realms existen? El nombre es necesario y a menudo adivinable
$ for r in master internal corp employees customers dev staging; do
    printf '%-12s ' "$r"; curl -s -o /dev/null -w '%{http_code}\n' "https://sso.inlanefreight.local/realms/$r"
  done
```

| Superficie | Detalle |
| - | - |
| `/realms/<r>/.well-known/openid-configuration` | <mark style="background: #8000E1A6;">Público por diseño: todos los endpoints del realm</mark> |
| `/realms/<r>/protocol/openid-connect/certs` | Claves públicas de firma (JWKS) |
| `/admin/` | Consola de administración |
| `/admin/realms/...` | API de administración |
| Credenciales iniciales | `admin:admin` en la guía de inicio y en las imágenes de contenedor |
| Registro de cuentas | Si el realm lo permite, cuenta propia dentro del perímetro de confianza |

> [!important]+
> El detalle de enumeración que más tiempo ahorra: <mark style="background: #FFB8EBA6;">**el nombre del realm es parte de la ruta y hace falta para todo**</mark>. Sin él no se puede ni empezar, y Keycloak no lo filtra.
>
> De dónde sale en la práctica: de la **redirección de la propia aplicación** que lo usa. Cualquier aplicación protegida por Keycloak redirige a `/realms/<nombre>/protocol/openid-connect/auth?client_id=...` en cuanto se pide una página autenticada — así que un `curl -I` a la aplicación entrega el nombre del realm y, de regalo, el `client_id`. Es más fiable y más rápido que adivinar.

## Lo que importa de la configuración

Con una cuenta en el realm, o con acceso de lectura a la consola, estas son las propiedades que deciden si hay hallazgo:

| Propiedad | Por qué importa |
| - | - |
| `redirect_uris` del cliente | <mark style="background: #FF5582A6;">Comodines o rutas abiertas → [[08 - Robo de tokens de acceso OAuth\|robo del código de autorización]]</mark> |
| Tipo de cliente (público/confidencial) | Un cliente público sin PKCE es interceptable |
| Flujos habilitados | `implicit` o `direct grant` activos son configuración heredada y peligrosa |
| *Service accounts* | Clientes con cuenta propia y sus roles |
| *Identity providers* federados | Confianza con otros IdP: la cadena continúa |
| *Mappers* de protocolo | Qué claims se emiten, y si alguno es controlable por el usuario |

<mark style="background: #8000E1A6;">El `redirect_uri` con comodín es, de lejos, el hallazgo más frecuente</mark>: un `https://app.inlanefreight.local/*` permite devolver el código de autorización a cualquier ruta de ese host, lo que convierte cualquier open redirect o XSS en la aplicación en toma de control de cuenta. Es configuración, no CVE, y está en la mayoría de los Keycloak que se auditan.

## Las CVEs que han importado

| CVE | Qué es |
| - | - |
| **CVE-2023-6134** | XSS almacenado en la consola de administración |
| **CVE-2023-0264** | Bypass de autenticación en el flujo de *direct grant* con OTP |
| **CVE-2022-1245** | Escalada de privilegios entre realms |
| **CVE-2020-1718** | Falta de invalidación de sesión al reiniciar la cuenta de administración |

El patrón de esta lista es instructivo y conviene señalarlo: <mark style="background: #FFB8EBA6;">casi ninguna es una ejecución de código</mark>. Son fallos de autorización, de aislamiento entre realms y de los flujos de autenticación — exactamente las categorías que importan en un IdP, donde el impacto no se mide en shells sino en identidades suplantables.

# Qué se puede hacer con la administración

Con acceso administrativo al realm, y en orden de ruido:

1. **Leer la configuración de cada cliente** y los usuarios. Es el objetivo del informe.
2. **Exportar las claves privadas de firma del realm** por la API de administración: a partir de ahí se pueden **emitir tokens válidos** para cualquier usuario y cualquier cliente, sin volver a tocar Keycloak. <mark style="background: #FF5582A6;">Es la persistencia definitiva y sobrevive a cualquier rotación de contraseñas</mark>.
3. **Añadir un *identity provider* propio** o un *mapper* que inyecte un rol: puerta trasera silenciosa en el flujo de autenticación.
4. **Impersonar** a un usuario, que es una función de administración documentada y de un solo clic.

> [!danger]+
> El punto 2 cambia la naturaleza del compromiso y hay que tratarlo con el cuidado correspondiente. Con la clave privada de firma de un realm, <mark style="background: #8000E1A6;">la remediación no es cambiar contraseñas: es **rotar las claves del realm**</mark> y forzar la reemisión de todos los tokens, lo que implica desconectar a todos los usuarios de todas las aplicaciones.
>
> En un engagement, extraer esa clave se documenta y se demuestra —porque es el impacto real y es lo que justifica la criticidad—, pero firmar un token con ella para suplantar a alguien concreto requiere autorización explícita: es acceso efectivo a sistemas que pueden estar fuera del alcance, con una identidad que no es la tuya.

# Telemetría

Keycloak tiene dos registros y la distinción importa: <mark style="background: #ADCCFFA6;">los **eventos de usuario** (logins, fallos, registros) están **desactivados por defecto**</mark>, y los **eventos de administración** (cambios de configuración) también. Hay que activarlos por realm en la consola, y su retención por defecto es limitada.

| Acción | Queda registrada |
| - | - |
| Login y fallo de login | Solo con eventos de usuario activados |
| Cambio de configuración de un cliente | Solo con eventos de administración activados |
| Impersonación | Evento de administración, con el actor y el objetivo |
| Exportación de claves del realm | Evento de administración |
| Consulta de la configuración OIDC pública | <mark style="background: #FFB8EBA6;">Nada: es un endpoint público</mark> |

La conclusión para ambos lados es la misma que en [[02 - Detección y evasión en Jenkins|Jenkins]]: la instrumentación existe, está apagada, y nadie lo sabe hasta que hace falta.

> [!important]+ Para el informe
> 1. **Activar los eventos de usuario y de administración** y exportarlos. Es la recomendación de mayor valor y de menor coste: una casilla por realm.
> 2. **`redirect_uris` exactas, sin comodines.** El hallazgo más común y el más fácil de cerrar.
> 3. **PKCE obligatorio** en todos los clientes públicos, y deshabilitar los flujos `implicit` y `direct grant` donde no hagan falta.
> 4. **No exponer `/admin/` a Internet**, y 2FA obligatorio para los administradores del realm.
> 5. **Rotación periódica de las claves de firma**, que además limita el valor de una clave filtrada en el pasado.
>
> La 2 y la 3 son las que de verdad cambian la postura: cierran la clase entera de robo de código de autorización, que es por donde se compromete un IdP sin necesidad de ninguna vulnerabilidad.

Con esto cierra el catálogo. La cara defensiva de todo el tema: [[Endurecimiento de aplicaciones]].

> [!info]+ Fuentes
> - [Keycloak — Server administration guide](https://www.keycloak.org/docs/latest/server_admin/) (realms, clientes, `redirect_uris`, impersonación y gestión de claves) y [Securing applications](https://www.keycloak.org/docs/latest/securing_apps/) · [Admin REST API](https://www.keycloak.org/docs-api/latest/rest-api/).
> - [Keycloak — Configuring auditing to track events](https://www.keycloak.org/docs/latest/server_admin/#configuring-auditing-to-track-events), que documenta que los eventos de usuario y de administración están desactivados por defecto.
> - [Keycloak — Security vulnerabilities](https://www.keycloak.org/security) para CVE-2023-6134, CVE-2023-0264, CVE-2022-1245 y CVE-2020-1718.
> - [RFC 8414 — OAuth 2.0 Authorization Server Metadata](https://www.rfc-editor.org/rfc/rfc8414) y [OpenID Connect Discovery](https://openid.net/specs/openid-connect-discovery-1_0.html) para `.well-known/openid-configuration` · [RFC 7636 — PKCE](https://www.rfc-editor.org/rfc/rfc7636).
> - Consultado 2026-12-14.
