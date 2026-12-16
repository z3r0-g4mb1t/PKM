---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Recon
Descripción: "Qué vhost sirve Apache o Nginx cuando el Host no casa con ninguno, por qué eso genera todo el ruido del fuzzing y cómo se cierra"
Fecha de actualización: 2026-12-15
Nota previa: "[[07 - Certificate Transparency logs]]"
Nota siguiente: "[[09 - Fingerprinting web]]"
Area: "[[Reconocimiento Web.base|Reconocimiento Web]]"
---
El DNS lleva el tráfico a una IP. A partir de ahí decide el **servidor web**, y lo hace con un solo dato: la cabecera `Host`. <mark style="background: #ADCCFFA6;">Un `Virtual Host` es la configuración que permite servir sitios distintos desde la misma IP y puerto, distinguiéndolos por ese nombre</mark>.

La parte que importa para el recon no es qué es un vhost, sino **qué hace el servidor cuando el `Host` que envías no casa con ninguno**. Esa regla es el origen de todo el ruido del fuzzing de vhosts y de los falsos positivos que lo acompañan.

# El conmutador

1. El cliente abre la conexión TCP contra la IP.
2. Envía la petición con `Host: www.example.com`.
3. El servidor compara ese valor con los nombres configurados (`ServerName`/`ServerAlias` en Apache, `server_name` en Nginx).
4. Sirve el `DocumentRoot` del vhost que casa — o, si ninguno casa, **el vhost por defecto**.

```xml
<VirtualHost *:80>
    ServerName www.example1.com
    DocumentRoot /var/www/example1
</VirtualHost>

<VirtualHost *:80>
    ServerName www.example2.org
    DocumentRoot /var/www/example2
</VirtualHost>
```

<mark style="background: #FFB86CA6;">La misma IP devuelve sitios completamente distintos según el nombre que envíes</mark>, y no solo subdominios: pueden ser dominios sin relación entre sí, como en el ejemplo.

# La regla del vhost por defecto, con la fuente delante

Esta es la mecánica que explica por qué un barrido ingenuo "encuentra" miles de vhosts. Cada servidor la documenta:

| Servidor | Qué hace con un `Host` que no casa |
| - | - |
| **Apache** | *"If no matching `ServerName` or `ServerAlias` is found in the set of virtual hosts containing the most specific matching IP address and port combination, then **the first listed virtual host** that matches that will be used"* |
| **Nginx** | *"If its value does not match any server name, or the request does not contain this header field at all, then nginx will route the request to the default server for this port"* — y *"the default server is the first one"* salvo que se marque otro con `default_server` |

<mark style="background: #FF5582A6;">Las dos implementaciones hacen lo mismo: sirven el **primero de la lista**</mark>. De ahí que el fuzzing de vhost devuelva `200` para cualquier nombre inventado, y de ahí que establecer la línea base sea obligatorio y no un refinamiento.

Dos matices que se pasan por alto:

- En Nginx, *"the default server is a property of the listen port and not of the server name"*. <mark style="background: #FFB8EBA6;">Puede haber un vhost por defecto distinto en el 80 y en el 443</mark>, así que la línea base se calcula **por puerto**, no por host.
- En Apache, si la petición no casa con ningún `<VirtualHost>` en absoluto, *"is handled by the global server configuration, regardless of the hostname or ServerName"*. La configuración global es entonces el fondo de saco, y su `DocumentRoot` suele ser el que nadie revisa.

> [!success]+ Cómo se cierra, y por qué te interesa reconocerlo
> Nginx tiene la contramedida canónica, y verla en un objetivo te dice que hay alguien competente detrás:
> ```nginx
> server {
>     listen      80 default_server;
>     server_name "";
>     return      444;
> }
> ```
> *"Here, the server name is set to an empty string that will match requests without the `Host` header field, and a special nginx's non-standard code 444 is returned that closes the connection."* Y <mark style="background: #FFB8EBA6;">desde la versión 0.8.48 el `server_name ""` es el valor por defecto</mark>, así que se puede omitir.
>
> El `444` no es un código HTTP: nginx cierra la conexión sin responder nada. Si tu fuzzer reporta "connection reset" en masa contra un objetivo y respuestas normales contra el nombre correcto, no está fallando la red: es este patrón, y significa que los vhosts no declarados no van a aparecer por fuerza bruta.

# VHost ≠ subdominio

| | **Subdominio** | **Virtual Host** |
| - | - | - |
| Relación con DNS | Tiene registro `A`/`CNAME` propio | Puede **no** tener registro |
| Cómo se descubre | Resolviendo nombres (DNS, CT, pasivo) | Fuzzeando la cabecera `Host` contra una IP |
| Visibilidad | Público si resuelve | Puede ser interno u oculto |

<mark style="background: #FF5582A6;">Ahí está lo jugoso: muchos servidores sirven vhosts que no están en DNS</mark> —*staging*, paneles, entornos internos— y la enumeración por DNS **nunca** los encuentra. Solo aparecen enviando el `Host` correcto a la IP.

Para acceder a uno que descubras sin registro DNS, lo mapeas en tu `hosts` local:

```text
10.129.42.190   forum.inlanefreight.htb
```

# Tipos de virtual hosting

- **Name-based**: distingue solo por el `Host`. El habitual. Con HTTPS se apoya en **SNI**, que envía el nombre en claro durante el handshake TLS — y con **ECH** (ya desplegado en Cloudflare) ese nombre viaja cifrado y deja de verse en el tráfico. Al fuzzear por HTTPS necesitarás `-k`, porque el certificado del vhost por defecto no casará con el `Host` que inyectas.
- **IP-based**: una IP por sitio. No depende del `Host` y aísla mejor, pero consume direcciones.
- **Port-based**: cada sitio en un puerto distinto de la misma IP.

> [!important]+ En HTTP/2 y HTTP/3 el nombre ya no viaja en `Host`
> Viaja en el pseudo-encabezado **`:authority`**, y la RFC 9113 es explícita: *"Clients that generate HTTP/2 requests directly MUST use the `:authority` pseudo-header field to convey authority information"* y *"Clients MUST NOT generate a request with a `Host` header field that differs from the `:authority` pseudo-header field"*.
>
> Lo que de verdad importa para el recon es lo que pasa cuando **sí** difieren, porque es un clásico de la discrepancia entre capas:
> - El servidor *"SHOULD treat a request as malformed if it contains a `Host` header field that identifies an entity that differs from the entity in the `:authority` pseudo-header field"*. <mark style="background: #FF5582A6;">**SHOULD**, no MUST</mark> — es decir, la especificación permite que un servidor conforme acepte los dos valores en conflicto.
> - Y un intermediario que tenga que generar un `Host` al bajar a HTTP/1.1 *"MUST use the value from the `:authority` pseudo-header field as the value of the `Host` field"*, reemplazando el existente *"to avoid potential vulnerabilities in HTTP routing"*.
>
> Esa frase final de la RFC es el resumen del problema: si el *front-end* enruta por un valor y el *back-end* por el otro, hay desincronización de enrutado. Es la raíz de buena parte del [[06 - Introducción a HTTP Request Smuggling|request smuggling]] moderno, y la razón de que al fuzzear con cliente HTTP/2 haya que comprobar **cuál de los dos campos** está poniendo tu herramienta.

# Descubrimiento

```shell-session
$ gobuster vhost -u http://inlanefreight.htb:81 \
  -w /usr/share/seclists/Discovery/DNS/subdomains-top1million-110000.txt \
  --append-domain

Found: forum.inlanefreight.htb:81 Status: 200 [Size: 100]
```

- `--append-domain`: concatena el dominio base a cada palabra para formar el `Host` completo. Sin él, envías nombres planos.
- `-k`: ignora errores de certificado, necesario en HTTPS por lo dicho arriba.
- `-t` / `-o`: hilos y fichero de salida.

El procedimiento completo —cómo calcular la línea base por puerto, qué filtro usar cuando el vhost por defecto es de tamaño variable y cuándo fuzzear contra el origen en vez del CDN— está en [[20 - Fuzzing de vhosts y subdominios]].

> [!info]+ Fuentes
> - [Apache httpd 2.4 — Name-based Virtual Host Support](https://httpd.apache.org/docs/2.4/vhosts/name-based.html) (vhost por defecto, comportamiento sin coincidencia)
> - [nginx — How nginx processes a request](https://nginx.org/en/docs/http/request_processing.html) (`default_server` como propiedad del puerto, `server_name ""` y el código 444)
> - [RFC 9113 §8.3.1 — Request Pseudo-Header Fields](https://www.rfc-editor.org/rfc/rfc9113.html#section-8.3.1) (`:authority` frente a `Host`, requisitos de cliente, servidor e intermediario)

Con el inventario de hosts y vhosts hecho, toca caracterizar qué corre en cada uno: el [[09 - Fingerprinting web]].
