---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - HTTP/Session-Puzzling
Descripción: "Aunque las variables de sesión se manejen bien, si el propio session ID es débil el atacante puede adivinar o forzar la sesión de otro usuario y secuestrar su cuenta"
Fecha de actualización: 2026-12-28
Nota previa: "[[12 - Introducción a Session Puzzling]]"
Nota siguiente: "[[14 - Variables de sesión compartidas - bypass de autenticación]]"
Area: "[[HTTP Misconfigurations.base|HTTP Misconfigurations]]"
---

Aunque las variables de sesión se manejen bien, si el **propio session ID** es débil el atacante puede <mark style="background: #FFB86CA6;">adivinar o forzar la sesión de otro usuario</mark> y secuestrar su cuenta. Un session ID seguro tiene que ser **largo** e **impredecible**. Esta nota ataca las dos formas de fallar: longitud insuficiente y aleatoriedad insuficiente.

# Session IDs cortos → fuerza bruta

OWASP marca un mínimo de **128 bits (16 bytes)** de longitud, **asumiendo** que son aleatorios. Pero la longitud no basta sin entropía real: un ID de, pongamos, 16 caracteres con 12 fijos deja solo <mark style="background: #FFB8EBA6;">4 caracteres efectivos</mark> — trivial de forzar. Ejemplo real: un login que responde con un `sessionID` de **4 caracteres** (minúsculas + dígitos).

```shell-session
# Generar el espacio completo de 4 chars con crunch
$ crunch 4 4 "abcdefghijklmnopqrstuvwxyz1234567890" -o wordlist.txt

# Fuzzear cookies de sesión: -b pone la cookie, -fc 302 filtra el "no logueado"
$ ffuf -u http://target/profile.php -b 'sessionID=FUZZ' -w wordlist.txt -fc 302 -t 10
a7sh   [Status: 200, Size: 2262]   ← sesión válida de otro usuario → secuestro
```

El ID `a7sh` pertenece a un usuario logueado (el admin); poniéndolo como cookie en Burp, <mark style="background: #FFB86CA6;">tomas su sesión</mark>. Con 36⁴ = 1.679.616 combinaciones, es cuestión de minutos.

> [!danger]+ El cálculo de "forzable" ha cambiado, y mucho
> La regla heredada es que un espacio de clave grande hace inviable la fuerza bruta. <mark style="background: #FF5582A6;">Esa intuición está calibrada para ~100 peticiones por segundo, y hoy el techo es otro</mark>:
>
> | Técnica | Throughput medido | 36⁴ (1,7 M) tarda |
> | - | - | - |
> | Fuerza bruta "normal" (~100 rps) | 100/s | ~4,7 horas |
> | Turbo Intruder sobre HTTP/1.1 | ~30.000/s | **~56 segundos** |
> | Turbo Intruder con el motor HTTP/3 | ~100.000/s desde un portátil | <mark style="background: #FFB86CA6;">**~17 segundos**</mark> |
>
> Consecuencia práctica para el informe: un session ID de 6 caracteres alfanuméricos (36⁶ ≈ 2.176 millones) seguía considerándose "suficiente" en muchas auditorías; a 100.000 rps son ~6 horas. <mark style="background: #8000E1A6;">El umbral de los 128 bits de OWASP no es conservadurismo: es el único margen que aguanta</mark>. Ver [[05 - Race conditions sobre HTTP-3|el motor HTTP/3 de Turbo Intruder]] y el truco de respuesta mínima (`HEAD` o `Range: bytes=-1`) que multiplica el ritmo.
>
> Y el reverso ético: a ese ritmo **tiras el servicio**. Para demostrar un ID débil en bug bounty no hace falta recorrer el espacio entero — basta con medir la entropía con Sequencer y mostrar unas pocas colisiones. Reporta el cálculo, no el barrido.

# Aleatoriedad insuficiente → entropía baja

Un ID puede ser largo y aun así **predecible** si tiene patrones (basado en timestamp, contador, `MD5(username)`, partes fijas). La aleatoriedad se mide en **entropía**; OWASP exige <mark style="background: #FFB8EBA6;">al menos **64 bits**</mark> (y 128 bits de longitud). Para medirla se usa **Burp Sequencer**:

1. Botón derecho en la petición de login → *Send to Sequencer*.
2. En la pestaña Sequencer, confirma que detecta la cookie de sesión (o define una ubicación custom) → *Start live capture*.
3. Espera a **≥1000** tokens y pulsa *Analyze*.

Si Burp estima, por ejemplo, **~14 bits** de entropía, es **gravemente insuficiente** — un atacante puede forzar sesiones activas. El **análisis por posición de carácter** revela qué posiciones no aportan entropía (caracteres fijos entre todos los IDs). <mark style="background: #FF5582A6;">En un engagement real, una entropía tan baja es un hallazgo de **severidad alta**</mark>.

> [!success] Estándar seguro (OWASP)
> - **Longitud**: ≥ 128 bits (16 bytes) de ID.
> - **Entropía**: ≥ 64 bits de aleatoriedad real.
> - **Fuente**: un **CSPRNG** (generador criptográficamente seguro), nunca `rand()`/`mt_rand()` ni timestamps.
> - **Rotación**: regenerar el ID **al autenticar** (previene session fixation).
> Los frameworks modernos (PHP 7+, Django, Rails, Express con `express-session` bien configurado) ya cumplen esto por defecto; los IDs débiles aparecen en **implementaciones custom o legacy**.

# Herramientas

| Herramienta | Uso |
| - | - |
| **Burp Sequencer** | Análisis estadístico de entropía y patrones de tokens |
| **crunch** | Generar el espacio de IDs cortos para fuerza bruta |
| **ffuf** | Fuzzear cookies de sesión (`-b 'sessionID=FUZZ'`) |
| **hashcat** | Si el ID es un hash de algo predecible, romperlo |

Esto se solapa con los [[10 - Ataques a tokens de sesión|ataques a tokens de sesión]] del módulo de autenticación (donde se cubren fixation, predicción y robo con más detalle). El resto del bloque vuelve al session puzzling puro: [[14 - Variables de sesión compartidas - bypass de autenticación|variables compartidas entre flujos]].

## Referencias

- [OWASP — Session Management Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Session_Management_Cheat_Sheet.html)
- [PortSwigger — Predictable session tokens](https://portswigger.net/web-security/authentication/other-mechanisms)

> [!example]+ Proyecto del catálogo
> Medir entropía solo demuestra que el token es débil; el [[20 - Auditor de predicción de tokens de sesión]] recupera el estado del PRNG (MT19937, LCG, semilla temporal) y predice el siguiente, que es lo que demuestra el ATO.
