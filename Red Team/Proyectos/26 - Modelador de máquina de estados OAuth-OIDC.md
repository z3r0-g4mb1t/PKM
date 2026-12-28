---
tags:
  - Proyectos
  - Python
  - Web/Red-Team
  - OAuth
  - Authentication
  - Tipo/Proyecto
Descripción: "Modela un flujo OAuth 2.0/OIDC real como máquina de estados y prueba cada transición insegura: redirect_uri laxo, state o nonce ausente, PKCE downgrade, device code, mix-up"
Fecha de actualización: 2026-12-27
Nota previa: "[[25 - Banco de pruebas de inyección indirecta]]"
Nota siguiente: "[[27 - Auditor de inferencia de pertenencia]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 4
Esfuerzo: 3-4 semanas
Lenguaje: Python
---

**Nombre propuesto**: `oauthfsm`

OAuth 2.0 y OIDC son máquinas de estados con muchas transiciones y muchas formas de configurarlas mal: `redirect_uri` validado por prefijo, `state` ausente (CSRF), `nonce` que no se comprueba (replay), PKCE que se puede degradar, confusión de proveedor (mix-up), inyección de `code`/`token`. El pentest de OAuth se hace hoy paso a paso, a mano, con Burp — y es fácil olvidar una transición. `oauthfsm` <mark style="background: #ADCCFFA6;">reconstruye el flujo concreto del objetivo como una máquina de estados</mark> y recorre sistemáticamente cada arista buscando la que rompe una garantía de seguridad.

Estándar de ingeniería y stack común: [[34 - Estándar de ingeniería del catálogo Python]].

# El problema que resuelve

La seguridad de OAuth no está en un endpoint sino en las **relaciones entre pasos**: que el `state` que vuelve sea el que enviaste, que el `code` solo se canjee una vez y por el cliente correcto, que el `redirect_uri` del canje coincida exactamente con el de la autorización. Verificar todas esas invariantes a mano es propenso a huecos. Modelar el flujo como FSM permite **enumerar las transiciones y las violaciones posibles** de forma exhaustiva: para cada estado, ¿qué pasa si salto este paso, reutilizo este valor, cambio este parámetro, inyecto un `code` de otra sesión?

Y hay un catálogo autoritativo del que derivar esas invariantes: **RFC 9700 / BCP 240**, *Best Current Practice for OAuth 2.0 Security* (enero de 2025, de Lodderstedt, Bradley, Labunets y Fett), que actualiza el modelo de amenazas de los RFC 6749, 6750 y 6819 y **deprecia modos de operación enteros** por inseguros. El proyecto convierte ese documento en un recorrido automático: cada «MUST» del BCP es una invariante, y cada invariante es una transición malformada que se ejecuta y se clasifica.

# El grant que importa en 2026 es el device code

La versión anterior de esta nota modelaba el *authorization code* y marcaba implicit/ROPC como legado. Le faltaba el que hoy se explota de verdad.

El **device authorization grant** (`urn:ietf:params:oauth:grant-type:device_code`) se diseñó para televisores y dispositivos sin teclado, y se ha convertido en el vector de phishing dominante contra Microsoft 365, porque **camina por delante del MFA**: el atacante inicia el flujo, obtiene un `user_code`, convence a la víctima de que lo introduzca en la página legítima de Microsoft, y recoge los tokens. No hay dominio falso, no hay certificado raro, no hay página que inspeccionar: el usuario autentica en el sitio auténtico.

Los datos que lo sitúan:

- Las detecciones de device code phishing se **multiplicaron por ~37 en el primer trimestre de 2026**, con al menos once plataformas de *phishing-as-a-service* ofreciendo la capacidad.
- En la configuración por defecto de Entra ID, el flujo produce **refresh tokens válidos hasta 90 días**.
- El patrón post-compromiso documentado por Microsoft: cambiar al `client_id` del **Microsoft Authentication Broker**, usar el refresh token para **registrar un dispositivo** controlado por el atacante en Entra ID y obtener así un **Primary Refresh Token** ([[77 - El Primary Refresh Token]]). Es decir: de un código de seis dígitos a persistencia de identidad.
- Desde el **1 de julio de 2026**, los *security defaults* bloquean el flujo de device code en los tenants nuevos.

> [!important]+ La FSM del device code es otra máquina, no una variante
> Tiene estados propios (`device_authorization` → `pending` → *polling* → `authorized` | `expired` | `denied`), sus propias invariantes (¿se vincula el `device_code` al cliente que lo pidió? ¿respeta el `interval` de polling? ¿expira de verdad? ¿se puede reutilizar?) y su propia superficie de abuso. <mark style="background: #FF5582A6;">Modelar solo el authorization code es modelar el OAuth de 2020.</mark> Y para el lado defensivo, la pregunta que el cliente quiere respondida es simple: *¿está este grant habilitado y debería estarlo?*

# Alcance del proyecto

Tres piezas:

1. **Descubridor del flujo.** A partir de la navegación real (proxy) y del `.well-known/openid-configuration` cuando existe, identifica **qué grants anuncia y acepta** el servidor (`grant_types_supported`, y si de verdad los sirve), los endpoints, y los parámetros presentes (`state`, `nonce`, `code_challenge`, `response_mode`, soporte de PAR y DPoP).
2. **Constructor de las FSM.** Modela cada flujo soportado como estados y transiciones, con sus invariantes de seguridad asociadas, derivadas de RFC 9700.
3. **Recorredor de violaciones.** Para cada invariante, ejecuta la transición malformada y clasifica el resultado: `redirect_uri` con sufijo/subdominio/`../`, omisión de `state`, `nonce` no verificado, downgrade de PKCE (`S256`→`plain`→ausente), reutilización de `code`, mix-up de proveedor, inyección de `code`/`access_token` de otra sesión, y toda la familia del device code.

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| --- | --- |
| Reconstrucción de la FSM del flujo real | Adapta las pruebas al grant y parámetros concretos del objetivo, no a un flujo genérico de manual |
| Batería de invariantes derivada de RFC 9700 | El catálogo autoritativo convertido en recorrido: cubre state, nonce, redirect_uri, PKCE, mix-up y code injection sin olvidar ninguna arista |
| **Cobertura del device authorization grant** | El vector de phishing dominante de 2026 contra M365, y el que ninguna herramienta de pentest de OAuth modela |
| Pruebas de validación de `redirect_uri` | El fallo más común y más grave; probar prefijo, subdominio, path traversal y `userinfo@` de forma sistemática |
| Detección de PKCE downgrade | Verifica si el servidor acepta degradar o prescindir de PKCE — un bypass silencioso que a mano se pasa por alto |
| Prueba de inyección de code/token cross-sesión | Modela el ataque de mix-up e inyección, que exige coordinar dos sesiones y es tedioso manualmente |

# Funcionalidades secundarias

- **Cobertura de OIDC específico**: validación del `id_token` (firma, `aud`, `iss`, `nonce`), no solo el flujo OAuth base.
- **Comprobación de defensas modernas**: si el servidor soporta **PAR** (RFC 9126, la petición de autorización empujada por canal trasero) y **DPoP** (RFC 9449, tokens ligados al emisor), y si los exige o solo los tolera. Un `access_token` *bearer* robado sigue sirviendo; uno con DPoP, no — y saber cuál de los dos tiene el objetivo cambia el impacto de cualquier robo de token.
- **Detección de grants obsoletos o peligrosos**: implicit, ROPC y **device code habilitado sin necesidad**, cada uno como hallazgo de configuración por sí mismo.
- **Encadenamiento con robo de token**: si el `redirect_uri` es explotable, enlazar con la exfiltración del `code`/token (open redirect, `Referer` leak).
- **Diagrama de la FSM**: exportar la máquina de estados con las aristas marcadas como seguras o rotas — un entregable visual excelente para el informe.

# Casos de uso y actores

- **Pentester web / bug hunter** ante cualquier "Login with…" o SSO corporativo — omnipresente y con superficie sutil.
- **Equipo de identidad / IAM**: validar su implementación contra el catálogo de RFC 9700 antes de producción, y comprobar qué grants tiene abiertos sin saberlo.
- **Red teamer de M365**: el módulo de device code es directamente operativo, y encaja con [[31 - Inferencia de Conditional Access en Entra ID]].
- **Formación**: la FSM hace tangible *por qué* cada parámetro existe (qué ataque previene), mejor que la RFC en prosa.

# Qué existe ya y dónde se queda corto

- **Burp + extensiones** dan las piezas para probar a mano, pero no modelan el flujo ni recorren las transiciones de forma exhaustiva; dependen del operador para no olvidar ninguna.
- **`authlib` / clientes OAuth**: implementan el flujo correcto, no lo atacan. Sirven de base para hablar el protocolo, no de auditoría.
- **Herramientas de device code phishing** (las de la familia TokenTactics y el tooling de los PhaaS) **explotan** el grant; no lo auditan ni dicen si está habilitado y por qué.
- **Scanners genéricos**: tratan OAuth como URLs sueltas, sin entender la relación entre pasos donde vive el bug.

El hueco: **modelar los flujos como FSM y recorrer sistemáticamente las violaciones de invariantes de RFC 9700, device code incluido**, en vez de un checklist manual.

# Lo que la defensa de 2026 te va a romper

- **Conditional Access es el control real, y no está en la FSM.** En Entra ID, una transición puede ser técnicamente válida según el RFC y aun así fallar porque una política de acceso condicional exige dispositivo gestionado, ubicación o fuerza de autenticación. <mark style="background: #8000E1A6;">Un «rechazado» puede significar «el cliente está bien implementado» o «CA lo cortó»</mark>, y son hallazgos opuestos. El clasificador tiene que separarlos leyendo el código `AADSTS` de la respuesta — que es justamente el oráculo de [[31 - Inferencia de Conditional Access en Entra ID]].
- **Los security defaults se mueven bajo los pies.** El bloqueo del device code en tenants nuevos desde julio de 2026 significa que el mismo test da resultados distintos según la antigüedad del tenant. El informe tiene que decir *por qué* un grant no está disponible, no solo que no lo está.
- **Tokens ligados al emisor.** DPoP y mTLS convierten el robo de token en inútil. Para el proyecto eso no es un obstáculo: es una comprobación de alto valor, porque la mayoría de los despliegues siguen emitiendo *bearer* y el informe puede recomendarlo con el RFC en la mano.
- **Detección del lado del IdP.** Entra registra el flujo usado en los logs de inicio de sesión (`AuthenticationProtocol` con valor `deviceCode`), y la recomendación azul es alertar sobre registros de dispositivo que siguen a un inicio de sesión por device code. Probar el grant **deja rastro identificable**, así que en un engagement evasivo hay que acordarlo con el cliente.

> [!warning]+ El consentimiento humano rompe la automatización
> Muchos flujos exigen un clic de consentimiento en la UI del proveedor. Automatizar eso a ciegas es frágil y puede violar los términos del IdP (Google, Microsoft). Trabajar contra el IdP del cliente o uno de laboratorio, y modelar el consentimiento como un **paso semi-manual pausable**: la FSM se detiene y cede a un navegador dirigido cuando el IdP exige interacción. En el device code eso es intrínseco al diseño del grant, no una limitación.

# Por qué Python

Es orquestación de un flujo HTTP con estado (múltiples redirecciones, dos sesiones coordinadas, polling, parseo de JWT/`id_token`) más modelado de una máquina de estados. `authlib`/`requests-oauthlib` conocen el protocolo al dedillo, `pyjwt`/`python-jose` parsean el `id_token`, `msal` habla con Entra ID de forma nativa, y una FSM se expresa limpiamente con `transitions`. Coordinar dos sesiones para el mix-up es cómodo con clientes async.

# Arquitectura

La FSM no es adorno: es el **modelo de dominio** del que se derivan las pruebas. Cada estado tiene invariantes asociadas, y cada "ataque" es una **transición malformada** que viola una invariante. Esto convierte la cobertura en algo enumerable —estados × invariantes— en vez de un checklist que se olvida. El motor que ejecuta transiciones se separa del catálogo de invariantes (datos), de modo que añadir una comprobación nueva es añadir una entrada, no código.

```mermaid
flowchart LR
  DISC["Descubridor<br/>(.well-known + proxy)"] --> GRANTS{"Grants soportados"}
  GRANTS --> FSM1["FSM authorization code<br/>(+PKCE, PAR, DPoP)"]
  GRANTS --> FSM2["FSM device code"]
  GRANTS --> FSM3["FSM legado<br/>(implicit, ROPC)"]
  FSM1 --> RUN["Motor de transiciones"]
  FSM2 --> RUN
  FSM3 --> RUN
  INV["Catálogo de invariantes<br/>(RFC 9700, como datos)"] --> RUN
  RUN --> CLS["Clasificador<br/>aceptada / rechazada por el cliente<br/>/ rechazada por CA"]
  CLS --> DIAG["Diagrama FSM<br/>+ informe"]
```

- **Descubridor**: `.well-known/openid-configuration` + navegación → grants, endpoints, parámetros, soporte de PAR/DPoP.
- **FSM** (`transitions`): una por grant soportado, con sus invariantes declaradas como datos.
- **Motor de transiciones**: ejecuta la transición malformada correspondiente a cada invariante; coordina las **dos sesiones** necesarias para mix-up e inyección de code.
- **Clasificador**: tres salidas, no dos. Aceptada (bug) / rechazada por la implementación (correcto) / **rechazada por una política externa** (no concluyente, y hay que decirlo).

## La máquina del device code

Merece su propio diagrama porque sus invariantes no se parecen a las del authorization code: no hay redirección, no hay `state`, y el riesgo está en el **vínculo entre el código y quien lo pidió** y en la ventana de polling.

```mermaid
stateDiagram-v2
  [*] --> Solicitado : POST /devicecode<br/>(client_id, scope)
  Solicitado --> Pendiente : device_code + user_code<br/>+ verification_uri + interval
  Pendiente --> Sondeando : POST /token<br/>grant_type=device_code
  Sondeando --> Pendiente : authorization_pending
  Sondeando --> Ralentizado : slow_down
  Ralentizado --> Sondeando : respetar interval
  Pendiente --> Autorizado : el usuario introdujo<br/>el user_code y consintió
  Pendiente --> Expirado : expired_token
  Pendiente --> Denegado : access_denied
  Autorizado --> [*] : access_token<br/>+ refresh_token (hasta 90 días)

  note right of Pendiente
    Invariantes a probar:
    · ¿el device_code está ligado
      al client_id que lo pidió?
    · ¿se puede reutilizar tras canjearlo?
    · ¿expira de verdad en expires_in?
    · ¿se respeta interval o se puede
      sondear sin límite?
    · ¿acepta cualquier client_id público
      (p.ej. Authentication Broker)?
  end note
```

<mark style="background: #FFB8EBA6;">La invariante más rentable es la última</mark>: si el servidor acepta iniciar el flujo con el `client_id` de un cliente público de primera parte, el atacante hereda los permisos que ese cliente tiene concedidos — que es exactamente el paso que convierte el phishing en registro de dispositivo y persistencia.

Decisión de ingeniería: el catálogo de invariantes vive como **datos versionados** (un fichero por RFC o por grant), de modo que añadir lo que publique el sucesor del BCP sea añadir entradas. El motor no se toca.

# Stack de implementación (Python)

| Capa | Librería | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Protocolo | `authlib` | Conoce OAuth/OIDC al dedillo; base para construir el flujo correcto y luego malformarlo con precisión | Construir peticiones a mano — se pierden matices del grant |
| Entra ID | `msal` | Habla el dialecto de Microsoft, device code incluido, y expone los códigos `AADSTS` que el clasificador necesita | Reimplementar el flujo de Entra — innecesario y frágil |
| JWT/`id_token` | `pyjwt` / `python-jose` | Parsear y manipular el `id_token` (firma, `aud`, `iss`, `nonce`) reutiliza el trabajo JWT del vault | Parseo manual de JWT — propenso a error |
| FSM | `transitions` | Modelar estados y transiciones de forma declarativa hace la cobertura enumerable y el diagrama gratis | FSM a mano con `if` — se olvida alguna arista |
| Ejecución | `httpx` + `mitmproxy` | Dos sesiones coordinadas y captura del flujo real; control de redirecciones | `requests` — coordinar dos sesiones async es tosco |
| Test | `pytest` + Keycloak en Docker | Validar cada invariante contra un IdP real configurable y reproducible | Mock del IdP — no cubre el comportamiento real |

> **Transversal**: `uv`, `ruff`, `mypy --strict`, `rich`/`structlog`, `uv tool`/`pipx` — detalle en [[34 - Estándar de ingeniería del catálogo Python]].

# Plan de implementación por fases

1. **Descubridor + FSM del authorization code (semana 1)**: parsear `.well-known`, reconstruir la FSM del grant más común y ejecutar el flujo *correcto* de punta a punta contra Keycloak. Sin ataques aún — se valida el modelo.
2. **Batería de invariantes de una sesión**: `state` ausente, `redirect_uri` por prefijo/subdominio/traversal, PKCE downgrade, validación del `id_token`, y detección de PAR/DPoP. Los bugs más comunes, derivados de RFC 9700.
3. **FSM del device code**: la máquina completa con sus cinco invariantes, incluida la del `client_id` de primera parte. **El módulo diferenciador y el más operativo.**
4. **Ataques de dos sesiones + consentimiento + diagrama**: mix-up e inyección de code/token cross-sesión, el paso pausable para IdPs con clic, y la exportación del diagrama con las aristas rotas resaltadas.

# Cosas a tener en cuenta

- **No romper cuentas reales.** Probar inyección de `code`/token cross-sesión y device code con cuentas de prueba propias; hacerlo contra usuarios reales es acceso no autorizado. Alcance firmado, siempre.
- **El IdP no es el objetivo (normalmente).** El bug suele estar en el *cliente* (la app que integra OAuth), no en Google o Microsoft. Atacar al IdP de terceros está fuera de alcance y de la ley. La excepción es la **configuración del tenant del cliente**, que sí es suya y sí es auditable.
- **`redirect_uri` tiene mil matices.** Comparación exacta vs. prefijo, `localhost`, esquemas custom de apps móviles, wildcards: modelar bien la política de validación es donde está buena parte del valor. RFC 9700 es explícito al respecto y citarlo da peso al informe.
- **PKCE es hoy obligatorio para public clients.** Su ausencia o su downgrade es un hallazgo por sí mismo, y el BCP lo formaliza.
- **El device code deja rastro.** El IdP registra el protocolo usado; en un engagement evasivo hay que acordarlo. Probarlo «a ver qué pasa» puede disparar la respuesta a incidentes del cliente.

# Dónde se tuerce

- **Modelar solo el authorization code.** Es el grant del que hay más documentación y labs, y el que menos se explota hoy contra empresas. Sin device code, el proyecto nace con el hueco más caliente sin cubrir.
- **Clasificar con dos estados.** Si «rechazado» agrupa el cliente bien implementado y la política de Conditional Access, el informe afirma seguridad donde solo hay otra capa tapando el problema. Tres estados desde la fase 1.
- **Automatizar el consentimiento del IdP.** Tentador, frágil, y potencialmente una violación de los términos de Google o Microsoft. El paso pausable es la respuesta correcta y además es honesta.
- **Convertirse en una herramienta de phishing.** El módulo de device code está a un paso de serlo. La línea es clara: `oauthfsm` **audita si el grant está habilitado y si sus invariantes se cumplen**; no construye la página ni gestiona víctimas. Esa frontera va escrita en el README.

# Fuera de alcance

No ataca la criptografía del `id_token` más allá de las confusiones de firma ya cubiertas por el trabajo JWT del vault (no es un cracker de firmas). No cubre SAML (otra bestia, ya tratada). No explota el IdP de terceros. No es una herramienta de phishing: no monta el señuelo del device code ni gestiona víctimas. Se centra en las invariantes del flujo.

# El entregable

**Criterio de terminado.** Contra un cliente OAuth de laboratorio, reconstruye la FSM de los grants soportados, detecta un `redirect_uri` validado por prefijo, un `state` ausente y un PKCE degradable, **prueba las cinco invariantes del device code**, y marca correctamente como seguras las transiciones bien implementadas; exporta el diagrama de la FSM con las aristas rotas resaltadas.

**La métrica de impacto.** <mark style="background: #FF5582A6;">Cobertura de RFC 9700: cuántas de sus invariantes comprueba la herramienta automáticamente, frente a las que un checklist manual cubre en una sesión de pentest típica</mark>. Es la cifra honesta y verificable, porque el denominador es un documento público y numerado. Métrica de corrección, que es la que demuestra que no es solo cobertura: **detecta N de N fallos plantados en el Keycloak de laboratorio y cero falsos positivos sobre los clientes bien configurados**.

**El laboratorio.** Keycloak en Docker con **cuatro clientes configurados a propósito**: uno correcto (el control de falsos positivos), uno con `redirect_uri` por prefijo, uno sin PKCE obligatorio, y uno con el device code habilitado y sin vincular el `device_code` al cliente. Más un segundo IdP para el escenario de mix-up. El cliente correcto es la parte del lab que la gente se salta y la que da credibilidad a la cifra.

**La demo.** El diagrama de estados generado, con las aristas en rojo. Treinta segundos: la FSM del flujo real del objetivo dibujada sola, con tres transiciones marcadas como rotas y la invariante de RFC 9700 que incumple cada una citada al lado. Y, como segundo acto, la máquina del device code con la invariante del `client_id` de primera parte en rojo. El README abre con el porqué: *la seguridad de OAuth no está en ningún endpoint, está en las relaciones entre pasos — y un checklist manual siempre se deja una*.

# Conexiones en el vault

Es la industrialización del sub-tema OAuth: [[07 - Introducción a OAuth 2.0]], [[08 - Robo de tokens de acceso OAuth]], [[09 - Protección CSRF deficiente en OAuth]] (el caso `state`) y [[10 - Vulnerabilidades adicionales y prevención OAuth]]. La validación del `id_token` conecta con la familia JWT ([[02 - Ataques a la verificación de firma JWT]], [[04 - Confusión de algoritmos JWT]]); el encadenamiento por `redirect_uri`, con [[00 - Introducción a Open Redirect]]. El clasificador de tres estados comparte oráculo con [[31 - Inferencia de Conditional Access en Entra ID]], y el requisito de OAuth 2.1 de la spec MCP lo trae [[25 - Banco de pruebas de inyección indirecta]]. Comparte espíritu con [[20 - Auditor de predicción de tokens de sesión]]: romper garantías de autenticación asumidas.

> [!info]+ Fuentes
> - IETF, [RFC 9700 / BCP 240 — Best Current Practice for OAuth 2.0 Security](https://www.rfc-editor.org/rfc/rfc9700.html) (enero de 2025) — el catálogo autoritativo de invariantes; actualiza los RFC 6749, 6750 y 6819 y deprecia modos inseguros (consultado 2026-12-27).
> - Microsoft Security, [Inside an AI-enabled device code phishing campaign](https://www.microsoft.com/en-us/security/blog/2026/04/06/ai-enabled-device-code-phishing-campaign-april-2026/) (abril de 2026) — el pivote al `client_id` del Authentication Broker, el registro de dispositivo y el Primary Refresh Token.
> - Cloud Security Alliance, [OAuth Device Code Phishing: 37x Surge in Enterprise ATO](https://labs.cloudsecurityalliance.org/research/csa-research-note-oauth-device-code-phishing-surge-20260405/) (abril de 2026) — el salto de volumen y el ecosistema PhaaS; las cifras concretas conviene contrastarlas con la telemetría de Microsoft.
> - PortSwigger, [OAuth 2.0 authentication vulnerabilities](https://portswigger.net/web-security/oauth) — taxonomía práctica de los fallos por transición.
> - IETF, RFC 9126 (PAR) y RFC 9449 (DPoP) — las defensas modernas cuya presencia o ausencia el proyecto comprueba.
