---
tags:
  - Redes
  - Protocolos
  - Linux
Descripción: "SSH de 0: las tres capas del protocolo, verificación de host key (TOFU), auth por clave, agent forwarding, Terrapin, y por qué es un vector de pivoting"
Fecha de actualización: 2026-11-28
Area: "[[Protocolos de red.base|Protocolos de red]]"
---
---

<mark style="background: #ADCCFFA6;">`SSH` (*Secure Shell*) es el protocolo criptográfico estándar para administrar sistemas en remoto sobre una red insegura</mark>. Sustituyó a `telnet` y a las [[R-services|r-services]] precisamente porque **cifra** toda la sesión y autentica al servidor. Escucha en **`TCP/22`** y su implementación dominante es **OpenSSH** (config del servidor en `/etc/ssh/sshd_config`).

# Las tres capas de SSH-2

SSH-2 ([RFC 4251-4254](https://datatracker.ietf.org/doc/html/rfc4251)) se compone de tres capas apiladas, y entenderlas explica dónde se audita y dónde se abusa:

1. **Capa de transporte** — negocia el cifrado, autentica al **servidor** (host key) y establece una clave de sesión vía *key exchange* (Diffie-Hellman). Da confidencialidad e integridad.
2. **Capa de autenticación de usuario** — el cliente demuestra quién es (contraseña, clave, etc.).
3. **Capa de conexión** — multiplexa **canales** sobre la sesión cifrada: una shell, un `exec`, una transferencia `sftp`, o un **túnel** de port forwarding. Una sola conexión SSH puede llevar todos a la vez.

## El handshake, paso a paso

1. Intercambio de versiones (`SSH-2.0-OpenSSH_9.6`).
2. **Key exchange**: acuerdan una clave de sesión efímera (DH/ECDH) — da *forward secrecy*.
3. **Host key**: el servidor firma con su clave privada; el cliente verifica la pública contra su `known_hosts`.
4. Negociación de cifrados/MAC.
5. **Autenticación** del usuario.

<mark style="background: #FF5582A6;">SSH-1 es inseguro y obsoleto</mark>; todo debe ser SSH-2. Los algoritmos débiles (KEX, host-key, ciphers, MAC) se auditan con `ssh-audit`.

## Verificación de host key: TOFU y su riesgo

La seguridad de SSH frente a MITM depende de que el cliente **reconozca** la host key del servidor. El modelo es **TOFU** (*Trust On First Use*): la primera vez, el cliente muestra el *fingerprint* y el usuario lo acepta a ciegas (guardándolo en `known_hosts`). <mark style="background: #FFB8EBA6;">Si un atacante está en medio en esa primera conexión y el usuario acepta sin verificar, el MITM funciona</mark>. Las conexiones siguientes sí detectan el cambio de clave (aviso de "REMOTE HOST IDENTIFICATION HAS CHANGED").

# Métodos de autenticación

| Método | Descripción |
| - | - |
| `password` | Usuario + contraseña. Fuerza bruta posible. |
| `publickey` | Par de claves; la privada **nunca viaja**. El más seguro. |
| `keyboard-interactive` | Challenge-response (a veces MFA). |
| `host-based` | Confianza entre hosts (poco común). |
| `GSSAPI` | Kerberos/AD. |

<mark style="background: #ADCCFFA6;">En `publickey`, el cliente **firma** un reto con su clave privada y el servidor verifica la firma contra la pública de `~/.ssh/authorized_keys`</mark>. Por eso una clave privada filtrada (buckets, repos, backups) = acceso directo sin tocar la contraseña.

# Agent forwarding: comodidad peligrosa

El **ssh-agent** guarda las claves descifradas en memoria para no reintroducir la passphrase. Con **agent forwarding** (`ssh -A`), ese agente se expone al host remoto para poder saltar a un tercero. El riesgo senior: <mark style="background: #FFB86CA6;">si el host intermedio está comprometido, su root puede usar tu agente reenviado para autenticarse en tu nombre hacia otros servidores</mark> (el socket `SSH_AUTH_SOCK` es abusable). Es una vía de movimiento lateral regalada — por eso se desaconseja `-A` hacia hosts no confiados.

# Terrapin: el ataque moderno al handshake

> [!info]+ CVE-2023-48795 (Terrapin)
> Ataque de **truncamiento de prefijo** sobre el handshake SSH: un MITM activo puede eliminar mensajes al inicio de la sesión manipulando los números de secuencia, **degradando** la seguridad negociada (p. ej. desactivando contramedidas contra ataques de *keystroke timing*). Afecta a los modos `chacha20-poly1305@openssh.com` y CBC con Encrypt-then-MAC. Mitigación: OpenSSH 9.6+ con el *strict key exchange*. No da RCE, pero recuérdalo al auditar algoritmos.

# Túneles: la razón por la que SSH es un vector

SSH multiplexa **port forwarding** (local `-L`, remoto `-R`, dinámico/SOCKS `-D`) sobre el canal cifrado. <mark style="background: #8000E1A6;">Eso convierte un simple acceso SSH en un pivote hacia redes internas</mark> — el fundamento del [[02 - Local y dynamic port forwarding con SSH|pivoting con SSH]].

# Relevancia ofensiva

SSH es objetivo de fuerza bruta (si permite `password`), de reutilización de claves privadas filtradas, de abuso de agent forwarding, y de auditoría de algoritmos. La enumeración (`ssh-audit`, métodos de auth) se trata junto a Rsync y R-services en [[15 - Gestión remota Linux]].

> [!info]+ Fuentes
> - [RFC 4251-4254](https://datatracker.ietf.org/doc/html/rfc4251) (arquitectura SSH-2), [CVE-2023-48795](https://nvd.nist.gov/vuln/detail/CVE-2023-48795) (Terrapin), `man sshd_config`.
