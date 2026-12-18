---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - TLS
Descripción: "POODLE (*Padding Oracle On Downgraded Legacy Encryption*) y BEAST (*Browser Exploit Against SSL/TLS*) son dos padding oracles concretos contra el modo CBC en SSL 3.0 y TLS 1.0"
Fecha de actualización: 2026-12-18
Nota previa: "[[03 - Padding Oracle Attacks]]"
Nota siguiente: "[[05 - Bleichenbacher y DROWN]]"
Area: "[[HTTPs-TLS.base|HTTPs/TLS]]"
---

**POODLE** (*Padding Oracle On Downgraded Legacy Encryption*) y **BEAST** (*Browser Exploit Against SSL/TLS*) son dos [[03 - Padding Oracle Attacks|padding oracles]] concretos contra el modo `CBC` en **SSL 3.0** y **TLS 1.0**. Ambos permiten a un `man-in-the-middle` <mark style="background: #FFB86CA6;">descifrar tráfico y robar datos confidenciales como credenciales o cookies de sesión</mark>, pero requieren interceptar el tráfico y forzar al cliente a emitir peticiones concretas (típicamente con JavaScript en el navegador de la víctima).

# El padding de SSL 3.0, la raíz del fallo

El esquema de padding de SSL 3.0 es débil por diseño:

- El **último byte** indica la longitud del padding (sin contarse a sí mismo).
- El **resto** de bytes de padding pueden tener **cualquier valor**.

```text
Bloque de 8 bytes · plaintext DE AD BE EF (4 bytes) → 4 de padding
   DE AD BE EF 00 00 00 03
                └──┬──┘  └─ longitud (3, sin contar el byte de longitud)
              bytes arbitrarios (no se validan)
```

<mark style="background: #FFB86CA6;">Que esos bytes no se validen es exactamente lo que POODLE explota</mark>: el servidor solo comprueba el byte de longitud, no el contenido del padding.

# POODLE (2014): rompió SSL 3.0 por completo

El atacante fuerza a la víctima a enviar una petición cuyo último bloque es **todo padding** — así conoce su último byte (es el tamaño). Intercepta el cifrado y manipula ese bloque:

- Si el cambio altera la longitud de padding percibida → el servidor calcula mal el `MAC` → **error de MAC**.
- Si el padding sigue siendo válido → **sin error de MAC**.

Ese error/no-error es el oráculo: igual que en el padding oracle de libro, <mark style="background: #FFB8EBA6;">filtra un byte del resultado intermedio de CBC</mark> y, byte a byte, descifra el bloque. La "downgrade" del nombre es clave: aunque el servidor soporte TLS moderno, el atacante **fuerza la caída a SSL 3.0** manipulando el handshake (ver [[10 - Downgrade Attacks|Downgrade Attacks]]).

> [!info] POODLE también golpeó a TLS (CVE-2014-8730)
> Poco después se descubrió que ciertas implementaciones (F5, A10) **no validaban** los bytes de padding ni siquiera en TLS 1.0–1.2, haciéndolas vulnerables a POODLE aunque SSL 3.0 estuviese desactivado. Moraleja: POODLE no es solo "un problema de SSLv3", es un problema de **implementación** de la validación de padding.

# BEAST (2011): el IV predecible de TLS 1.0

BEAST explota que en TLS 1.0 el **IV** de cada registro CBC es el último bloque cifrado del registro anterior — **predecible** por el atacante. Con un plaintext parcialmente conocido, el atacante inyecta caracteres para que <mark style="background: #FFB8EBA6;">en cada bloque solo quede **un byte** desconocido</mark> y lo fuerza por fuerza bruta (256 intentos), no el bloque entero.

<mark style="background: #FF5582A6;">En la práctica BEAST es difícil</mark>: necesita ejecutar en el navegador de la víctima y **saltarse la Same-Origin Policy** para inyectar el plaintext elegido, lo que exige un ataque adicional. Su riesgo real siempre fue menor que el de POODLE.


# Zombie POODLE y GOLDENDOODLE (2019): el muerto que no lo estaba

Aquí está el hueco que deja el material clásico. POODLE se da por cerrado porque SSL 3.0 murió — pero el problema nunca fue SSL 3.0, <mark style="background: #ADCCFFA6;">fue **validar mal el padding CBC**</mark>, y eso se puede hacer igual de mal en TLS 1.2. Craig Young lo demostró en **Black Hat Asia, marzo de 2019** con dos ataques y una herramienta.

La distinción entre ambos es la del propio [[03 - Padding Oracle Attacks|padding oracle]] de libro, aplicada a dos señales distintas:

| | **Zombie POODLE** | **GOLDENDOODLE** |
| - | - | - |
| Oráculo | Validez del **MAC** observable | Validez del **padding** observable |
| Qué distingue el atacante | Si el MAC cuadró o no, pese a padding válido | Si el padding cuadró o no |
| Técnica base | POODLE sobre TLS 1.2 | <mark style="background: #FFB8EBA6;">La técnica de **Vaudenay 2002** sin más, contra stacks modernos</mark> |

Lo importante no son los nombres, es la consecuencia: <mark style="background: #FF5582A6;">un servidor con un grado A en SSL Labs, sin SSLv3 y con TLS 1.2, puede seguir teniendo un padding oracle explotable si usa un cipher CBC</mark>. El culpable suele ser un middlebox —balanceador, terminador TLS, WAF— no el servidor de aplicación.

## `padcheck`: la herramienta, y qué hace exactamente

`padcheck` (Tripwire, BSD-2-Clause; deriva de una herramienta de Adam Langley de 2014) es el escáner de referencia. Su README describe el principio con precisión: *"This tool tests how a server responds to various CBC padding errors"*, y el criterio de hallazgo es la **falta de uniformidad**: *"If the server responds differently to certain types of errors, an attacker may be able to construct a padding oracle for use in an adaptive chosen ciphertext attack."*

Manda cinco registros TLS deliberadamente malformados y compara las respuestas:

| # | Caso de prueba |
| - | - |
| 1 | Invalid MAC with Valid Padding (0-length pad) |
| 2 | Missing MAC with Incomplete Padding (255-length pad) |
| 3 | Valid MAC with Inconsistent Padding (SSLv3 style padding) |
| 4 | Missing MAC with Valid Padding (Entire record is padding) |
| 5 | Invalid MAC with Valid Padding (0-length record) |

```shell-session
# Un host
$ padcheck hostname

# Una lista, con control de concurrencia y de confirmación
$ padcheck -hosts hostnames.txt -workerCount 32 -iterations 3 -v 2

# Vía Docker, sin compilar Go
$ docker run --rm -it padcheck hostname
```

| Flag | Qué hace |
| - | - |
| `-hosts <fichero>` | Lista de hosts a consultar |
| `-iterations <n>` | Iteraciones para **confirmar** el oráculo (por defecto **3**). <mark style="background: #FFB8EBA6;">Es la defensa contra falsos positivos por ruido de red</mark> |
| `-workerCount <n>` | Workers para listas (por defecto 32) |
| `-keylog <fichero>` | Export de NSS key log, necesario para descifrar pcaps |
| `-v <n>` | Verbosidad, 1 a 5 |

La salida nombra el oráculo concreto, el cipher y la versión:

```text
Hostname (ip:443) is VULNERABLE with a Observable MAC Validity (Zombie POODLE)
oracle when using cipher 0xc027 with TLS 0x0303. The fingerprint is 6867b5
```

Dos detalles de lectura que importan: `0xc027` es un cipher suite **CBC** (de ahí el hallazgo) y `0x0303` es **TLS 1.2** — no un protocolo obsoleto. El `fingerprint` es un hash de las respuestas del servidor, y el README precisa su uso: *"primarily … for correlating similar vulnerabilities within a specific environment"*, es decir, <mark style="background: #8000E1A6;">sirve para agrupar qué equipos comparten el mismo middlebox vulnerable</mark>, no para identificar el producto.

> [!warning]+ Qué no he podido verificar contra fuente primaria
> Circulan dos datos que **no** he confirmado: el **CVE-2019-6485** asignado al parche de Citrix, y unas cifras de escaneo de ~2.000 sitios del top millón de Alexa vulnerables a Zombie POODLE y ~1.000 a GOLDENDOODLE. Proceden de resúmenes de terceros; la entrada original de Tripwire que los contenía <mark style="background: #FF5582A6;">ya no existe</mark> (redirige a un índice de blog de Fortra tras la adquisición). Cítalos con esa cautela o verifícalos antes de ponerlos en un informe.
>
> Tampoco `testssl.sh` tiene, en su manpage, una comprobación específica de Zombie POODLE o GOLDENDOODLE: lo más cercano es `-L, --lucky13`, que es otro oráculo CBC distinto (por timing). Para estos dos, la herramienta es `padcheck`.

**La remediación es la misma que la de toda esta familia, y es categórica**: no intentes validar el padding en tiempo constante —es extraordinariamente difícil de hacer bien, como demostró el [[05 - Bleichenbacher y DROWN|Marvin Attack]] con el lado asimétrico—. <mark style="background: #FF5582A6;">Desactiva los cipher suites CBC</mark> y quédate con AEAD (`GCM`, `ChaCha20-Poly1305`). En TLS 1.3 el problema no existe porque CBC no está en el protocolo.
# Comparativa

| | POODLE | BEAST |
| - | - | - |
| Año | 2014 | 2011 |
| Objetivo | SSL 3.0 (y TLS con CVE-2014-8730) | TLS 1.0 (CBC) |
| Causa | Padding no validado + oráculo de MAC | IV CBC predecible |
| Requisito extra | Forzar downgrade a SSLv3 | Bypass de Same-Origin Policy |
| Practicidad | Alta (rompió SSLv3) | Baja / teórica |
| **Sucesor vivo** | **Zombie POODLE** y **GOLDENDOODLE** (2019), sobre TLS 1.2 | LUCKY13 (oráculo CBC por timing) |

<mark style="background: #FF5582A6;">La fila que importa es la última</mark>: ambas columnas tienen sucesor moderno, así que "POODLE y BEAST son históricos" es cierto de los **ataques originales** y falso de la **clase** de fallo.

# Detección y herramientas

El material de HTB usa **TLS-Breaker** (colección de exploits TLS en Java) para probar POODLE:

```shell-session
$ java -jar apps/poodle-1.0.1.jar -connect target.htb:443
# ... Vulnerability status: VULNERABILITY_POSSIBLE   → soporta SSLv3, explotable
# ... Vulnerability status: NOT_VULNERABLE           → rechaza el handshake SSLv3
```

En un pentest real, sin embargo, <mark style="background: #FF5582A6;">no lanzas el exploit: **detectas la configuración**</mark>. La forma profesional y rápida es con `testssl.sh` / `sslscan` / `nmap`, que marcan directamente si el servidor admite SSLv3 o TLS 1.0 con CBC (ver [[11 - Detección, testeo y hardening de TLS]]):

```shell-session
$ testssl.sh --poodle --beast target.htb
$ nmap --script ssl-enum-ciphers -p 443 target.htb   # lista versiones y ciphers
```

> [!success] Estado en 2026 y prevención
> Los **ataques originales** son históricos: SSL 3.0 está desactivado en todas partes y los navegadores mitigaron BEAST con *1/n-1 record splitting*; TLS 1.1 introdujo IVs explícitos para cerrarlo. El hallazgo moderno no es "explotable por POODLE" sino <mark style="background: #FF5582A6;">"el servidor todavía acepta SSLv3 / TLS 1.0"</mark>, un incumplimiento de baseline que se reporta y se corrige desactivando esas versiones:
> ```text
> # Apache
> SSLProtocol all -SSLv3 -TLSv1 -TLSv1.1
> ```
> Curiosidad: tras BEAST se recomendó `RC4` como mitigación… y `RC4` resultó también roto ([[09 - Primitivas criptográficas inseguras|ver primitivas inseguras]]). Nunca hay atajos en cripto.

## Referencias

- [Google — This POODLE bites (2014)](https://www.openssl.org/~bodo/ssl-poodle.pdf)
- [Duong & Rizzo — BEAST](https://vnhacker.blogspot.com/2011/09/beast.html)
- [TLS-Breaker (GitHub)](https://github.com/tls-attacker/TLS-Breaker)
- [padcheck (Tripwire)](https://github.com/Tripwire/padcheck) — los cinco casos de prueba, los flags y el formato de salida citados arriba salen de su README; investigación original de Craig Young, Black Hat Asia marzo 2019
- [TLS-Padding-Oracles (RUB-NDS)](https://github.com/RUB-NDS/TLS-Padding-Oracles) — el trabajo académico paralelo del grupo de Bochum sobre la misma familia
