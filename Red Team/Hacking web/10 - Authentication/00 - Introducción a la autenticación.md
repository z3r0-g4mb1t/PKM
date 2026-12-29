---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Authentication
  - Tipo/Introduccion
Descripción: "La autenticación es el proceso de verificar que una entidad es quien dice ser (RFC 4949)"
Fecha de actualización: 2026-12-29
Nota previa:
Nota siguiente: "[[01 - Enumeración de usuarios]]"
Area: "[[Authentication.base|Authentication]]"
---
<mark style="background: #ADCCFFA6;">La autenticación es el proceso de verificar que una entidad es quien dice ser</mark> ([RFC 4949](https://datatracker.ietf.org/doc/rfc4949/)). Es la primera línea de defensa de cualquier aplicación, y por eso uno de los focos de superficie más rentables. Romperla es lo que cataloga OWASP como **A07:2021 – Identification and Authentication Failures**, una de las categorías más recurrentes del Top 10.

No confundir con la **autorización**, que decide *qué* puede hacer una identidad ya verificada. La autenticación ocurre antes y responde a "¿eres tú?"; la autorización responde a "¿puedes hacer esto?". Saltarse la primera ([[08 - Bypass de autenticación - acceso directo|bypass de autenticación]]) y saltarse la segunda ([[06 - Introducción a IDOR|IDOR]]) son fallos distintos con notas distintas.

![Comparativa autenticación vs. autorización: la autenticación verifica identidad con credenciales y ocurre primero; la autorización determina acceso según políticas y ocurre después.](03 - Archivos/Images/Web-Pentesting/Authentication/auth_vs_auth.png)

# Los tres factores

Toda autenticación se apoya en uno o varios de estos factores:

| Conocimiento (*algo que sabes*) | Posesión (*algo que tienes*) | Inherencia (*algo que eres*) |
| - | - | - |
| Contraseña, PIN | Tarjeta ID, token, app TOTP | Huella, rostro, voz |
| Pregunta de seguridad | Llave de seguridad (FIDO2) | Firma |

<mark style="background: #FFB8EBA6;">Este módulo ataca casi siempre el factor de conocimiento</mark> (contraseñas), porque es el más extendido en web y el más débil: la información estática se puede adivinar, [[02 - Fuerza bruta de contraseñas en el login|forzar]], phishear u obtener de una brecha.

# SFA, MFA y el futuro sin contraseña

- `Single-factor` (SFA): un solo factor. La contraseña sola es SFA y, por tanto, frágil.
- `Multi-factor` (MFA): dos o más factores de **categorías distintas**. Contraseña + TOTP combina conocimiento y posesión. Con exactamente dos se le llama `2FA`.

> [!info]+ El modelo de factores está siendo sustituido por passkeys
> La industria migra hacia `passkeys` (FIDO2/WebAuthn): credenciales criptográficas ligadas al dispositivo y al origen, **resistentes a phishing** porque no hay secreto que teclear ni reutilizar. Donde hay passkeys, la fuerza bruta y el phishing clásico dejan de aplicar. Pero la realidad de 2026 sigue dominada por contraseña + MFA, y ahí <mark style="background: #FFB86CA6;">los ataques de hoy no rompen la contraseña, rompen el segundo factor</mark>: [[04 - Fuerza bruta de códigos 2FA y MFA|fuerza bruta de OTP]], *MFA fatigue* (spam de push hasta que la víctima acepta) y robo de [[10 - Ataques a tokens de sesión|tokens de sesión]] que saltan el MFA por completo.

> [!warning]+ Passkeys no son inatacables: por dónde se rompe un despliegue WebAuthn
> Que una app soporte passkeys no la vuelve inmune — la superficie se mueve, no desaparece:
> - **Downgrade a contraseña**: el RP ofrece passkey pero mantiene un *fallback* débil (contraseña, OTP por SMS, un "¿problemas para entrar?"). El atacante fuerza ese camino y evita la passkey por completo. Es **el** vector por el que un pentest suele "romper" un despliegue de passkeys en 2026.
> - **Enumeración de usuarios**: si el servidor responde distinto (o devuelve un `allowCredentials` no vacío) según exista o no la cuenta, se enumeran usuarios antes de tocar la criptografía.
> - **RP ID / `origin` mal configurado**: un `rpId` demasiado amplio o una validación de `origin` laxa en el servidor rompen la garantía anti-phishing que es toda la gracia de WebAuthn.
>
> Regla al auditar: busca siempre el **camino de recuperación/fallback** — ahí vive la debilidad, no en la passkey en sí.

# Superficie de ataque por factor

- **Conocimiento**: el objetivo principal. Adivinable, forzable, phisheable, filtrable. Todo este módulo gira en torno a él.
- **Posesión**: más resistente a ataques remotos, pero vulnerable a robo, **clonado** (badges NFC en sitios públicos) y ataques criptográficos al algoritmo del token.
- **Inherencia**: cómoda, pero con un fallo demoledor — <mark style="background: #8000E1A6;">es irreversible</mark>. No puedes cambiar tu huella tras una brecha. En 2019 la filtración de **BioStar2** expuso las huellas y patrones faciales de millones de usuarios de cerraduras biométricas; si hubieran usado contraseñas, bastaba rotarlas. Con biometría, el compromiso es permanente.

# El vocabulario que usa un informe: los AAL

Decir "la aplicación tiene MFA débil" es una opinión. Decir "la aplicación no alcanza AAL2 porque su segundo factor no es resistente a phishing" es una medida contra un estándar, y es lo que hace que un hallazgo no se discuta en el triaje. <mark style="background: #ADCCFFA6;">**NIST SP 800-63B-4** define tres *Authenticator Assurance Levels*</mark> que son la referencia de facto:

| Nivel | Qué exige | Resistente a phishing |
| - | - | - |
| **AAL1** | Un solo factor basta. Admite contraseña, secretos de consulta, out-of-band y OTP de un factor. Reautenticación recomendada cada 30 días | <mark style="background: #FFB8EBA6;">No se exige</mark> |
| **AAL2** | **Dos factores distintos**. La aplicación `SHALL` ofrecer una opción resistente a phishing, y las agencias federales deben exigirla | Debe estar **disponible** |
| **AAL3** | Protocolo criptográfico con **clave privada no exportable**, en entorno aislado y protegido por hardware. La exportabilidad de la clave está prohibida | **Obligatoria** |

## Qué cuenta como "resistente a phishing", según el estándar

Esta es la definición que más veces se usa mal, y la que explica técnicamente por qué el MFA de la mayoría de aplicaciones no detiene a un atacante competente. La publicación exige **autenticación criptográfica**, y es explícita en lo que excluye: <mark style="background: #FF5582A6;">los autenticadores cuya salida se **teclea a mano** —OTP y métodos out-of-band— **no** son resistentes a phishing, porque la introducción manual no ata esa salida a la sesión que se está autenticando</mark>.

Ahí está todo el problema en una frase. Un TOTP de seis dígitos es criptográficamente sólido y aun así inútil contra un proxy *adversary-in-the-middle*: el código es válido para **cualquier** sesión, así que la víctima lo teclea en el proxy del atacante y el atacante lo reenvía al sitio real. <mark style="background: #8000E1A6;">El factor no está roto; lo que falta es el vínculo entre el factor y el canal</mark>.

El estándar reconoce dos formas de crear ese vínculo, y considera la primera más fuerte:

- **Channel binding** — la autenticación se ata al canal TLS concreto, de modo que una sesión distinta no sirve.
- **Verifier name binding** — la firma incorpora la identidad del verificador (el origen), así que un origen distinto produce una firma que no valida. Es el mecanismo de [[19 - WebAuthn, passkeys y MFA moderno|WebAuthn]], y la razón de que una passkey no se pueda retransmitir desde `login-empresa.htb`.

> [!important]+ Cómo se traduce a un hallazgo
> Con este marco, el informe deja de decir "recomendamos MFA más fuerte" y pasa a decir: *"la aplicación ofrece exclusivamente TOTP y SMS como segundo factor; ninguno cumple el requisito de resistencia a phishing de NIST SP 800-63B-4 §3.2.5, por lo que la aplicación no ofrece ninguna opción conforme a AAL2. Un ataque AiTM con un proxy inverso captura la sesión autenticada pese al MFA."*
>
> <mark style="background: #FFB86CA6;">Es el mismo hecho técnico, pero referenciado contra un `SHALL` de la publicación vigente</mark>, y con el ataque concreto que lo materializa. Esa es la diferencia entre un hallazgo *informativo* y uno que el cliente prioriza.

# Enfoque para el pentester

El recorrido del módulo sigue el flujo real de ataque a un login: <mark style="background: #FF5582A6;">primero enumerar usuarios válidos</mark> ([[01 - Enumeración de usuarios]]), luego atacar la contraseña ([[02 - Fuerza bruta de contraseñas en el login]]) o los flujos paralelos que suelen estar peor protegidos —[[03 - Fuerza bruta de tokens de reset|reset de contraseña]], [[07 - Reset de contraseña vulnerable|su lógica]], [[04 - Fuerza bruta de códigos 2FA y MFA|2FA]]—, y finalmente saltarse la autenticación por completo vía [[08 - Bypass de autenticación - acceso directo|bypass]] o [[10 - Ataques a tokens de sesión|sesión]]. La fuerza bruta como técnica vive en su propio sub-tema: [[00 - Introducción al brute forcing|Brute Forcing]].

> [!info]+ Fuentes
> - [OWASP Top 10 — A07:2021 Identification and Authentication Failures](https://owasp.org/Top10/A07_2021-Identification_and_Authentication_Failures/)
> - [OWASP WSTG — Testing for Authentication](https://owasp.org/www-project-web-security-testing-guide/stable/4-Web_Application_Security_Testing/04-Authentication_Testing/)
> - [NIST SP 800-63B-4](https://pages.nist.gov/800-63-4/sp800-63b.html) (final, julio 2025): los requisitos de AAL1/2/3 y la definición de resistencia a phishing —incluida la exclusión explícita de los autenticadores de salida tecleada a mano y los dos métodos de vínculo— son de la publicación
> - [RFC 4949 — Internet Security Glossary](https://datatracker.ietf.org/doc/rfc4949/) · [BioStar2 breach (vpnMentor, 2019)](https://www.vpnmentor.com/blog/report-biostar2-leak/)

> [!info]+ El procedimiento completo
> El procedimiento de ataque completo, con las ramas por mecanismo y el criterio de abandono, está en [[14 - Playbook de autenticación]].
