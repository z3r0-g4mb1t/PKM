---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Authentication
  - WebAuthn
Descripción: "Por qué WebAuthn/passkeys matan el phishing de credenciales y dónde se desplaza entonces el ataque: validación de origin, downgrade al factor débil y recuperación de cuenta"
Fecha de actualización: 2026-12-03
Nota previa: "[[18 - Gestión de sesión y cookies modernas]]"
Nota siguiente: ""
Area: "[[Authentication Avanzado.base|Authentication Avanzado]]"
---
---

Las **passkeys** (credenciales WebAuthn/FIDO2) son la mayor mejora de autenticación de la década y ya son el método por defecto de Google, Apple y Microsoft. Un pentester senior necesita entender **por qué son resistentes al phishing** —algo que ninguna contraseña ni OTP logra— y, sobre todo, **dónde se desplaza el ataque** cuando el login directo deja de ser atacable. Porque el eslabón débil no desaparece: se mueve.

# Cómo funciona (y por qué el phishing muere)

WebAuthn es criptografía de clave pública en el navegador. En el registro, el autenticador (TPM, Secure Enclave, llave FIDO) genera un par de claves **ligado al origin** del sitio (`rpId`, p. ej. `app.htb`) y entrega la pública al servidor. En el login, el servidor manda un `challenge` aleatorio y el autenticador lo firma.

La propiedad decisiva: <mark style="background: #ADCCFFA6;">la firma incluye el `origin`/`rpId` y el navegador **sólo** usa la credencial si el dominio coincide</mark>. Un sitio de phishing `app-htb.evil.com` **no puede** obtener una aserción válida para `app.htb` — el navegador se niega a firmar para un origin que no es el del registro. <mark style="background: #8000E1A6;">El phishing de credenciales, que derrota a contraseñas y a OTP, simplemente no funciona contra WebAuthn.</mark> Las **passkeys** son credenciales WebAuthn *discoverable* y sincronizadas en la nube del fabricante (iCloud Keychain, Google Password Manager), lo que resuelve la pérdida del dispositivo que frenaba a FIDO2.

# Dónde se desplaza el ataque (la óptica del pentester)

Como el login directo es inatacable por phishing, el senior ataca **todo lo demás**:

1. **Downgrade al factor débil.** La passkey convive casi siempre con un fallback: contraseña, OTP por SMS/email, "¿problemas para entrar?". <mark style="background: #FFB86CA6;">El sistema es tan fuerte como su método de recuperación más débil</mark>. Si puedes forzar el flujo alternativo (OTP phishable, pregunta de seguridad, reset por email), la passkey es irrelevante. Este es, con diferencia, el vector principal.

2. **Recuperación de cuenta.** El reset de credenciales suele volver a la [[07 - Reset de contraseña vulnerable|lógica de reset]] clásica: token predecible, host header poisoning, enlace sin expirar. Romper la recuperación salta la passkey por completo.

3. **Registro de passkey sin step-up.** Si un atacante que ya tiene una sesión (vía [[09 - Robo de sesión|XSS]], sesión robada o CSRF) puede **registrar su propia passkey** sin re-autenticación fuerte, se otorga acceso persistente → ATO. Comprueba si `navigator.credentials.create()` exige step-up.

4. **Validación de `rpId`/`origin` en servidor.** El servidor debe verificar que el `origin` y el `rpId` de la aserción son los suyos, el `challenge` es el que emitió (anti-replay), el `type` es correcto y el contador de firmas avanza. Implementaciones caseras que no validan `rpId` o reutilizan `challenge` reintroducen phishing/replay. Bibliotecas serias (`webauthn4j`, `@simplewebauthn/server`, `py_webauthn`) lo hacen bien; las artesanales fallan.

5. **Phishing híbrido / caBLE.** El flujo cross-device (escanear un QR con el móvil) añade proximidad Bluetooth precisamente para resistir el phishing remoto; los intentos de MFA-fatigue o de *real-time relay* contra passkeys son mucho más difíciles que contra OTP, pero la ingeniería social sobre el **fallback** sigue abierta.

```mermaid
graph TD
    A[Atacante] -->|phishing clásico| P[Passkey]
    P -->|✗ origin no coincide| X[Falla]
    A -->|"¿problemas para entrar?"| R[Fallback: OTP / reset / pregunta]
    R -->|✓ factor débil| ATO[Account Takeover]
    A -->|sesión ya robada| REG[Registrar passkey propia sin step-up]
    REG --> ATO
```

# Qué reportar

<mark style="background: #FF5582A6;">Con passkeys desplegadas, el hallazgo de alto valor casi nunca es la passkey: es el **camino que la evita**</mark> — un fallback phishable, una recuperación débil, o el registro de credencial sin step-up. Recomendar: exigir step-up para registrar/eliminar passkeys, endurecer (o eliminar) los fallbacks, y tratar la recuperación con el mismo rigor que el login.

> [!info]+ Fuentes
> - [W3C — Web Authentication Level 3 (spec)](https://www.w3.org/TR/webauthn-3/)
> - [FIDO Alliance — Passkeys](https://fidoalliance.org/passkeys/)
> - [OWASP — Authentication Cheat Sheet (MFA / recovery)](https://cheatsheetseries.owasp.org/cheatsheets/Authentication_Cheat_Sheet.html)
