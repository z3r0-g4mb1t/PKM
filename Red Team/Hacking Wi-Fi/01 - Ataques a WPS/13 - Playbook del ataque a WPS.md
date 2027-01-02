---
tags:
  - Wi-Fi/WPS
  - Pentesting/Explotacion
  - Tipo/Playbook
Descripción: "El procedimiento contra WPS ordenado por intentos consumidos, no por potencia: del recon pasivo a la PSK, sin quemar el objetivo por el camino"
Fecha de actualización: 2027-01-02
Nota previa: "[[12 - Arsenal y estado de WPS en 2026]]"
Nota siguiente:
Area: "[[WPS.base|WPS]]"
---

WPS es el atajo: cuando funciona, <mark style="background: #ADCCFFA6;">devuelve la `WPA-PSK` en claro y no depende en absoluto de la fortaleza de la contraseña</mark> — una PSK de 63 caracteres aleatorios cae igual que `12345678`. Por eso la comprobación de WPS va antes que cualquier intento de captura de handshake, y por eso este playbook empieza por una fase que no transmite nada y termina, si hace falta, abandonando el vector sin haber quemado el objetivo.

> [!important]+ Las tres reglas de este procedimiento
> **1 · El orden es por intentos consumidos, no por potencia.** PIN nulo, Pixie Dust, PINs derivados del BSSID, y solo al final la fuerza bruta. <mark style="background: #FF5582A6;">Ir directo a las 11.000 combinaciones es lo que enseña el material clásico y es la peor decisión posible</mark>: horas de tráfico, riesgo alto de bloquear el AP para el resto del engagement y ruido garantizado.
>
> **2 · El bloqueo por intentos es una defensa contra el volumen, no contra la técnica.** Un AP que se bloquea al tercer fallo sigue siendo completamente vulnerable a Pixie Dust, al PIN nulo y a un PIN derivado del BSSID, porque ninguno de los tres llega a fallar.
>
> **3 · Todo el recon es pasivo, así que la fase de decisión es gratis.** Versión, modo, estado de bloqueo, fabricante y modelo salen de los beacons. <mark style="background: #8000E1A6;">Se decide el vector entero sin emitir un solo paquete</mark>.

```mermaid
flowchart TD
    A["wash -i mon0<br/>(pasivo, cero tramas)"] --> B{"¿Hay WPS?"}
    B -->|"No"| Z["Descartar: handshake o PMKID"]
    B -->|"Sí"| C{"¿Lck?"}
    C -->|"Yes"| D["Bloqueado: solo valen<br/>los vectores de 1 intento"]
    C -->|"No / Unspecified"| E["Leer vendor, model_name<br/>y modo de configuración"]
    D --> F
    E --> F["1 · PIN nulo: -p ''<br/>un intento"]
    F -->|"PSK"| W["PSK en claro"]
    F -->|"Falla"| G["2 · Pixie Dust: -K<br/>un intercambio, hasta M3"]
    G -->|"PIN"| H["Canjear: -p PIN<br/>un intento limpio"]
    H --> W
    G -->|"pin not found"| I{"¿Descartadas las<br/>causas que no son<br/>el chipset?"}
    I -->|"Falta -u en Realtek"| G
    I -->|"Sí"| J["3 · PINs derivados:<br/>wpspin sin -A,<br/>--max-attempts=1"]
    J -->|"PIN"| H
    J -->|"Falla"| K{"¿El AP<br/>bloquea?"}
    K -->|"No"| L["4 · Fuerza bruta 11.000<br/>con -M y -d"]
    L --> W
    K -->|"Sí"| M{"¿Contador<br/>por MAC?"}
    M -->|"Sí"| N["Cambiar MAC y reintentar"]
    N --> J
    M -->|"No"| O["Esperar al desbloqueo,<br/>o dejar un vigilante PBC"]
    O -->|"No cede"| Z
```

# Señales

| Señal literal | Qué significa | Acción |
| - | - | - |
| Columna `WPS` con `1.0 LAB` | <mark style="background: #FF5582A6;">El PIN es el de fábrica, impreso en la pegatina y nunca cambiado</mark> | El escenario donde los generadores por fabricante aciertan más; y donde un PIN de etiqueta funciona |
| `DISP` en vez de `LAB` | El PIN se genera y se muestra en el panel de administración | El de la etiqueta puede no valer — aunque en muchos modelos sigue funcionando igual |
| `PBC` a secas en el modo anunciado | No descarta el ataque de PIN | La certificación **obliga** a soportar el método PIN aunque el AP anuncie el botón: merece la pena intentarlo |
| `wps_version: 32` en `wash -j` | Es hexadecimal: `0x20` = versión **2.0** | La 1.0 aparece como `16` (`0x10`) |
| `wps_state: 2` | *Configured*: el AP ya tiene red configurada | `1` sería recién sacado de la caja |
| `wps_locked: 0` | **No bloqueado, confirmado por el AP** | El único valor que confirma que se puede atacar |
| `wps_locked: 2` | <mark style="background: #FFB8EBA6;">*Unspecified*: el AP no publica el atributo</mark>, no «no bloqueado» | Lo habitual es que no lo esté, pero no es confirmación: la única certeza es probar un PIN |
| Llega `M1`, `M3` y luego `WSC NACK` donde tocaba `M5` | Falló la **primera** mitad | reaver solo anuncia los mensajes que **recibe**: la señal es qué mensaje falta |
| Llega `M5` y luego `NACK` donde tocaba `M7` | **Primera mitad acertada**, falla la segunda | Quedan como mucho 1.000 candidatos: el progreso se conserva |
| `[!] WARNING: Potential FAKE NACK!` | El AP miente para sabotear el ataque | No te fíes del progreso: el espacio que reaver cree haber descartado puede no estarlo |
| `[!] WARNING: Detected AP has WPS setup locked!` | El AP se bloqueó | Para. Cambia a los vectores de un intento, no a temporizaciones más finas |
| `seconds/pin` sube de 3 a 60 | *Rate limiting* activo | <mark style="background: #FF5582A6;">A 60 s/PIN, 11.000 intentos son siete meses</mark>: el ataque deja de existir, no se ralentiza |
| El porcentaje de progreso marca 90 % | Engaña: se calcula sobre el espacio total | Al encontrar la primera mitad el trabajo restante se desploma; un 90 % puede ser minutos o tres horas |
| `Seed ES1: 0x00000000` y `ES1: 000…0` | <mark style="background: #8000E1A6;">Nonce nulo</mark>: Ralink, MediaTek o Celeno | No hay nada que adivinar; el PIN sale en milisegundos |
| `Mode: 1 (RT/MT/CL)` · `Mode: 3 (RTL819x)` | Qué fallo se explotó: nonces a cero · semilla temporal Realtek | **Anótalo para el informe**: permite al cliente decidir si tiene el mismo modelo en otras sedes |
| `[-] WPS pin not found!` contra un Realtek | Puede no ser el chipset: el modo 3 deriva la semilla del reloj del AP | <mark style="background: #FF5582A6;">Sin `-u`, reaver no le pasa el *uptime* a pixiewps</mark> y un AP vulnerable da «not found» |
| `[WPS-PBC]` en `wpa_cli scan_results` | <mark style="background: #FF5582A6;">El botón está pulsado **ahora mismo**</mark> y el AP acepta registros | Distinto de ver `PBC` en la lista de modos: esto es una ventana de oportunidad en curso |
| `WPS-SUCCESS` en el log del controlador | Un registro completado | Es la **única** detección que cubre Pixie Dust y PBC, porque ninguno genera fallos |
| `AP Setup Locked due to excessive PIN failures` en el log del AP | Evidencia directa de fuerza bruta, con marca de tiempo y a menudo la MAC | La prueba más limpia que puede encontrar un defensor: asume que ya te tienen |
| El AP se reinicia y arranca **todavía bloqueado** | Persiste el bloqueo en configuración | <mark style="background: #FFB8EBA6;">Has hecho ruido para nada</mark>: el DoS no siempre desbloquea |
| `00:c0:ca` como OUI de tu adaptador | Es ALFA | Un WIDS que vea ese prefijo intentando WPS no necesita más análisis: `macchanger -a`, que mantiene un OUI real |
| Un AP con WPS activo en 2026 | Hallazgo de inventario antes que de configuración | Es un AP que no se ha tocado en años: pregunta qué más comparte ese firmware |
| El mismo SSID en 2,4 GHz con WPS y en 6 GHz con SAE | Modo transición, PSK compartida | Romper el PIN entrega la contraseña de **las tres bandas** |

> [!danger]+ Control de alcance
> Tres cosas de este sub-tema pueden causar daño real. **Agotar intentos quema el objetivo**: parte del equipamiento se bloquea de forma que, a efectos del engagement, es permanente —y eso hay que decidirlo *antes* de lanzar la fuerza bruta, no después de que el AP deje de responder—. **El DoS con MDK4 es una denegación de servicio deliberada** contra la infraestructura del cliente: solo con el vector explícitamente en el alcance, fuera de horario y con el contacto técnico avisado, porque un AP que no vuelve a levantarse es un incidente que se atribuye al pentest. Y **las bases de datos de PIN online son una fuga**: consultar un servicio que devuelve el PIN de un BSSID <mark style="background: #FFB86CA6;">envía el BSSID del cliente a un tercero</mark>, lo que es información sobre su infraestructura y probablemente una violación del NDA. Si se usan, tiene que estar en las reglas de compromiso. Añade una cuarta, de higiene: dos de las herramientas de referencia del ecosistema **desaparecieron de GitHub**, y un fork de una herramienta huérfana es blanco evidente para suplantación — revisa el código antes de ejecutarlo como root.

# Fase 1 · Recon pasivo, y la decisión

Todo AP con WPS lo anuncia en un *information element* dentro de sus beacons, así que esta fase se completa escuchando. `wash -i mon0` o `airodump-ng --wps` tardan segundos y no transmiten nada, y lo que se extrae decide el resto:

| Dato | Para qué |
| - | - |
| **Versión** | La 1.0 admite todos los vectores; la 2.0 suele traer bloqueo agresivo |
| **Estado de bloqueo** | Recuerda que solo `0` es una confirmación |
| **Modo de configuración** | `LAB` es el más jugoso; `PBC` no descarta el PIN |
| **Fabricante y modelo** | Determina si es candidato a Pixie Dust y a qué algoritmo de generación |

Para el fabricante, el matiz importa: <mark style="background: #FFB8EBA6;">el OUI del BSSID identifica al fabricante de la carcasa, no siempre al del chipset</mark>, que es lo que determina la vulnerabilidad a Pixie Dust. Los campos `manufacturer`, `model_name` y `model_number` del WPS IE son más fiables porque los publica el propio AP, y el SSID por defecto confirma el modelo.

Si no hay WPS, o está bloqueado y el bloqueo no cede, esta fase termina el playbook: se descarta y se sigue por el handshake o el PMKID, que no dependen de WPS en absoluto.

# Fase 2 · PIN nulo

Un intento, y algunos APs entregan la PSK sin comprobar nada. Es un fallo de implementación, no del protocolo, y por coste es lo primero que se prueba siempre. Si el intérprete no acepta `-p ""`, `-p " "` con un espacio funciona igual.

# Fase 3 · Pixie Dust

El vector central, y la razón de que el orden de este playbook sea el que es. <mark style="background: #ADCCFFA6;">Convierte la fuerza bruta de 11.000 intentos contra el AP en un cálculo offline de milisegundos</mark>, explotando no el protocolo sino el generador de números aleatorios de determinados chipsets: en M3 el AP entrega dos hashes de los que el atacante conoce tres de los cuatro términos, y si los nonces `E-S1`/`E-S2` son predecibles, las únicas incógnitas quedan en 10⁴ y 10³ candidatos que se recorren en local.

Lo que lo hace el primer vector real son sus tres consecuencias operativas: **no dispara el bloqueo** —llega hasta M3 y desconecta, sin probar ningún PIN—, es casi instantáneo, y deja un rastro indistinguible de un cliente que abandona un registro.

Antes de concluir que el chipset no es vulnerable hay que descartar las otras causas de `pin not found`: que falte `-u` contra un Realtek, que la señal no permita completar el intercambio hasta M3, que el driver no inyecte bien —ahí OneShot, que habla con `wpa_supplicant` en vez de inyectar tramas crudas, suele funcionar—, que la interfaz se creara con `airmon-ng` en vez de con `iw`, o que el AP ya estuviera bloqueado de antemano.

Y cuando Pixie Dust acierta, devuelve el **PIN**, no la PSK: hace falta un segundo intercambio completo para canjearlo, que es un único intento con el PIN correcto y por tanto no dispara nada.

> [!important]+ La variante totalmente pasiva
> Desde la versión 1.4, `pixiewps` puede recuperar la `WPA-PSK` directamente de **una captura pasiva completa** de un registro WPS legítimo (M1 a M7) en los dispositivos que funcionan con `--mode 3`. <mark style="background: #8000E1A6;">Si un usuario legítimo pulsa el botón mientras capturas, la contraseña cae sin haber transmitido absolutamente nada</mark>. En un engagement con presencia física prolongada, dejar una captura sobre el canal del AP es gratis y puede resolver el objetivo solo.

# Fase 4 · PINs derivados y estáticos

Cuando el chipset no es vulnerable, queda que el PIN de fábrica no sea un secreto sino una **función pública de un identificador que el AP emite en cada beacon**. Muchos fabricantes lo derivan del BSSID —truncado del NIC, transformaciones de bits, aritmética OUI/NIC—, del número de serie —el caso Arcadyan/EasyBox, donde la cadena es doble: el serial sale del BSSID y el PIN sale del serial— o simplemente usan un valor estático para toda una gama.

El flujo eficiente no es lanzar cinco herramientas: es identificar el **modelo** y generar la lista específica de ese modelo, no los 49 candidatos genéricos. Con `wpspin` eso es omitir `-A`. Después se prueban con `--max-attempts=1` y pausas, priorizando el PIN estático del fabricante identificado y luego los derivados de la familia del chipset.

<mark style="background: #FF5582A6;">Contra equipamiento de operador —routers de ISP desplegados por millones con firmware idéntico— esta es la vía con mejor relación éxito/ruido de todo el sub-tema</mark>, porque un PIN derivado del BSSID no se protege con el bloqueo por intentos: si el primer candidato es el correcto, nunca llega a fallar.

# Fase 5 · Fuerza bruta, solo si nada bloquea

El vector clásico y el último. Como el AP valida las dos mitades por separado y delata en cuál ha fallado con *cuándo* envía el `NACK`, el espacio son 11.000 intentos y no 10⁸ — cuatro órdenes de magnitud. El progreso se conserva entre mitades, y reaver guarda la sesión, así que un ataque interrumpido se reanuda solo; con el matiz de que **un fichero de sesión viejo puede hacer que reanude en un punto equivocado** si el AP se reconfiguró.

La métrica que decide si el ataque es viable es `seconds/pin`, y hay que mirarla antes de dejarlo corriendo: a 3 s/PIN son unas nueve horas; con rate limiting, meses.

Y la preparación importa: existe un fallo conocido por el que una interfaz creada con `airmon-ng start` hace que reaver no funcione correctamente, así que se crea a mano con `iw` —lo que además conserva la interfaz gestionada—.

# Fase 6 · Cuando el AP se defiende

El bloqueo no tiene estándar: va del retardo progresivo al bloqueo hasta reinicio. Las vías, por orden de coste:

1. **Cambiar de identidad.** Parte del equipamiento cuenta los intentos **por MAC de origen**, no globalmente. `reaver -M` lo hace integrado, cambiando el último dígito en cada intento sin parar el ataque, y ataca las dos cosas a la vez: rompe la correlación en el WIDS y reinicia los contadores. No funciona con los firmwares de contador global, pero cuesta diez segundos comprobarlo.
2. **Esperar.** El bloqueo temporal expira. En un engagement de varios días, volver al día siguiente suele ser más rentable que insistir, y no genera ninguna alerta adicional.
3. **Dejar un vigilante de PBC.** Cada vez que alguien conecte una impresora o un equipo de sala por WPS, la ventana de dos minutos se abre para cualquiera en alcance — y el resultado no es una sesión, es la PSK en claro. Es el ataque con mejor relación resultado/ruido del sub-tema.
4. **Provocar un reinicio.** Última opción, y éticamente la más cara.

# Fase 7 · Sigilo y triaje

El orden de los vectores por ruido coincide con el de eficacia esperada, que es una coincidencia afortunada: lo más silencioso es también lo que más rápido resuelve cuando funciona. Sobre eso, lo que sí evade: no transmitir durante la decisión, **elegir el vector que consume un intercambio en vez de once mil** —que evade más que cualquier ajuste de temporización—, rotar la identidad con `-M`, parecer un cliente normal con `-w` (se presenta como un registrar de Windows 7) y `-E` (cierra cada sesión con un `EAP FAIL` limpio en vez de dejar decenas de sesiones colgadas a medias, un patrón sin equivalente legítimo), y espaciar aprovechando el ruido de horario de oficina.

Y lo que **no** evade nada: bajar la potencia —el AP tiene que recibir las tramas para responder, así que las registra igual—, cambiar de reaver a bully —la firma es la secuencia de intercambios EAP fallidos, no la implementación—, y el DoS para desbloquear, que cambia una alerta de seguridad por una de disponibilidad, que llega a más gente.

Para el informe, el hallazgo no es «WPS está habilitado». Es: **con WPS habilitado, la `WPA-PSK` de la red es recuperable en segundos con independencia de su longitud y complejidad**, y la mitigación desplegada por el fabricante no cubre los vectores actuales. La recomendación es desactivarlo y **verificarlo con `wash` después**, no fiarse del interruptor de la interfaz web, que en varios fabricantes no desactiva realmente el método PIN.

<mark style="background: #FFB86CA6;">Y el argumento que cierra la discusión de «tenemos bloqueo por intentos, estamos cubiertos»</mark>: casi toda la detección se basa en contar fallos, y Pixie Dust no falla nunca — hace un intercambio, calcula el PIN fuera de línea, y cuando vuelve se registra a la primera. Para el AP es un cliente legítimo.

## Límites de alcance

Este playbook cubre WPS y termina donde WPS se descarta: la captura del handshake y el PMKID tienen su propio árbol de decisión en [[00 - Metodología del cracking de PSK]]. El detalle de cada herramienta vive en su set de `Tools`; el modo transición que comparte la PSK entre bandas, en [[05 - WPA3 en modo transición y downgrade]]; y lo que cambia cuando el parque migra a 6 GHz, donde WPS sencillamente no existe, en [[00 - Lo que cambia para el atacante en 6 GHz]].

# Criterio de abandono

1. **`wash` no ve WPS en el objetivo.** Fin del playbook en treinta segundos y sin haber transmitido: el tiempo rinde en el handshake.
2. **`Lck: Yes` y Pixie Dust falla.** Con el AP bloqueado, los únicos vectores vivos son los de un intento, y si el chipset no es vulnerable y no hay algoritmo conocido para ese modelo, no queda nada que probar sin forzar un reinicio.
3. **Pixie Dust da «pin not found» con las cinco causas alternativas descartadas.** `-u` puesto contra Realtek, señal suficiente, driver que inyecta, interfaz creada con `iw`, AP no bloqueado. Entonces sí es el chipset, y es definitivo.
4. **La lista específica del modelo se agotó.** No pases a los 49 candidatos genéricos contra un AP que bloquea: el coste esperado ya no compensa.
5. **`seconds/pin` está por encima de ~30.** <mark style="background: #FFB8EBA6;">El rate limiting no ralentiza la fuerza bruta, la elimina</mark>: a ese ritmo el ataque dura más que el engagement.
6. **El AP se reinició y sigue bloqueado.** Persiste el estado en configuración: el DoS no va a funcionar por mucho que se repita, y cada repetición es otra alerta de disponibilidad.
7. **El DoS no está en el alcance.** Criterio contractual y prioritario: sin autorización explícita para denegación de servicio, la rama de desbloqueo forzado no existe.
8. **Ya tienes la PSK.** Con la contraseña en claro, seguir con WPS es tiempo perdido: el acceso es de cliente legítimo, se conserva indefinidamente y sirve para descifrar retroactivamente el tráfico capturado.

> [!info]+ Las notas que sostienen cada fase
> **Por qué sigue vivo y por qué el hallazgo es grave**: [[00 - Qué es WPS y por qué sigue vivo]] · **M1–M8 y la cuenta de las 11.000**: [[01 - El protocolo de registro y la anatomía del PIN]] · **Recon pasivo y lectura de `wps_locked`**: [[02 - Reconocimiento de WPS]] · **Fuerza bruta, PIN nulo y reanudación**: [[03 - Fuerza bruta online del PIN]] · **Bloqueo, rate limiting y vías de desbloqueo**: [[04 - APs con bloqueo y rate limiting]] · **Listas cortas de candidatos**: [[05 - PINs por defecto y bases de datos]] · **Los algoritmos y el caso Arcadyan**: [[06 - Algoritmos de generación de PIN]] · **El fallo de entropía y sus tres patrones**: [[07 - Pixie Dust y el fallo de entropía]] · **Ejecución, lectura de `Mode:` y qué hacer si falla**: [[08 - Ejecución del ataque Pixie Dust]] · **La ventana del botón y el vigilante pasivo**: [[09 - Push Button Configuration y sus abusos]] · **Forzar el reinicio, y su coste**: [[10 - DoS contra WPS con MDK4]] · **Qué registra el AP y qué evade de verdad**: [[11 - Detección y evasión de ataques WPS]] · **Estado real de las herramientas y el flujo**: [[12 - Arsenal y estado de WPS en 2026]]
>
> **Transversales**: [[00 - Metodología del cracking de PSK]] · [[11 - Arsenal de cracking Wi-Fi]] · [[06 - Credenciales por defecto y keyspaces de fabricante]] · [[05 - WPA3 en modo transición y downgrade]] · [[00 - Lo que cambia para el atacante en 6 GHz]] · [[05 - Modos de operación y modo monitor]] · [[08 - Bypass de filtrado MAC]] · [[05 - Airdecap-ng]]
