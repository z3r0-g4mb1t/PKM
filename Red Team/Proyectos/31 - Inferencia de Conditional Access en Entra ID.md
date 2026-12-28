---
tags:
  - Proyectos
  - Python
  - Active-Directory
  - Pentesting/Enumeracion
  - Tipo/Proyecto
Descripción: "Infiere desde fuera qué políticas de Conditional Access protegen un tenant de Entra ID, usando los códigos AADSTS como oráculo y sin credenciales de administrador"
Fecha de actualización: 2026-12-27
Nota previa: "[[30 - Explotador unificado de inyección SQL y NoSQL]]"
Nota siguiente: "[[32 - Triaje de radio de impacto de credenciales filtradas]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 4
Esfuerzo: 3 semanas
Lenguaje: Python
---

**Nombre propuesto**: `cainfer`

En un tenant de Microsoft 365, el control de acceso real no lo decide el protocolo: lo decide **Conditional Access**. Una credencial válida con MFA resuelto puede fallar porque la política exige un dispositivo gestionado, o funcionar desde una IP y no desde otra, o funcionar para un cliente OAuth y no para el siguiente. El atacante que no conoce esas políticas <mark style="background: #FFB86CA6;">quema credenciales buenas probando caminos cerrados y genera alertas por cada intento</mark>. `cainfer` reconstruye el mapa desde fuera: varía sistemáticamente las dimensiones que CA evalúa —cliente, plataforma, ubicación, flujo de autenticación, recurso— y usa los códigos de error de Entra como oráculo para inferir qué política existe y qué condición impone.

Estándar de ingeniería y stack común: [[34 - Estándar de ingeniería del catálogo Python]].

# El problema que resuelve

Hay un desequilibrio informativo enorme en el pentest de identidad en la nube: el defensor ve sus políticas en un portal, y el atacante las descubre chocando contra ellas de una en una. El resultado práctico es que la fase de acceso inicial contra M365 se hace a ciegas y a base de intentos, que es la actividad más vigilada del tenant.

Y no es que exista una herramienta oficial que resuelva esto desde fuera: el **What If** de Entra solo lo puede usar quien ya es administrador del tenant, y la propia documentación de Microsoft advierte de que **no tiene en cuenta las dependencias de servicio**, así que ni siquiera para el defensor es un modelo completo de lo que va a pasar. <mark style="background: #ADCCFFA6;">`cainfer` construye desde fuera el modelo que ni el atacante tiene ni el defensor tiene del todo</mark>, y esa doble utilidad es lo que lo hace interesante para un portfolio: el mismo artefacto sirve al red team para no quemar accesos y al equipo de identidad para validar que sus políticas hacen lo que creen.

# El oráculo: los códigos AADSTS

Entra devuelve códigos de error específicos que distinguen *por qué* ha fallado una autenticación, y esa especificidad es el canal lateral:

| Código | Qué significa | Qué revela |
| - | - | - |
| `AADSTS53003` | `BlockedByConditionalAccess` | Hay una política que aplica a esta combinación y **bloquea**, o su condición no se pudo satisfacer |
| `AADSTS50076` | Se requiere MFA (interactiva) | La credencial es **válida**; la política exige un segundo factor para esta combinación |
| `AADSTS50158` | Desafío externo no satisfecho | Hay un proveedor de autenticación externo o un control personalizado en el camino |
| `AADSTS50126` | Credencial inválida | La contraseña es incorrecta: el control nunca llegó a evaluarse |
| `AADSTS50057` / `AADSTS50053` | Cuenta deshabilitada / bloqueada | Estado de la cuenta, no política |

<mark style="background: #8000E1A6;">La diferencia entre `50126` y `53003` es la diferencia entre «esta contraseña no vale» y «esta contraseña vale y hay una política delante»</mark> — y esa distinción, repetida sobre una matriz de condiciones variadas una a una, reconstruye la política. Es exactamente la misma mecánica que un oráculo booleano en una inyección ciega: la respuesta no te da el dato, pero su *forma* sí.

> [!warning]+ El oráculo tiene zonas sin cartografiar
> Hay informes de campo de `53003` devuelto en tenants donde el administrador asegura no tener ninguna política aplicable, con la hipótesis de que existen protecciones por defecto no documentadas en el flujo de *client credentials*. Es una afirmación de foro, sin confirmar — y por eso es un **objetivo de investigación del proyecto**, no un dato que se pueda poner en el informe. Validarla con un tenant de laboratorio controlado sería un resultado publicable por sí mismo.

# Alcance del proyecto

Tres piezas:

1. **Matriz de condiciones.** Las dimensiones que CA evalúa y que un cliente externo puede variar: `client_id` (clientes públicos de primera parte, cada uno con sus permisos y su trato), plataforma declarada (`User-Agent`, y lo que el flujo implique), ubicación de origen, flujo de autenticación (ROPC, device code, authorization code, client credentials), recurso solicitado (`scope`/`resource`), y tipo de cliente (navegador vs. aplicación).
2. **Sonda con clasificador.** Para cada celda de la matriz, una autenticación mínima cuyo resultado se clasifica por código AADSTS en vez de por éxito/fracaso. **Nunca se consuma el acceso**: el objetivo es la señal, no el token.
3. **Inferidor de políticas.** A partir del patrón de respuestas, deduce la política mínima que lo explica: «existe una política que exige dispositivo conformado para el recurso Exchange desde ubicaciones fuera del rango X, y no aplica al cliente `client_id` Y». La salida es un modelo legible, con su nivel de confianza y las celdas que no se pudieron determinar.

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| - | - |
| Clasificación por código AADSTS, no por éxito | Distinguir «credencial mala» de «credencial buena bloqueada por política» es el fundamento entero |
| Barrido de la matriz de condiciones | Variar una dimensión a la vez es lo que convierte respuestas sueltas en una política inferida |
| Inferencia de la política mínima explicativa | Un modelo legible vale mucho más que un log de 300 intentos; es lo que entra en el informe |
| **Presupuesto de intentos y modo de coste mínimo** | Cada sonda es un evento de inicio de sesión fallido en el tenant; minimizar el número de sondas es un requisito, no una optimización |
| Declaración explícita de lo indeterminado | Las celdas que no se pudieron resolver van marcadas; un mapa con huecos honestos es útil, uno que los esconde es peligroso |

# Funcionalidades secundarias

- **Modo defensivo / validación de postura**: darle la vuelta y usarlo como el *What If* que Microsoft no da completo — comprobar desde fuera que las políticas se comportan como el administrador cree, dependencias de servicio incluidas.
- **Detección de huecos de cobertura**: el hallazgo clásico de M365 es la política que cubre Exchange y Teams pero olvida un recurso o un cliente de primera parte concreto. La matriz lo encuentra por construcción.
- **Diff temporal**: reejecutar tras un cambio de políticas y ver qué se abrió o se cerró. Para purple y para retests.
- **Integración con el modelador OAuth**: compartir el clasificador de tres estados con [[25 - Modelador de máquina de estados OAuth-OIDC]], donde el problema es el inverso (distinguir «el cliente está bien implementado» de «CA lo cortó»).

# Casos de uso y actores

- **Red teamer de M365** antes de gastar credenciales obtenidas: saber qué camino está abierto evita el intento que dispara la alerta.
- **Equipo de identidad / IAM**: validar la postura de CA desde el exterior, que es donde el What If se queda corto.
- **Consultor de assessment de M365**: el mapa de políticas inferido es un entregable por sí mismo, y uno que el cliente no puede producir con las herramientas nativas.

# Qué existe ya y dónde se queda corto

| Herramienta | Qué hace | Por qué no cubre esto |
| - | - | - |
| **What If** (Entra) | Simula el resultado de las políticas para un usuario y condiciones dadas | Requiere ser administrador del tenant, y **no modela las dependencias de servicio** |
| **AADInternals** | Suite de reconocimiento y ataque de Entra, enumeración de tenant incluida | Enumera el tenant, no infiere las políticas de CA por sondeo diferencial |
| **Herramientas de spraying** (TeamFiltration, MSOLSpray y familia) | Prueban credenciales a escala y reportan códigos | Tratan el código como resultado del intento, no como **oráculo** para reconstruir un modelo; y su patrón de uso es el más detectado del tenant |
| **Monkey365 / ScubaGear** | Auditoría de configuración de M365 desde dentro | Leen la configuración con permisos; no la infieren desde fuera |

El hueco: **nadie reconstruye el modelo de CA por sondeo diferencial desde el exterior, con presupuesto de intentos y declaración de incertidumbre**.

# Lo que la defensa de 2026 te va a romper

Este es el proyecto del catálogo con la relación señal/ruido más desfavorable, y conviene decirlo de frente.

- **Cada sonda es un evento que el SOC ve.** Los inicios de sesión fallidos de M365 son de lo más monitorizado que existe, y un barrido de matriz produce exactamente el patrón de un *password spraying*: muchos intentos, poca variedad de contraseñas, mismo origen. <mark style="background: #FF5582A6;">El presupuesto de sondas no es un parámetro de rendimiento, es el límite entre una herramienta de auditoría y un incidente</mark>. Diseñar la inferencia para extraer la máxima información por sonda —elegir la siguiente celda por ganancia de información esperada, no por recorrer la matriz en orden— es el núcleo intelectual del proyecto.
- **Entra ID Protection puntúa el riesgo.** Un patrón de intentos desde un origen nuevo eleva el riesgo del usuario y puede desencadenar bloqueo o exigencia de cambio de contraseña, lo que **contamina el oráculo**: a partir de ese punto las respuestas ya no reflejan la política, sino el estado de riesgo. El clasificador tiene que detectar ese cambio de régimen y parar, igual que el fuzzer de WAF detecta el estrangulamiento.
- **Los defaults se mueven.** El bloqueo del flujo de device code en los *security defaults* de los tenants nuevos desde julio de 2026 es un ejemplo: la misma sonda da resultados distintos según la antigüedad del tenant. El informe tiene que distinguir «esto está bloqueado por política del cliente» de «esto está bloqueado por el defecto de Microsoft», porque solo la primera es mérito suyo.
- **Protecciones no documentadas.** El caso del `53003` sin políticas visibles sugiere que el modelo que se infiere no siempre es el modelo que el administrador escribió. Reportar el comportamiento observado, no la política supuesta.

> [!danger]+ Esto se hace solo contra un tenant autorizado por escrito
> Sondear la autenticación de un tenant de M365 con credenciales reales, aunque no se consuma el acceso, es acceso no autorizado si no está en el alcance. Y es una de las pocas actividades del catálogo que puede **bloquear cuentas reales de usuarios reales** por la vía del lockout. El alcance tiene que nombrar el tenant, las cuentas de prueba, la tasa y la ventana. Ver [[00 - Guardián de alcance para engagements]] y [[01 - Reglas, legalidad y conducta]].

# Por qué Python

`msal` es la librería oficial de Microsoft para hablar con Entra y expone los códigos de error sin procesarlos, que es justo lo que el oráculo necesita; `msgraph-sdk` cubre el lado de validación con permisos cuando se usa en modo defensivo. El resto del proyecto es orquestación de peticiones con control de tasa y un motor de inferencia sobre una matriz, terreno natural de Python. Y `AADInternals`, la referencia del área, es PowerShell: una herramienta en Python es complementaria, no redundante.

# Arquitectura

El diseño correcto no es un barrido: es un **buscador que elige la siguiente pregunta**. Como cada sonda cuesta ruido, la arquitectura gira en torno a un planificador que, dado lo que ya sabe, selecciona la celda cuya respuesta más reduce la incertidumbre — y que se detiene cuando el presupuesto se agota o cuando el oráculo deja de ser fiable.

```mermaid
flowchart TB
  MAT["Matriz de condiciones<br/>(cliente × plataforma × ubicación<br/>× flujo × recurso)"] --> PLAN["Planificador<br/>(siguiente sonda por<br/>ganancia de información)"]
  MOD["Modelo parcial de políticas<br/>+ incertidumbre por celda"] --> PLAN
  BUD["Presupuesto de sondas"] --> PLAN
  PLAN --> PROBE["Sonda de autenticación<br/>(msal, sin consumar el token)"]
  PROBE --> CLS["Clasificador AADSTS"]
  CLS --> REG{"¿Cambió el régimen?<br/>(riesgo elevado, lockout)"}
  REG -->|sí| STOP["PARAR: el oráculo<br/>ya no es fiable"]
  REG -->|no| MOD
  MOD --> INF["Inferidor de la política<br/>mínima explicativa"]
  INF --> RPT["Mapa + confianza<br/>+ celdas indeterminadas"]
```

- **Planificador**: el componente diferenciador. Elige la sonda, no recorre la matriz.
- **Sonda**: autenticación mínima vía `msal`, deliberadamente **sin consumar el token** — se quiere la señal, no el acceso.
- **Clasificador AADSTS**: traduce el código a información sobre la política, y detecta el cambio de régimen.
- **Inferidor**: la política mínima que explica las observaciones, con confianza por celda.

## Por qué el presupuesto de sondas es el problema central

La matriz completa es grande: media docena de clientes de primera parte × tres o cuatro flujos × dos o tres recursos × dos ubicaciones son del orden de cien combinaciones, y cien inicios de sesión fallidos desde un mismo origen son una detección casi segura.

```mermaid
sequenceDiagram
  participant P as Planificador
  participant M as Modelo parcial
  participant E as Entra ID
  participant S as SOC del cliente

  P->>M: ¿qué celda reduce más la incertidumbre?
  M-->>P: (client_id=X, flujo=ROPC, recurso=Exchange)
  P->>E: sonda mínima
  E-->>P: AADSTS50076 (MFA requerida)
  Note over P,M: credencial válida + política de MFA<br/>→ descarta 12 celdas sin sondearlas
  P->>M: actualizar modelo y propagar
  M-->>P: quedan 9 celdas indeterminadas
  E-->>S: evento de inicio de sesión fallido
  Note over S: 1 evento, no 100
  P->>E: sonda siguiente
  E-->>P: AADSTS53003 desde un origen nuevo
  P->>M: ¿es política o es riesgo elevado?
  Note over P: ambigüedad → repetir desde el origen<br/>original antes de concluir nada
```

<mark style="background: #FFB8EBA6;">La propagación es lo que hace viable el proyecto</mark>: una respuesta bien elegida descarta un bloque entero de celdas porque las políticas de CA tienen estructura (se aplican por grupos de aplicaciones y de condiciones, no celda a celda). Un barrido ingenuo gasta cien sondas para aprender lo que un planificador aprende con quince.

Decisión de ingeniería: el modelo de políticas es **explícitamente probabilístico**. Cada celda lleva un estado (`permitido`, `bloqueado`, `requiere control X`, `indeterminado`) y una confianza, y el informe nunca colapsa un `indeterminado` a una afirmación. Es la misma disciplina que la guardia metodológica de [[26 - Auditor de inferencia de pertenencia]]: negarse a afirmar más de lo que los datos sostienen.

# Stack de implementación (Python)

| Capa | Librería | Por qué (fundamento senior) | Alternativa descartada |
| - | - | - | - |
| Autenticación | `msal` | Librería oficial de Microsoft; expone los códigos AADSTS sin procesar, que es el oráculo | Peticiones a mano — se pierden matices de cada flujo |
| Validación defensiva | `msgraph-sdk` | Para el modo con permisos: contrastar el modelo inferido contra las políticas reales | Solo inferencia — sin ground truth no se valida el inferidor |
| Modelo e inferencia | `pydantic` + `networkx` | Estados y confianza por celda como tipos; la propagación entre celdas relacionadas como grafo | Diccionarios sueltos — la propagación se vuelve inmanejable |
| Control de tasa | `tenacity` + planificador propio | El presupuesto de sondas y las pausas son parte de la corrección, no de la cortesía | Bucle sin límite — lockout y detección |
| Salida | `rich` + export JSON | El mapa legible en consola y el modelo para integrarlo en el informe | Solo logs — el entregable es el mapa |

> **Transversal**: `uv`, `ruff`, `mypy --strict`, `rich`/`structlog`, `uv tool`/`pipx` — detalle en [[34 - Estándar de ingeniería del catálogo Python]].

# Plan de implementación por fases

1. **Clasificador AADSTS + sonda mínima (semana 1)**: contra un tenant de laboratorio propio, autenticar en cada flujo y clasificar el resultado por código, sin consumar tokens. Validar que la distinción `50126` / `50076` / `53003` se comporta como se espera.
2. **Modelo probabilístico + propagación**: estados y confianza por celda, y las reglas de propagación que permiten descartar bloques. Aquí se gana la eficiencia.
3. **Planificador por ganancia de información + presupuesto**: la elección de la siguiente sonda y la parada por presupuesto o por cambio de régimen.
4. **Modo defensivo + validación contra ground truth + informe**: contrastar el modelo inferido contra las políticas reales leídas por Graph (el tenant de laboratorio permite el ground truth), medir el acierto, y emitir el mapa con sus huecos.

# Cosas a tener en cuenta

- **No consumar el acceso.** La sonda busca la señal; obtener y usar un token es otra cosa, con otro impacto legal y otro rastro. La herramienta no debe pedir tokens que no necesita.
- **El lockout es un daño real.** Variar condiciones con una credencial equivocada bloquea cuentas de usuarios reales. Usar cuentas de prueba acordadas, y nunca iterar contraseñas (esto no es un spray).
- **Los clientes de primera parte no son equivalentes.** Cada `client_id` público de Microsoft tiene sus permisos preconcedidos y su trato en las políticas; parte del valor del mapa es precisamente mostrar cuál está menos cubierto.
- **El modelo es del comportamiento, no de la configuración.** Lo que se infiere es lo que el tenant *hace*, que puede diferir de lo que el administrador escribió. Esa diferencia es, a menudo, el hallazgo.

# Dónde se tuerce

- **Hacer un barrido.** Es la implementación obvia y convierte la herramienta en un detector de sí misma. El planificador va desde la fase 3, y el presupuesto desde la fase 1.
- **Colapsar la incertidumbre.** Reportar `indeterminado` como `permitido` produce un mapa que lleva al operador justo al intento que quería evitar. Cuatro estados, siempre.
- **Probar contra el tenant del cliente para «ver si funciona».** El laboratorio propio es gratis y da ground truth. Estrenar la herramienta en producción es la forma rápida de generar un incidente y perder el engagement.
- **Confundir defecto de Microsoft con política del cliente.** Hace que el informe felicite al cliente por un control que no ha puesto, y que no detecte el que le falta.

# Fuera de alcance

No es una herramienta de *password spraying* ni itera contraseñas: usa una credencial conocida y válida, acordada con el cliente, y varía las condiciones. No explota los accesos que encuentra abiertos. No cubre Okta ni otros IdP (misma idea, otro oráculo). No lee la configuración del tenant por Graph salvo en el modo defensivo explícito, donde se usa como ground truth.

# El entregable

**Criterio de terminado.** Contra un tenant de laboratorio con tres políticas de CA configuradas a propósito (una que exige MFA por recurso, una que bloquea por ubicación, y una con una exclusión de cliente deliberada), `cainfer` reconstruye las tres a partir de los códigos AADSTS, encuentra la exclusión, declara como indeterminadas las celdas que no pudo resolver, y lo hace **con menos de un tercio de las sondas que necesitaría un barrido completo** — todo contrastado contra las políticas reales leídas por Graph.

**La métrica de impacto.** <mark style="background: #FF5582A6;">Sondas por política correctamente inferida</mark>. Es la cifra que captura exactamente lo que el proyecto aporta: «el barrido completo necesita 104 autenticaciones fallidas para mapear este tenant; `cainfer` lo hace con 17, y acierta las tres políticas». Un número bajo aquí significa menos eventos en el SIEM del cliente, menos riesgo de lockout y menos probabilidad de quemar el acceso — las tres cosas que al operador le importan. La métrica de corrección que la acompaña: **cero celdas reportadas como permitidas que en realidad estén bloqueadas**, contrastadas contra el ground truth.

**El laboratorio.** Un tenant de Entra ID gratuito o de desarrollo con las tres políticas plantadas, cuentas de prueba, y —esto es lo que lo hace valioso— **acceso administrativo propio para leer las políticas por Graph** y tener ground truth. Sin ground truth no se puede medir un inferidor. Un segundo perfil con los *security defaults* activos, para distinguir qué bloquea Microsoft de qué bloquea la política.

**La demo.** El mapa junto a la verdad. Treinta segundos: dos tablas lado a lado, la política real leída del portal y la inferida desde fuera, con las celdas coincidentes en verde y las indeterminadas en gris — y el contador de sondas en una esquina. El README abre con el desequilibrio: *el defensor ve sus políticas en un portal; el atacante las descubre chocando contra ellas, y cada choque es una alerta. Esta herramienta reduce los choques necesarios en un orden de magnitud*.

# Conexiones en el vault

Es la pieza de nube del catálogo y se apoya en el sub-tema de identidad híbrida: [[74 - Identidad híbrida - el puente on-prem y la nube]], [[76 - Del on-prem a la nube]], [[77 - El Primary Refresh Token]] (el destino de la cadena de device code que motiva parte de la matriz) y [[79 - Detección y OPSEC en identidad híbrida]], que es la contraparte defensiva directa. Comparte el clasificador de estados y el territorio de flujos OAuth con [[25 - Modelador de máquina de estados OAuth-OIDC]]; la disciplina de no afirmar más de lo que los datos sostienen, con [[26 - Auditor de inferencia de pertenencia]]; y el presupuesto de ruido como requisito de diseño, con [[21 - Pre-mortem de detección]]. El recon previo del tenant conecta con [[02 - Recursos cloud]] y [[25 - Cloud asset recon]].

> [!info]+ Fuentes
> - Microsoft Learn, [Microsoft Entra authentication and authorization error codes](https://learn.microsoft.com/entra/identity-platform/reference-error-codes) — la referencia autoritativa de los códigos AADSTS que forman el oráculo (consultado 2026-12-27).
> - Microsoft Learn, [Troubleshooting sign-in problems with Conditional Access](https://learn.microsoft.com/entra/identity/conditional-access/troubleshoot-conditional-access) — los códigos asociados a CA, y la advertencia de que el What If no modela las dependencias de servicio.
> - AADInternals — la referencia de reconocimiento de Entra, en PowerShell, sobre la que este proyecto es complementario.
