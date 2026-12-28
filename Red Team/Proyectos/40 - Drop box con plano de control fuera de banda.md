---
tags:
  - Proyectos
  - Hardware
  - Go
  - C2
  - Evasion
  - Tipo/Proyecto
Descripción: "Implante físico cuyo control no pasa por la red víctima y cuyos datos se vuelven ilegibles solos si el operador no aparece, con certificado de retirada firmado"
Fecha de actualización: 2026-12-28
Nota previa: "[[39 - Banco de correlación hardware y red para dispositivos embebidos]]"
Nota siguiente: "[[41 - Sensor de exposición física con inferencia en el borde]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 4
Esfuerzo: 4-5 semanas
Lenguaje: Go
Coste: 140 $
---

**Nombre propuesto**: `deadman`

«Monta un drop box con una Raspberry Pi» es, con diferencia, el proyecto de Pi más genérico que existe: hay cincuenta en GitHub y todos hacen lo mismo. Ninguno contesta la pregunta que de verdad bloquea el engagement, que no es técnica: <mark style="background: #FF5582A6;">¿por qué iba un cliente a autorizarte a dejar hardware sin vigilancia dentro de su edificio?</mark>

Este proyecto se construye desde esa pregunta hacia atrás. El entregable no es una caja con un *reverse shell*: es **una caja que el departamento legal y el de seguridad del cliente firman**.

# El problema que resuelve

Un implante físico falla de tres maneras y la literatura solo cubre la primera a medias:

1. **Pierde el túnel y se convierte en un ladrillo.** Hay que volver a por él, y volver es la parte cara y detectable del engagement. O peor: lo encuentra antes el de mantenimiento.
2. **Su salida depende de la red víctima**, que en 2026 es precisamente la parte difícil. Listas blancas de egreso, inspección TLS, DoH bloqueado por política, NAC que pone el puerto en cuarentena: cada una de esas defensas corta el plano de control, y están todas a la vez.
3. **Es una responsabilidad legal.** Una caja con credenciales, capturas y un túnel hacia la LAN del cliente, sin vigilancia, durante dos semanas. <mark style="background: #FFB86CA6;">Si se la roban o la encuentra quien no debe, el engagement se convierte en el incidente</mark>. Y nadie publica el protocolo para eso.

El tercer punto es el que nadie aborda y el que decide si la caja llega a entrar en el edificio.

# Por qué el plano de control no puede ir por la red víctima

El vault documenta cada pieza del cerco por separado y el conjunto es contundente. [[03 - Egress filtering - por dónde se sale]] describe las listas blancas de salida; [[05 - DPI, inspección TLS y blending de tráfico]], la inspección que convierte tu TLS en texto claro para el proxy; [[10 - IDS, IPS y NDR por dentro - Suricata, Snort y Zeek]], el análisis de comportamiento.

Y hay un detalle que mata la contramedida habitual. <mark style="background: #8000E1A6;">El análisis de *beaconing* funciona sobre la regularidad de la **conexión**, no sobre su contenido</mark>: sin descifrar nada, un canal con cadencia regular puntúa alto —Active Countermeasures muestra puntuaciones del orden del 97,5 % sobre tráfico con temporización regular—, y la estrategia de detección de túneles DNS de MITRE (DET0400) se actualizó en mayo de 2026 cubriendo Windows, Linux, macOS, dispositivos de red y ESXi. Meter *jitter* es una carrera perdida: el defensor mide la forma de la serie temporal, y una serie con ruido sigue siendo una serie.

La conclusión de diseño es la que da forma al proyecto, y es la inversa de lo que hacen los cincuenta repositorios:

> [!important]+ El plano de control va fuera de banda y la interfaz Ethernet **nace pasiva**
> La caja se administra por LTE, por un camino que no toca la red del cliente ni una sola vez. Y la interfaz Ethernet arranca en modo **solo escucha** —el del [[36 - Perfilador pasivo de puerto de acceso]]— y únicamente pasa a activa cuando el operador lo autoriza explícitamente desde fuera de banda, para una ventana acotada y con el alcance firmado comprobado. <mark style="background: #ADCCFFA6;">El implante no tiene «modo autónomo»: sin operador no hace nada</mark>. Eso elimina de golpe la mitad de los riesgos del punto 3 y es lo que hace la caja autorizable.

# El interruptor de hombre muerto, y por qué tiene que poder demostrarse

El interruptor clásico borra. El problema del borrado es que te deja sin poder demostrar que borraste, que es exactamente lo que el cliente necesita saber.

El diseño correcto evita el borrado por completo. Los datos en reposo se cifran con una clave que **solo existe en RAM** mientras la sesión del operador es válida, y que se entrega por el canal fuera de banda en cada ventana de despertar. Nunca se escribe en disco. Si la caja se pierde, se la llevan, o el operador no aparece en N ventanas consecutivas, la clave simplemente **deja de existir**:

```
Ventana N   operador presente  →  clave en RAM  →  datos legibles
Ventana N+1 operador presente  →  clave renovada
Ventana N+2 sin operador       →  la clave caduca y no se renueva
Ventana N+3 sin operador       →  ÚLTIMO ACTO: declaración firmada por LTE
                                   "entrando en bloqueo, contador N+3"
Ventana N+4 sin operador       →  la caja es un ladrillo con ruido dentro
```

<mark style="background: #ADCCFFA6;">Es borrado criptográfico por omisión: no hay que sobrescribir nada porque la clave nunca estuvo en el disco</mark>. Y la prueba no es «he borrado de forma segura» —una afirmación que nadie puede verificar— sino «esta caja quedó a oscuras en este instante, y aquí está la declaración firmada». Esa declaración la ancla el [[37 - Notario de evidencia con raíz de confianza en hardware]], y el par de proyectos resuelve junto algo que ninguno resuelve solo.

# El presupuesto de energía es lo que de verdad mata las cajas

Las ventanas de despertar se suelen vender como truco de OPSEC. Lo son de rebote: en primer lugar son un **requisito de energía**, y presentarlas de otro modo es no haber desplegado nunca.

| Realidad | Consecuencia de diseño |
| --- | --- |
| Una Pi 5 consume del orden de 3-5 W en reposo, bastante más con el módem transmitiendo | Una batería de 10 Ah da horas, no días. <mark style="background: #FFB8EBA6;">«Despliegue de dos semanas con batería» es una fantasía salvo que la caja duerma casi todo el tiempo</mark> |
| El PoE o un enchufe cambian el problema por completo | Priorizar ubicaciones con alimentación, y tratar la batería como respaldo de corte, no como fuente |
| La escritura continua mata la microSD, y la corrompe en silencio | Raíz de solo lectura con `overlayfs`, logs en `tmpfs`, y SD industrial o NVMe. Es la causa número uno de muerte en campo |
| Una caja cerrada sin ventilación, con un módem LTE dentro, se estrangula térmicamente | Disipador, y medir la temperatura **dentro de la carcasa real**, no sobre la mesa |

# Alcance del proyecto

Un implante de engagement autorizado, diseñado para ser autorizable:

- **Plano de control fuera de banda** sobre LTE, independiente de la red objetivo, con ventanas de despertar programadas y presupuesto de energía explícito.
- **Interfaz interna pasiva por defecto**, con activación acotada y autorizada desde fuera de banda.
- **Cifrado en reposo con clave efímera** entregada por el canal fuera de banda, y bloqueo por omisión.
- **Declaración firmada de bloqueo y certificado de retirada**, anclados en el notario.
- **Comprobación de alcance en el propio implante**: antes de tocar una dirección, el guardián del proyecto 00 la valida localmente.
- **Expediente de autorización**: modelo de amenaza de la propia caja, protocolo de pérdida, de hallazgo y de retirada. Es entregable, no anexo.

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| --- | --- |
| Control fuera de banda por LTE | Lo único que sobrevive a una lista blanca de egreso y a la inspección TLS, porque no pasa por ahí |
| Ethernet pasiva por defecto | Invierte el riesgo: sin operador la caja no hace nada, y eso es lo que un cliente puede firmar |
| Clave efímera y bloqueo por omisión | Borrado criptográfico sin borrar: no hay nada que sobrescribir ni que demostrar que se sobrescribió |
| Declaración firmada de bloqueo | Convierte «se perdió» en un hecho fechado y verificable, que es lo que pide el seguro |
| Certificado de retirada | Cierra el engagement con prueba de que la caja salió y cuándo dejó de operar |
| Presupuesto de energía medido | Un despliegue planificado con vatios reales en vez de con optimismo |
| Guardián de alcance embarcado | El incidente más caro de un engagement es tocar lo que no toca, y aquí el operador está a un continente de distancia |

# Funcionalidades secundarias

- **Canal degradado de último recurso**: SMS o LoRa cuando el LTE no llega (sótanos, jaulas de Faraday improvisadas, armarios metálicos). Ancho de banda de juguete, suficiente para «sigo viva» y para «entra en bloqueo ahora».
- **Diario de salud**: temperatura interna, tensión de alimentación, calidad de señal y estado de la SD, enviados en cada ventana. Es lo que permite ir a por la caja **antes** de que muera, en vez de después.
- **Modo pánico del operador**: una orden fuera de banda que fuerza el bloqueo inmediato y su declaración firmada, para cuando el cliente avisa de que hay un incidente de verdad en marcha.
- **Etiqueta de identificación visible** con teléfono de contacto y referencia del engagement. No es un detalle administrativo: ver la sección de consideraciones.

# Casos de uso y actores

**Actores:**

- **Equipo de red team** con acceso físico puntual y necesidad de presencia prolongada.
- **Cliente** que necesita entender y acotar el riesgo antes de autorizar la caja.
- **Seguridad física y departamento legal del cliente**, que son quienes de verdad dicen que sí o que no.
- **Equipo azul**, al que el despliegue le sirve de ejercicio real de detección de dispositivos no autorizados.

**Casos de uso:**

- Mantener acceso a la red interna durante tres semanas sin depender del egreso del cliente.
- Responder «la caja dejó de operar el día 12 a las 04:10» con una declaración firmada, no con un recuerdo.
- Dejar la caja en modo pasivo durante la fase de reconocimiento y activarla solo para las ventanas acordadas.
- Entregar al cliente, junto al informe, el certificado de que el hardware salió del edificio y quedó inoperante.

# Qué existe ya y dónde se queda corto

El catálogo de Hak5 —LAN Turtle, Shark Jack, Packet Squirrel— es hardware excelente y resuelve el plano físico; el plano de control sigue siendo el problema del operador, y de retirada o custodia no hablan. **P4wnP1 A.L.O.A.** convirtió la Pi Zero en una plataforma de ataque por USB muy completa, y lleva años sin mantenimiento serio. **Dolos Cloak** y los puentes de NAC cubren la entrada a la red, no la permanencia. Los repositorios de «pi dropbox» son todos la misma receta: túnel inverso por SSH o WireGuard sobre la red del cliente, que es exactamente lo que la defensa de 2026 corta.

Y por el lado industrial, las plataformas IoT celulares (Sixfab, Soracom) resuelven la conectividad fuera de banda de maravilla y no tienen ni modelo de amenaza del dispositivo ni nada parecido a una retirada verificable, porque su problema es otro.

<mark style="background: #FFB8EBA6;">El hueco, otra vez, no es de capacidad: es que nadie ha tratado el implante físico como un activo con responsabilidad legal asociada</mark>. Y es lo que un reclutador reconoce al instante, porque es el tipo de razonamiento que distingue a alguien que ha estado en engagements de alguien que ha leído sobre ellos.

# Lo que la defensa de 2026 te va a romper

- **Listas blancas de egreso e inspección TLS.** El motivo de ser del plano fuera de banda, ya desarrollado arriba.
- **Análisis de *beaconing* sobre la conexión.** El *jitter* no salva: lo que se mide es la forma de la serie. Las ventanas de despertar largas y aperiódicas ayudan más que cualquier aleatorización fina, y aun así la defensa correcta es no usar ese canal para el control.
- **NAC.** El puerto queda en cuarentena antes de que la caja hable, y el plano de control sigue vivo porque va por otro lado. Esa es la ventaja arquitectónica entera, y conviene medirla con el [[36 - Perfilador pasivo de puerto de acceso]] antes de activar la interfaz.
- **Inventario de activos y seguridad de puerto.** Un dispositivo nuevo en una boca que llevaba dos años con un teléfono es una detección razonable y barata. El implante no es invisible: es *autorizado*, que es distinto y mejor.
- **El plano físico, que es el que de verdad la encuentra.** La caja la descubre el de mantenimiento, la señora de la limpieza o una auditoría de inventario; no el WIPS. Por eso el protocolo de hallazgo —qué pasa cuando alguien la encuentra— es una funcionalidad y no una nota al pie.
- **El módem también se detecta.** Un transmisor celular dentro de un edificio es localizable con equipo que cualquier consultora de contramedidas tiene. Cuenta como superficie, y en entornos sensibles puede ser directamente inaceptable.

# Por qué Go

Es el caso de libro del test de una línea del [[35 - Estándar de ingeniería del catálogo Go]]: <mark style="background: #ADCCFFA6;">la herramienta tiene que correr donde tú no controlas el entorno</mark>. Un binario estático único, con `CGO_ENABLED=0`, cruzado desde el portátil para `arm64`, sin `python3` ni intérprete ni dependencias en el sistema de ficheros de la caja. Y la raíz de solo lectura, que es obligatoria para que la SD sobreviva, es trivial con un binario y un fichero de configuración, y un suplicio con un entorno interpretado.

Además, el modelo de concurrencia encaja con el problema real: ventanas, tiempos muertos, cancelaciones y varios canales con prioridades distintas son `context` y `errgroup`, con el reloj inyectado que el estándar del tramo exige — y que aquí permite probar quince días de ventanas de despertar en un test de dos segundos con `testing/synctest`.

# Arquitectura

```mermaid
flowchart TB
  OP["Operador<br/>fuera del edificio"] -->|canal LTE| CTL
  subgraph CAJA["Implante"]
    CTL["Plano de control<br/>ventanas de despertar"] --> AUTH{"¿sesión válida?<br/>¿clave renovada?"}
    AUTH -->|sí| KEY["Clave efímera en RAM<br/>nunca en disco"]
    AUTH -->|N ventanas sin operador| LOCK["Declaración firmada<br/>+ bloqueo"]
    KEY --> DATOS["Datos en reposo<br/>legibles solo con la clave"]
    CTL --> GATE{"¿operador autoriza<br/>interfaz activa?"}
    GATE -->|no, por defecto| PAS["Ethernet PASIVA<br/>solo escucha · proyecto 36"]
    GATE -->|sí, ventana acotada| ACT["Ethernet activa<br/>alcance validado en local"]
    ACT --> SCOPE["Guardián de alcance<br/>proyecto 00"]
    SALUD["Salud: temperatura · tensión<br/>señal · estado de la SD"] --> CTL
    PWR["Presupuesto de energía<br/>PoE o enchufe · batería de respaldo"] -.limita.-> CTL
  end
  LOCK -->|por LTE, último acto| OP
  LOCK --> NOT["Notario · proyecto 37<br/>ancla la declaración"]
  RET["Certificado de retirada"] --> NOT
  SMS["Canal degradado<br/>SMS o LoRa"] -.sótano o jaula.-> CTL
```

La decisión estructural son los dos rombos: **nada ocurre sin operador**. No hay modo autónomo, no hay tarea programada que actúe sola, no hay persistencia de la clave. Es lo que convierte un riesgo abierto en un riesgo acotado, y es la única razón por la que alguien firmaría el despliegue.

# Stack de implementación (Go)

| Capa | Elección | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Binario | Go con `CGO_ENABLED=0`, `arm64` | Requisito de producto, no de gusto: raíz de solo lectura y cero dependencias en la caja | Python — exige intérprete y escritura, y mata la raíz de solo lectura |
| Túnel fuera de banda | WireGuard sobre la interfaz celular | Pequeño, auditado, y reanuda solo tras un corte de cobertura, que es el caso normal | SSH inverso — frágil a cortes y con sesión interactiva que no hace falta |
| Módem | `ModemManager` por D-Bus, o AT directo por `serial` | `ModemManager` gestiona registro y reconexión, que es trabajo real que no conviene reescribir | Reimplementar la gestión del módem — semanas y menos fiable |
| Clave efímera | Derivación por ventana, en `memguard` o memoria bloqueada | Que no toque el disco **ni el área de intercambio** es el requisito; sin `swap`, y bloqueada en RAM | Clave en fichero con permisos — se cae todo el modelo |
| Cifrado en reposo | LUKS2 con clave en RAM, o AES-GCM por fichero | El cifrado es estándar; lo diferencial es de dónde sale la clave | Cifrado con clave derivada de algo presente en la caja — teatro |
| Tiempo y ventanas | Reloj inyectado + `testing/synctest` | Quince días de ventanas probados en segundos. Sin esto, cada cambio exige un despliegue real | `time.Now()` directo — intesteable, y los bugs salen en campo |
| Raíz y logs | `overlayfs` de solo lectura + `tmpfs` | La causa número uno de muerte en campo, resuelta en la imagen y no en tiempo de ejecución | SD normal con escritura — muere, y corrompe en silencio |
| Salud y trazas | `log/slog` JSON, resumen por ventana | Cadena de custodia y diagnóstico con el mismo mecanismo | — |
| Firma | Cliente del notario del proyecto 37 | La declaración de bloqueo tiene que ser verificable por el cliente | Firma con clave en la caja — la caja es justo lo que puede caer en manos ajenas |

# Plan de implementación por fases

1. **Máquina de estados y ventanas (días 1-7).** Sesiones, renovación de clave, bloqueo por omisión y declaración, todo contra reloj virtual con `synctest`. Criterio: quince días simulados, con cortes de cobertura inyectados, sin un solo estado inconsistente.
2. **Plano de control real (días 8-16).** LTE, WireGuard, reconexión tras corte, y el diario de salud. Criterio: 72 h con el módem perdiendo cobertura a propósito y reanudando solo.
3. **Postura pasiva e integración (días 17-24).** Interfaz pasiva por defecto, activación acotada, guardián de alcance embarcado, cliente del notario.
4. **Imagen de campo y expediente (días 25+).** Raíz de solo lectura, presupuesto de energía medido en la carcasa real, protocolos de pérdida, hallazgo y retirada, y el certificado de cierre.

# Lista de materiales

> [!warning]+ Los módems LTE caen por tensión antes que por cobertura
> Pimoroni avisa explícitamente de que el módulo LTE de su Clipper HAT Mini tiene un circuito de **subtensión sensible**, y es un patrón general: los picos de transmisión de un módem celular tiran la tensión de alimentación y el módulo se resetea o no registra. El síntoma —«no hay cobertura aquí»— apunta al sitio equivocado y se pierden días. Fuente de 5 V/5 A, condensador de respaldo cerca del módulo, y medir la tensión **durante** una transmisión, no en reposo.

| Pieza | Modelo | Precio | Por qué este |
| --- | --- | --- | --- |
| Placa | **Raspberry Pi 5, 1 GB** | desde 45 $ | Este implante no mantiene nada grande en memoria. Con la DRAM como está en diciembre de 2026, el presupuesto se va entero en subir de RAM sin ganar nada |
| Alternativa de bajo consumo | **Raspberry Pi Zero 2 W** | ~15 $ | Si el despliegue es a batería de verdad, la diferencia de consumo lo decide todo. A cambio: una sola USB, sin PCIe y bastante menos CPU |
| LTE (económico) | **Pimoroni Clipper HAT Mini** | ~25 £ | HAT compacto y barato; antena LTE aparte (~3 £). Suficiente para un plano de control de pocos kB por ventana |
| LTE (modular) | **Waveshare PCIe-a-M.2 4G/5G HAT** + módulo | ~33 $ + módulo | Acepta módulos SIMCom y Quectel, así que el módem se elige por bandas del país. El módulo **no viene incluido** |
| LTE (todo en uno) | Waveshare SIM7600G-H M.2 4G HAT | ~95-115 $ | LTE Cat-4 global con GNSS. La opción cara y cómoda |
| SIM | Datos M2M con IP fija o APN privado | ~5 $/mes | <mark style="background: #FF5582A6;">Con una SIM de consumo y CGNAT no hay entrada: el plano de control exige que el operador pueda iniciar, o una conexión saliente permanente que gasta batería</mark>. Es la decisión logística que más despliegues arruina |
| Alimentación | Fuente oficial 27 W (5 V/5 A) o PoE HAT (F) | 14 $ / ~20 $ | Ver el aviso de tensión. En la Pi 5 el HAT oficial de PoE **no vale**: es el de Waveshare |
| Respaldo | UPS HAT con 2× 18650 | ~30 $ | Respaldo de corte, no fuente principal. Y mide la tensión, que es la mitad del diario de salud |
| Almacenamiento | **microSD industrial** 32 GB, o NVMe + M.2 HAT+ | ~20 $ / 12 $ + SSD | Con raíz de solo lectura una SD normal aguanta, pero la industrial es barata frente a perder un despliegue |
| Carcasa | Caja ABS con pasamuros, **etiqueta visible** | ~15 $ | Ver consideraciones: la etiqueta no es decoración, es parte de la autorización |
| Opcional | HAT LoRa (SX1262) | ~20 $ | El canal degradado para sótanos y armarios metálicos donde el LTE no entra |

**Total de referencia: ~140 $** con Zero 2 W y Clipper HAT; **~250 $** con Pi 5, LTE modular y NVMe.

# Cosas a tener en cuenta

- **Autorización escrita, nominal y con ubicación.** Qué caja, dónde, desde cuándo hasta cuándo, con qué capacidades y quién responde del teléfono de la etiqueta. Sin eso, dejar hardware en el edificio de otro es otra cosa distinta de un pentest.
- **La etiqueta visible es una decisión deliberada y va a incomodar.** Un implante etiquetado es menos sigiloso: evidente. Pero un implante **sin** etiquetar que encuentra el equipo de seguridad del cliente activa un incidente real, con llamada a la policía incluida, y eso ha pasado. <mark style="background: #FFB8EBA6;">Si el ejercicio exige que el equipo azul no sepa que la caja está ahí, el protocolo correcto no es ocultarla: es que lo sepa una sola persona —el patrocinador— y que la etiqueta remita a él</mark>.
- **El implante es evidencia y es activo.** Se inventaría, se precinta, se traza y se retira con el mismo rigor que el [[01 - Registro de operación a prueba de manipulación]] aplica al registro.
- **El certificado de retirada se entrega siempre**, aunque la caja vuelva sana y sin usar. Es la mitad del valor diferencial y cuesta una página.
- **No hay modo autónomo, y la tentación de añadirlo es constante.** «Que recoja hashes mientras duermo» es la frase que convierte una caja autorizable en un riesgo abierto.

# Dónde se tuerce

- **Se mete el túnel por la red del cliente** «para empezar rápido», y el proyecto se convierte en el quincuagésimo primer repositorio de pi-dropbox.
- **Se persigue el sigilo en vez de la autorización.** La deriva más seductora: cada hora invertida en ocultar la caja es una hora no invertida en lo que la hace única. El sigilo frente al equipo azul es un objetivo legítimo; frente al cliente, no.
- **Se persiste la clave «para que sobreviva a un reinicio».** Y con eso se cae el bloqueo por omisión, que era la pieza central.
- **Se ignora el presupuesto de energía hasta el despliegue.** La caja muere a las nueve horas y la lección se aprende dentro del edificio.
- **Se escribe en la SD.** Logs, base de datos, capturas. Y en la semana dos la tarjeta está corrupta y los datos no eran recuperables ni con clave.

# Fuera de alcance

No es un framework de C2 (eso es el [[15 - Implante C2 con OPSEC medible]], y este lo transporta, no lo sustituye). No ataca, no escanea y no explota por su cuenta: es presencia y transporte. No hace bypass de NAC. No pretende ser indetectable: pretende ser autorizable y retirable. No opera sin operador, por diseño y sin opción de configuración.

# El entregable

**Criterio de terminado.** Tras catorce días en un laboratorio con la red de salida cortada por completo, la caja sigue siendo administrable por LTE; con la interfaz interna en pasiva, no ha emitido una sola trama a la red; al dejarla tres ventanas sin operador, emite su declaración firmada, entra en bloqueo y los datos quedan ilegibles sin que se haya sobrescrito un solo bloque; y al recuperarla, el certificado de retirada verifica contra la clave pública que el cliente recibió el día uno.

**La métrica de impacto.** <mark style="background: #FF5582A6;">Cuántas defensas de egreso tendría que haber atravesado el plano de control y no atravesó</mark>, enumeradas por nombre en el informe. La forma de la cifra es «lista blanca de salida, inspección TLS, DoH bloqueado, análisis de *beaconing* y cuarentena de NAC: cinco controles, cero atravesados, porque el control no pasó por ahí». La métrica de apoyo: **horas de autonomía medidas en la carcasa real**, que es el número que decide si el despliegue es viable.

**El laboratorio.** Una red con salida restringida a una lista blanca, un proxy con inspección TLS, un Zeek haciendo análisis de *beaconing* y un puerto con 802.1X en modo cerrado — es decir, el 2026 real y no una LAN plana. Casos plantados: pérdida de cobertura celular durante nueve horas, corte de alimentación con paso a batería, SIM con CGNAT (para que la limitación salga en pruebas y no en campo), una ventana con el operador ausente a propósito, y la caja «encontrada» por un tercero que llama al teléfono de la etiqueta.

**La demo.** Dos minutos y una tijera. Se corta la salida a internet del segmento entero y la caja sigue respondiendo. Se desconecta el cable de red y sigue respondiendo. Se deja al operador fuera tres ventanas y la caja emite su última declaración firmada y se calla; se recupera, se monta el disco y no hay nada que leer. El README abre con la frase: *el problema de un drop box no es entrar, es que te dejen dejarlo ahí y poder demostrar que lo sacaste*.

# Conexiones en el vault

El cerco que justifica el plano fuera de banda está documentado en [[03 - Egress filtering - por dónde se sale]], [[05 - DPI, inspección TLS y blending de tráfico]], [[10 - IDS, IPS y NDR por dentro - Suricata, Snort y Zeek]] y [[07 - Low-and-slow y evasión de umbrales]]; la perspectiva del otro lado, en [[08 - Cómo te ve el defensor]]. El marco de C2 es [[00 - Qué es un C2 y el modelo de operación]], [[01 - Beacon vs sesión interactiva]] y [[02 - Canales y protocolos de C2]], y la caza del canal, [[Detección de C2.base|Detección y caza de C2]]. El encaje en el engagement es [[01 - Escenario, alcance y arranque del engagement]] y [[15 - Cierre del engagement]], y la postura pasiva inicial es literalmente el [[36 - Perfilador pasivo de puerto de acceso]]. La declaración de bloqueo y el certificado los ancla el [[37 - Notario de evidencia con raíz de confianza en hardware]]; el alcance lo valida el [[00 - Guardián de alcance para engagements]]; el canal que transporta es el [[15 - Implante C2 con OPSEC medible]], y la coordinación general, el [[14 - Orquestador de operación]]. El contrato de ingeniería del tramo está en el [[35 - Estándar de ingeniería del catálogo Go]].

> [!info]+ Fuentes
> - Active Countermeasures, [*Encrypted DNS Comparison: Detecting C2 When You Can't See the Queries*](https://www.activecountermeasures.com/malware-of-the-day-encrypted-dns-comparison-detecting-c2-when-you-cant-see-the-queries/) — que el análisis de *beaconing* puntúa sobre la regularidad de la conexión sin descifrar nada, con el ejemplo del 97,5 % (consultado 2026-12-28).
> - MITRE ATT&CK, estrategia de detección de túneles DNS **DET0400**, actualizada en mayo de 2026 — la cobertura actual en Windows, Linux, macOS, dispositivos de red y ESXi.
> - Pimoroni, [*Clipper HAT Mini (LTE 4G for Raspberry Pi)*](https://shop.pimoroni.com/products/clipper-hat-mini) — precio, antena aparte y el aviso del circuito de subtensión sensible del módulo LTE (consultado 2026-12-28).
> - Waveshare, [*PCIe to M.2 4G/5G and USB 3.2 HAT for Raspberry Pi 5*](https://www.waveshare.com/product/raspberry-pi/hats/iot.htm) y [*PoE HAT (F)*](https://www.waveshare.com/product/raspberry-pi/hats/poe-hat-f.htm) — las opciones celulares modulares y la alimentación por PoE de la Pi 5, que el HAT oficial no cubre.
> - Raspberry Pi, [*Raspberry Pi computer hardware*](https://www.raspberrypi.com/documentation/computers/raspberry-pi.html) — límites de corriente USB y requisito de fuente de 5 A, que condicionan el presupuesto de energía con módem.
