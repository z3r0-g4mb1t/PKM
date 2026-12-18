---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - TLS
Descripción: "El intercambio de claves ya migró a X25519MLKEM768 en la mayoría del tráfico real, pero la autenticación sigue siendo clásica: esa asimetría es lo que hay que saber reportar"
Fecha de actualización: 2026-12-18
Nota previa: "[[12 - Encrypted ClientHello (ECH)]]"
Nota siguiente: ""
Area: "[[HTTPs-TLS.base|HTTPs/TLS]]"
---

La migración post-cuántica de TLS dejó de ser un tema de conferencia y es despliegue en producción. <mark style="background: #ADCCFFA6;">Pero migró **una mitad** del protocolo</mark>, y entender cuál —y por qué la otra no— es la diferencia entre escribir "el servidor no soporta criptografía post-cuántica, severidad media" (que no significa nada) y un hallazgo defendible.

# Por qué ahora: harvest now, decrypt later

El ataque no requiere un ordenador cuántico **hoy**. Requiere paciencia. Cloudflare lo describe así: *"an adversary is recording encrypted traffic it can't read yet, betting that it will be able to in the future"*. El nombre del patrón es <mark style="background: #FFB86CA6;">**harvest-now, decrypt-later**</mark>.

Esto parte el riesgo en dos piezas con urgencias muy distintas:

| Componente | Qué pasa cuando llega el ordenador cuántico | ¿Urge ahora? |
| - | - | - |
| **Intercambio de claves** (ECDHE) | El atacante que grabó el handshake de 2026 **deriva la clave de sesión** y descifra el tráfico retroactivamente | <mark style="background: #FF5582A6;">**Sí**. El daño ya se está acumulando</mark> |
| **Autenticación** (firma del certificado) | El atacante puede **falsificar** certificados… pero solo a partir de ese momento | No con la misma prisa: no se puede falsificar retroactivamente una sesión ya ocurrida |

Es el razonamiento clave y el que explica el orden del despliegue real: <mark style="background: #8000E1A6;">la confidencialidad tiene efecto retroactivo y la autenticación no</mark>. Por eso la industria migró primero el intercambio de claves y dejó las firmas para después.

# Lo que ya está desplegado: X25519MLKEM768

El mecanismo desplegado es **híbrido**: combina el X25519 clásico con **ML-KEM-768** (el KEM estandarizado por NIST a partir de Kyber) y deriva el secreto de **ambos**. El nombre del grupo es `X25519MLKEM768`.

Híbrido, y no ML-KEM a secas, por una razón de ingeniería que merece entenderse: ML-KEM es un algoritmo joven comparado con las curvas elípticas. <mark style="background: #FFB8EBA6;">Si ML-KEM resulta tener una debilidad clásica, X25519 sigue protegiendo la sesión; si llega el ordenador cuántico, ML-KEM la protege</mark>. Se rompe solo si fallan los dos.

> [!info]+ Historia de nombres, porque vas a ver los dos
> Cloudflare lo resume en una frase: desde septiembre de 2023 anuncian post-cuántico *"first as X25519Kyber768Draft00 and today as X25519MLKEM768 (the standardized version of the algorithm)."*
>
> Si una herramienta o una captura muestra **`X25519Kyber768Draft00`**, estás viendo el codepoint del **borrador**, no el estándar. No son interoperables entre sí. No he podido verificar contra fuente primaria si los proveedores han retirado ya el codepoint antiguo, así que no lo des por hecho en un informe.

## Las cifras reales (y la asimetría cliente/origen)

Aquí es donde casi todo el material falla, porque las cifras que circulan mezclan métricas distintas. Datos de la entrada de Cloudflare del **2026-09-08** (revisada el 2026-12-04), que es fuente primaria sobre su propia red:

- *"Between 2023 and today, the percentage of origins supporting post-quantum key exchange algorithms grew from 0.5% to 12.8%"*, y *"Today, we see over 12% of individual origins"*.
- El tráfico post-cuántico hacia orígenes creció *"from roughly 25 billion connections to 45 billion per day"*.
- De más de un millón de dominios a los que asignaron una preferencia de intercambio de claves, *"Around 33%"* quedaron con `X25519MLKEM768` como preferida y *"roughly 64%"* siguen en X25519.

<mark style="background: #FF5582A6;">La asimetría es el dato que importa</mark>: el tráfico navegador→CDN está mayoritariamente protegido, pero el tramo CDN→origen —el que atraviesa Internet igual que el otro— sigue siendo clásico en la gran mayoría de los casos. Una organización puede tener "post-cuántico activado" y estar exponiendo cada byte en el segundo salto.

> [!warning]+ Cuidado con las cifras de adopción que circulan
> Las métricas de "70%", "71,2%" o "73%" de tráfico post-cuántico que se repiten en blogs y resúmenes **no están todas verificadas contra Cloudflare Radar**, y varían enormemente según la métrica: tráfico *humano* vs. tráfico total, peticiones vs. conexiones, cliente vs. origen. Un estudio académico de escaneo encontró cifras de orígenes mucho más bajas que las de Radar.
>
> Si vas a citar un porcentaje en un informe, <mark style="background: #FFB8EBA6;">cita la métrica exacta y su fecha</mark>, o consulta el panel post-cuántico de Radar en el momento de escribir. Un número sin métrica no es un dato.

## El problema de rendimiento que casi nadie menciona

La clave pública de ML-KEM-768 no cabe donde cabía la de X25519. El `ClientHello` crece, y eso tiene una consecuencia concreta: si el servidor no soporta el grupo que el cliente ofreció primero, manda un **HelloRetryRequest** y el handshake pasa de uno a **dos** *round trips*.

Cloudflare midió el impacto en su propio despliegue hacia orígenes: *"roughly 52%"* de las conexiones necesitaban un HRR antes, y *"That rate fell to just 3.7%"* tras asignar preferencias por dominio, *"reducing p90 latency more than 150 ms for the scanned origins."*

> [!important] El matiz para un informe
> Cuando un equipo rechaza activar post-cuántico "por rendimiento", <mark style="background: #8000E1A6;">casi siempre está midiendo el coste del HelloRetryRequest, no el del algoritmo</mark>. El cómputo de ML-KEM es barato; lo caro es el *round trip* extra por una negociación mal alineada. Es un problema de configuración, y tiene solución: alinear la preferencia de grupos entre cliente y servidor. Saber distinguirlo convierte una objeción en un plan de acción.

# Lo que NO está desplegado: certificados post-cuánticos

La autenticación sigue siendo clásica (RSA, ECDSA) en la WebPKI pública. **ML-DSA** es el algoritmo de firma estandarizado, y existe despliegue acotado —Cloudflare lo soporta en *Authenticated Origin Pulls* y en el *Custom Origin Trust Store* desde mediados de 2026, donde ambos extremos están bajo su control— pero no en certificados de sitio web público.

El obstáculo que Cloudflare nombra no es el tamaño de las firmas, sino el **downgrade**: *"Preventing this downgrade in the broader WebPKI is complicated."* El problema es estructural y vale la pena verlo porque es un patrón conocido:

- Mientras **coexistan** certificados clásicos y post-cuánticos, un atacante capaz de romper el clásico simplemente **fuerza al cliente a aceptar el clásico**. Es [[10 - Downgrade Attacks|exactamente el ataque de downgrade]] de siempre, aplicado a la migración.
- Y no se puede desactivar el clásico de golpe, porque rompes a todos los clientes antiguos. El mismo dilema que con TLS 1.0 y SSLv3, con años de cola.
- Las soluciones públicas —que las CA firmen certificados clásicos con una firma post-cuántica, o esquemas nuevos como los **Merkle Tree Certificates**— según Cloudflare *"will take some time and coordination"*.

<mark style="background: #FF5582A6;">Conclusión accionable: en 2026, "este sitio usa criptografía post-cuántica" significa casi siempre "el intercambio de claves es híbrido; la autenticación no lo es"</mark>. Afirmar lo contrario en un informe es un error factual.

# Cómo auditarlo

```shell-session
# ¿Qué grupo negoció realmente la conexión?
$ openssl s_client -connect target.htb:443 -groups X25519MLKEM768 </dev/null 2>&1 | grep -i 'Negotiated\|group'

# ¿El servidor lo rechaza, o fuerza HelloRetryRequest? (testssl.sh -g inspecciona GREASE y grupos)
$ testssl.sh -g --protocols https://target.htb

# El tramo olvidado: comprobar el salto CDN→origen, no solo el navegador→CDN
$ openssl s_client -connect <ip-del-origen>:443 -servername target.htb -groups X25519MLKEM768 </dev/null
```

Tres reglas para que el hallazgo tenga sentido:

1. **Audita los dos tramos.** Un veredicto sobre el borde no dice nada del origen, y el dato de Cloudflare (12,8% de orígenes) sugiere que el origen es donde está el problema.
2. **Clasifica por dato, no por casilla.** Que falte post-cuántico en un portal público de documentación es `informational`; en un canal que transporta datos con vida útil de décadas (sanitarios, legales, credenciales de larga duración, secretos de estado) es un hallazgo real, porque el modelo de amenaza es *harvest now, decrypt later* y el reloj ya corre.
3. **No lo reportes como "cipher débil".** El cifrado actual **no está roto**. El hallazgo es una exposición futura sobre tráfico presente, y se argumenta con la vida útil del dato — no con un grado de SSL Labs.

> [!danger]+ El error de informe más común en este tema
> Escribir "el servidor no soporta algoritmos post-cuánticos" con severidad media y una referencia genérica a NIST. <mark style="background: #FF5582A6;">Eso se cierra como *won't fix* y con razón</mark>: no dice qué dato está en riesgo, ni por cuánto tiempo, ni qué habría que cambiar.
>
> La versión que sí se arregla: *"El endpoint X transporta <dato concreto> con vida útil de N años. El handshake negocia X25519 sin componente post-cuántico, por lo que el tráfico capturado hoy es descifrable retroactivamente bajo el modelo harvest-now-decrypt-later. La corrección es habilitar `X25519MLKEM768`, ya soportado por defecto en muchas librerías TLS actuales; alinear la preferencia de grupos evita el HelloRetryRequest que suele motivar la objeción de rendimiento."*

## Fuentes

- [Cloudflare — Automatic Key Exchange: faster, post-quantum secure origin handshakes for 45 billion daily connections](https://blog.cloudflare.com/automatic-key-exchange-for-origins/) (Ahmad, Jamal y Krivit; 2026-09-08, revisado 2026-12-04) — todas las cifras citadas de orígenes, HRR y latencia; el soporte de ML-DSA en Authenticated Origin Pulls; y la dificultad del downgrade en la WebPKI.
- [Cloudflare Radar — panel post-cuántico](https://radar.cloudflare.com/) — fuente a consultar para cifras de adopción **en el momento** de escribir el informe; las que circulan en blogs están desalineadas entre sí.
- [NIST — FIPS 203 (ML-KEM)](https://csrc.nist.gov/pubs/fips/203/final) y [FIPS 204 (ML-DSA)](https://csrc.nist.gov/pubs/fips/204/final) — los estándares de KEM y de firma.
