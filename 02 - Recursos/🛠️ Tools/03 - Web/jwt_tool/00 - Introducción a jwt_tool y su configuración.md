---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Authentication
  - Tipo/Introduccion
Descripción: "Instalación de jwt_tool y el fichero jwtconf.ini que gobierna la mitad de sus ataques, con las claves que autogenera y el listener OOB"
Fecha de actualización: 2026-12-17
Nota previa:
Nota siguiente: "[[01 - Los modos de jwt_tool - análisis, escaneo y explotación]]"
Area: "[[jwt_tool.base|jwt_tool]]"
---

<mark style="background: #ADCCFFA6;">`jwt_tool` (Andy Tyler, *ticarpi*) es el cuchillo suizo de los JSON Web Token: decodifica, audita, crackea el secreto, forja tokens y ejecuta los ataques conocidos contra un endpoint vivo</mark>, todo desde una sola herramienta en Python. Es la referencia del sub-tema de [[01 - Introducción a JWT|JWT]] y no tiene competencia real: el resto de opciones son extensiones de Burp que cubren una parte.

Versión verificada: **`v2.3.0`**, con el último push al repositorio en **mayo de 2025**. No es una herramienta abandonada, pero sí una con un ritmo de desarrollo pausado — lo normal en una herramienta que cubre un estándar estable.

# Instalación

```shell-session
$ git clone https://github.com/ticarpi/jwt_tool && cd jwt_tool
$ python3 -m pip install -r requirements.txt
$ python3 jwt_tool.py -h
```

Las dependencias son `pycryptodomex`, `cryptography`, `requests` y `termcolor`. <mark style="background: #FFB8EBA6;">Conviene instalarlo en un `venv`</mark>: `pycryptodomex` convive mal con `pycrypto` si el sistema ya tiene el segundo, y el conflicto se manifiesta como un `ImportError` críptico sobre `Crypto.PublicKey`.

Para usarlo como comando, un alias ahorra escribir la ruta en cada invocación:

```shell-session
$ echo "alias jwt_tool='python3 $PWD/jwt_tool.py'" >> ~/.zshrc
```

# `jwtconf.ini`: lo que de verdad hay que entender

En la primera ejecución, `jwt_tool` crea un directorio de configuración y dentro un fichero `jwtconf.ini`. <mark style="background: #FF5582A6;">Media herramienta vive en ese fichero, y quien no lo abre nunca se queda sin la mitad de los ataques</mark> — la propia herramienta lo avisa al crearlo, pero el aviso pasa desapercibido entre la salida.

Lo que hace en ese primer arranque, leído del código fuente:

| Se genera | Para qué |
| - | - |
| `jwttool_custom_private_RSA.pem` y `jwttool_custom_public_RSA.pem` | Par RSA propio, para firmar tokens forjados con `RS256` |
| `jwttool_custom_private_EC.pem` y `jwttool_custom_public_EC.pem` | Par de curva elíptica, para los ataques `ES*` |
| `jwttool_custom_jwks.json` | <mark style="background: #FFB86CA6;">El JWKS que se sirve en los ataques de `jku`/`jwk`</mark>, construido con la clave pública de arriba |

No hay que generar nada a mano: los `openssl genpkey` que aparecen en muchos tutoriales son redundantes si usas `jwt_tool`, porque el par ya está ahí.

## Las secciones del fichero

```ini
[crypto]
pubkey = .../jwttool_custom_public_RSA.pem
privkey = .../jwttool_custom_private_RSA.pem
ecpubkey = .../jwttool_custom_public_EC.pem
ecprivkey = .../jwttool_custom_private_EC.pem
jwks = .../jwttool_custom_jwks.json

[customising]
useragent = Mozilla/5.0 (Windows NT 10.0; Win64; x64) jwt_tool
jwks_kid = jwt_tool

[services]
proxy = 127.0.0.1:8080
redir = True
jwksloc =
jwksdynamic = https://httpbin.org/base64/<tu JWKS en base64>
httplistener =

[input]
wordlist = jwt-common.txt
commonHeaders = common-headers.txt
commonPayloads = common-payloads.txt
```

Los cuatro valores que cambian el resultado de una auditoría:

**`httplistener`** — <mark style="background: #FF5582A6;">el más importante y el que casi nadie rellena</mark>. Es la URL base de un listener que puedas leer (Burp Collaborator, `interactsh`, un Request Bin). Con él puesto, los modos de escaneo prueban **interacciones fuera de banda**: inyectan `<listener>/RCE_in_kid` en el claim `kid` y `<listener>/inject_existing_<claim>` y `<listener>/inject_common_<claim>` en los claims del token, buscando SSRF e inyección a través de los sinks del backend. Sin él, la herramienta imprime literalmente *"External service interactions not tested - enter listener URL into 'jwtconf.ini' to try this option"* y <mark style="background: #8000E1A6;">se salta toda una clase de vulnerabilidad en silencio</mark>.

**`jwksloc`** — la URL donde alojas tu `jwttool_custom_jwks.json`. Es el valor que acaba en el claim `jku` del token forjado en el ataque `-X s`. Si lo dejas vacío, tienes que pasarlo en cada invocación con `-ju`.

**`jwksdynamic`** — el truco que evita montar servidor. Apunta a `https://httpbin.org/base64/<JWKS en base64>`, un endpoint que decodifica lo que le pongas en la ruta y lo devuelve: <mark style="background: #FFB8EBA6;">un alojamiento reflejado de tu JWKS sin desplegar nada</mark>. Útil para una prueba rápida, pero con dos advertencias: depende de un servicio de terceros que puede caer o cambiar, y hace pasar tu clave pública por una infraestructura ajena. En un engagement con cliente, aloja el JWKS en tu propio dominio.

**`jwks_kid`** — el `kid` que lleva tu JWKS, por defecto el literal `jwt_tool`. Importa más de lo que parece: si el servidor localiza la clave por el `kid` del header, el token forjado debe traer un `kid` que exista en tu JWKS. <mark style="background: #FFB86CA6;">Un ataque de `jku` que falla "sin motivo" suele ser un `kid` que no cuadra</mark>, no una defensa del servidor.

**`proxy` y `redir`** — por defecto `127.0.0.1:8080` y seguir redirecciones. Todo el tráfico de `jwt_tool` pasa por Burp sin configurar nada más, lo que es exactamente lo que se quiere durante una auditoría. En una instalación con Docker sobre host Windows, el propio comentario del fichero indica poner `host.docker.internal:8080`. Para una ejecución suelta sin proxy, `-np`.

> [!important]+ Primer paso en cualquier instalación nueva
> Ejecutar la herramienta una vez contra un token cualquiera para que genere la configuración, y acto seguido abrir `jwtconf.ini` y rellenar `httplistener`. Son dos minutos y son la diferencia entre un escaneo que prueba siete cosas y uno que prueba todas. El resto de valores por defecto son razonables.

> [!info]+ Fuentes
> - [`jwt_tool` (ticarpi)](https://github.com/ticarpi/jwt_tool) · [wiki de metodología de ataque](https://github.com/ticarpi/jwt_tool/wiki/Attack-Methodology)
> - Estructura de `jwtconf.ini`, nombres de los ficheros de clave autogenerados, valores por defecto (`jwks_kid = jwt_tool`, `proxy = 127.0.0.1:8080`) y rutas de interacción OOB (`/RCE_in_kid`, `/inject_existing_`, `/inject_common_`) leídos de `jwt_tool.py` en `master`, no de la documentación.
