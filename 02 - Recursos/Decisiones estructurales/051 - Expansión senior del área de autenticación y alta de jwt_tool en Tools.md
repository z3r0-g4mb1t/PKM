---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-17
Estado: Aceptada
---

## Contexto

El área de autenticación (`Red Team/Hacking web/10 - Authentication/`, 13 notas raíz + 20 en `Avanzado/`) era la más débil de las tres revisadas en diciembre de 2026, tras NoSQLi (ADR 049) y CSRF (ADR 050): **33 notas con una media de 667 palabras**, todas por debajo del estándar de 1000–1500, y 26 sin tocar desde 2026-06-23. Tres problemas concretos:

1. La nota de arsenal (`12 - Arsenal de herramientas para autenticación`) eran seis tablas de `| Herramienta | Qué aporta |` **sin un solo comando** — el anti-patrón explícito que el encargo pedía eliminar.
2. La nota de detección (`11 - Detección y metodología`) daba firmas genéricas ("muchos `401`") sin decir en qué log ni en qué campo aparecen, ni cómo se evaden.
3. Faltaba por completo la clase de bypass perimetral (cabeceras de confianza y confusión de ruta), que es la más productiva de 2025–2026 y la que el material de HTB no cubre porque sigue centrado en el login.

Además, varios conceptos se nombraban sin explicarse: PKCE, DPoP, type juggling y la mecánica del TOTP.

## Decisión

**Área fundacional, de 13 a 14 notas.** Se inserta `11 - Bypass en el perímetro - proxies, middleware y confusión de ruta` y se renumeran las dos siguientes: `11 - Detección y metodología` → `12 - Detección y telemetría` (reescrita) y `12 - Arsenal` → `13 - Arsenal` (reescrita con comandos reales y flags verificados en fuente).

`10 - Ataques a tokens de sesión` **conserva su nombre** porque tiene 4 enlaces entrantes; las dos notas movidas tenían **cero**. Coste del renumerado: **cero enlaces rotos**.

**Carpeta `Avanzado/` sin cambios estructurales**, solo expansión de contenido donde había hueco real.

**Alta en Tools**: tres carpetas nuevas bajo `02 - Recursos/🛠️ Tools/03 - Web/`, siguiendo el precedente de NoSQLMap (ADR 049) y la regla de las dos perspectivas — la nota del área usa la herramienta, la de Tools la enseña a fondo:

| Carpeta | Notas | Enfoque |
| - | - | - |
| `jwt_tool/` | 3 + `.base` | Configuración (`jwtconf.ini`), los modos de escaneo y la forja de tokens |
| `Evilginx/` | 3 + `.base` | El modelo AiTM, la anatomía de un phishlet, y una nota entera de **detección y defensa** |
| `SAML Raider/` | 2 + `.base` | Las dos pestañas y el flujo de ataque, con el reparto XSW1–2/XSW3–8 |

La carpeta de Evilginx se escribió con una restricción deliberada: explica la arquitectura, el formato de phishlet (a partir del `example.yaml` oficial, que apunta a un dominio del propio autor) y los requisitos de autorización, pero **no incluye un phishlet funcional contra ningún servicio real**. No es una limitación artificial: el repositorio público tampoco los trae desde que su autor los movió a la vía comercial, de modo que escribir el phishlet del objetivo es trabajo de análisis del flujo de login y eso es lo que la nota enseña a hacer. La tercera nota es defensiva por diseño, para que la carpeta sirva igual en un informe que en un SOC.

**Deduplicación con Reconocimiento Web.** Se detectó que `02 - Reconocimiento Web/31 - Bypass de 403 y 401` (818 palabras, dic-2026) ya catalogaba las técnicas de bypass por ruta, cabeceras y verbo. En vez de duplicarlas, la nota nueva **delega** ese catálogo y conserva solo lo que aporta: el análisis de causa raíz de los CVE recientes y la lectura del hallazgo desde la autenticación. Enlace recíproco en ambas.

## Alternativas descartadas

- **Renumerar desde `08` para agrupar los tres bypass seguidos** (acceso directo, parámetros, perímetro, y dejar sesión detrás) — más coherente temáticamente, pero habría roto los 4 enlaces entrantes a `10 - Ataques a tokens de sesión`. Se prioriza la integridad de los enlaces sobre la pureza del orden; el perímetro se lee bien en la posición 11 como "la clase moderna, a nivel de infraestructura".
- **No crear la nota de perímetro y ampliar la de Recon** — descartado: el contenido pertenece a autenticación (el hallazgo es un bypass de autenticación, no de recon), y la nota 31 ya está en su densidad.
- **Dejar SAML Raider y Evilginx cubiertos solo desde las notas del área** — descartado tras consulta al usuario: ambas tienen suficiente superficie propia (el almacén de certificados y los cuatro CVE implementados en una; phishlets, lures y la respuesta a incidentes en la otra) para justificar la perspectiva de Tools.
- **Expandir las 20 notas de `Avanzado/` al mínimo de 1000 palabras** — descartado por la regla del propio `CLAUDE.md`: *"El mínimo es solo referencia (nunca rellenar)"*. Se expandieron las 11 con hueco real y se dejaron intactas las que ya eran correctas y modernas a 600–800 palabras.

## Consecuencias

- Área fundacional: de 509–866 palabras por nota a **959–2046**. `Avanzado/`: 11 de 20 notas expandidas.
- Erratas corregidas: la versión de SAML Raider (`v2.4.0` → `v2.5.2`), la atribución de `CVE-2025-23369` a los diferenciales de parser de Ruby-SAML (que son `CVE-2025-25291` y `CVE-2025-25292`; el primero es un fallo de GitHub Enterprise Server, *medium*), el estado de `changeme` como abandonado (vive, `v1.2.3`), y el matiz de SameSite en Safari (no es que se comporte como `None`: bloquea terceros, lo que resulta más restrictivo).
- **Una corrección propia registrada**: en una primera pasada se afirmó que SAML Raider *no* automatiza los *parser differentials*. Es falso — tiene un fichero de implementación por CVE (`helpers/CVE_2025_25291.java` y `CVE_2025_25292.java`, commiteados en mayo de 2025, por tanto presentes desde `v2.4.0`), de modo que la afirmación original de la nota era correcta. El callout se rehízo con la tabla de versiones verificada contra los commits. Queda aquí porque el error consistió en "corregir" sin verificar, que es justo contra lo que advierte el `CLAUDE.md`.
- Enlaces entrantes nuevos desde `02 - Reconocimiento Web/31` y `11 - Web Attacks/Verb Tampering/04`.
- `references/mapeo-paths.md` actualizado con el nuevo recuento.
- Sin impacto en `CLAUDE.md`.
