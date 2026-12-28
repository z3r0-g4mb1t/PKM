---
tags:
  - Proyectos
  - Hardware
  - Go
  - Pentesting/Reporting
  - Tipo/Proyecto
Descripción: "Un Pico 2 firma la cadena de evidencia del engagement con una clave que nace y muere dentro del chip, e impone el orden: sin el contador N no hay firma del N+1"
Fecha de actualización: 2026-12-28
Nota previa: "[[36 - Perfilador pasivo de puerto de acceso]]"
Nota siguiente: "[[38 - Reidentificador de dispositivos bajo MAC aleatorizada]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 2
Esfuerzo: 2-3 semanas
Lenguaje: Go
Coste: 10 $
---

**Nombre propuesto**: `witness`

El [[01 - Registro de operación a prueba de manipulación]] produce una cadena de hashes. Una cadena de hashes demuestra que **nadie más** tocó el registro. No demuestra que no lo tocaste tú, porque la cadena entera se recalcula en segundos con el mismo código que la escribió. <mark style="background: #FF5582A6;">Y el operador es precisamente de quien desconfía el abogado del cliente</mark>.

Ese es el hueco. Todo sector que produce registros con consecuencias legales —la banca, la aviación, el notariado— ancla su integridad en hardware que el productor del registro no controla. El pentesting produce registros con consecuencias legales y no ancla nada: la cadena de custodia termina en un `.jsonl` firmado con una clave que está en el disco del operador.

# El problema que resuelve

La pregunta llega siempre igual y siempre a deshora: *«el SOC vio una escalada de privilegios en el DC a las 03:14, ¿eras tú?»*. Es el **deconflicting** que describe [[03 - Coordinación de operadores y deconflicting]], y de su respuesta cuelgan cosas serias: si fuiste tú, el cliente no activa un incidente que cuesta una noche de guardia a ocho personas; si no fuiste tú, hay un intruso real en la red y cada minuto cuenta.

Hoy esa respuesta es una **afirmación**. Abres tu registro, dices «no estaba ahí a esa hora», y el cliente te cree porque te ha contratado. Funciona hasta el día que no funciona: un servicio que se cae durante el engagement, un dato que desaparece, un seguro que pregunta. <mark style="background: #8000E1A6;">En el momento en que hay dinero o responsabilidad de por medio, un registro que su autor podría haber reescrito no es evidencia: es su palabra</mark>.

# Lo que una cadena de hashes no prueba

La confusión habitual es tratar «*tamper-evident*» como si fuera «*tamper-proof*», y no mirar quién es el adversario:

| Mecanismo | Impide que lo altere… | …pero no que lo altere | Veredicto |
| --- | --- | --- | --- |
| Registro `append-only` en disco | Un proceso descuidado | Quien tenga `root` en la máquina | Higiene, no prueba |
| Cadena de hashes | Alguien que edite una línea suelta | <mark style="background: #FFB86CA6;">Quien pueda recalcular la cadena entera, o sea, el operador</mark> | Integridad interna, cero garantía externa |
| Firma con clave en disco | Un tercero sin la clave | El operador, que la tiene | Autenticidad de origen, no de contenido histórico |
| Firma con clave en un llavero FIDO | Cualquiera que no tenga el llavero | El operador, que firma lo que quiera, cuantas veces quiera | **Falta el orden**, y es lo que importa |
| Firma con **contador monótono en hardware** | Todo lo anterior, más la reescritura del histórico | Un laboratorio con equipo de inyección de fallos | Lo que este proyecto construye |

La propiedad que ninguna de las primeras cuatro filas da, y que es barata de implementar en un microcontrolador, es la **secuencia**: <mark style="background: #ADCCFFA6;">el notario se niega a firmar la raíz N+1 si no ha firmado la N, y jamás firma dos veces el mismo contador</mark>. Con eso, un hueco en la numeración es prueba positiva de que falta evidencia, no la ausencia silenciosa de un registro que nunca existió.

> [!important]+ El «pero esto lo hace una YubiKey» hay que contestarlo en el README, no en la defensa
> Un llavero FIDO o una tarjeta PIV firman cualquier cosa que les des, las veces que quieras, en cualquier orden. Prueban *«el titular de esta clave firmó esta raíz»*, que es exactamente la mitad del problema. No prueban *«esta es la secuencia completa e ininterrumpida de raíces»*, porque no tienen estado ni lo pueden tener: el contador monótono con separación de dominio hay que programarlo, y en un dispositivo que no programas tú no se puede añadir. Ese es el argumento entero a favor de un MCU de 5 $ frente a un producto comercial de 50 $, y conviene tenerlo escrito antes de que lo pregunten.

# El diseño

El anfitrión —el registro de operación del proyecto 01— agrupa las entradas en lotes, calcula la raíz de Merkle de cada lote y se la pasa al notario por USB. El notario devuelve una firma sobre `(raíz ‖ contador ‖ id-del-engagement)` con una clave ECDSA P-256 generada **dentro** del chip y cuyo privado jamás sale por ningún interfaz. La clave pública se le entrega al cliente **por escrito y antes de empezar**, como parte del documento de arranque.

Verificar, después, no requiere confiar en nadie: con el registro y la clave pública, cualquiera recalcula las raíces, comprueba las firmas y revisa que los contadores formen una secuencia sin huecos.

```
anfitrión                              notario (RP2350)
---------                              ----------------
lote de entradas
  └─ raíz de Merkle  ──── USB ────►    ¿contador == último + 1?
                                        └─ no ──► RECHAZA
                                        └─ sí ──► firma(raíz ‖ N ‖ engagement)
                                                   contador ← N
  firma + N  ◄──────────────────────────────────┘
  └─ se adjunta al registro
```

# El matiz que convierte el proyecto en senior: el RP2350 ya está roto

Y da exactamente igual, si el modelo de amenaza está bien escrito.

> [!danger]+ La OTP antifusible del RP2350 se ha extraído físicamente, y el *stepping* A4 no lo arregla
> El concurso de hacking que Raspberry Pi convocó sobre el chip dio fruto: IOActive logró extraer la memoria OTP antifusible, que hasta entonces se consideraba muy resistente a extracción; el equipo de Marius Muench presentó en **USENIX WOOT '25** cinco ataques distintos que rompen las garantías de arranque seguro de un chip bloqueado; y Ledger Donjon habilitó el depurador seguro con inyección de fallos por láser guiada por emisión de fotones. El *stepping* **A4** —producción en masa desde julio de 2025, identificable por `CHIP_ID.REVISION == 0x8`— corrige los fallos de la ROM de arranque, pero <mark style="background: #FF5582A6;">la vulnerabilidad del propio array de bits de la OTP no está corregida en A4</mark>.
>
> Y aquí está la clave de diseño, que IOActive dejó dicha literalmente: los productos con un **secreto criptográfico compartido** en la OTP antifusible corren un riesgo sustancialmente mayor, mientras que los secretos **por dispositivo** asumen mucho menos riesgo adicional. La respuesta de arquitectura, por tanto, no es buscar otro chip: es **una clave por notario, un notario por operador**, y una promesa calibrada — *tamper-evident*, no *tamper-proof*.

Lo que se promete, en consecuencia, es esto y nada más: **manipular la evidencia exige ahora un laboratorio con equipo de inyección de fallos y acceso físico al notario, no un `sed` sobre un fichero**. Eso es un salto de varios órdenes de magnitud en el coste del ataque, y es todo lo que una cadena de custodia necesita: elevar el coste por encima del beneficio y dejar rastro si alguien lo paga. <mark style="background: #FFB8EBA6;">Un proyecto que prometiera inviolabilidad sobre este silicio estaría mintiendo con fuentes públicas en contra desde enero de 2025</mark>.

# Alcance del proyecto

Dos piezas pequeñas y una ceremonia:

- **Firmware del notario** (C sobre `pico-sdk`): generación de clave en el arranque inicial, almacenamiento en OTP, contador monótono con separación de dominio por engagement, protocolo USB mínimo, y negativa a firmar fuera de secuencia.
- **Cliente y verificador** (Go): integración con el registro de operación, cálculo de raíces de Merkle, adjunción de firmas, y un verificador independiente que cualquiera —el cliente, un perito— puede ejecutar sin confiar en el operador.
- **Ceremonia de provisión documentada**: cómo se genera la clave, quién lo presencia, cómo se entrega el público y cómo se retira el notario al cerrar el engagement. Sin esto, la criptografía es decoración.

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| --- | --- |
| Clave por dispositivo generada en el chip | La respuesta de arquitectura al hallazgo de IOActive: el secreto compartido es lo que estaría en riesgo real |
| Contador monótono y negativa fuera de secuencia | La propiedad que ningún firmante genérico da, y la que convierte un hueco en prueba |
| Separación de dominio por engagement | Una firma del engagement A no vale como firma del B aunque la raíz coincida, y un contador no se reutiliza entre clientes |
| Verificador independiente | Si verificar exige el software del operador, no se ha resuelto nada |
| Anclaje temporal híbrido | El MCU no tiene reloj de confianza: ordena, no fecha. Ver la sección del perito |
| Ceremonia de provisión y retirada | Es la mitad del producto y la que nadie escribe. Una clave sin ceremonia es una clave sin valor probatorio |

# Funcionalidades secundarias

- **Firma de dos operadores** sobre la misma raíz, para engagements en equipo: dos notarios encadenados hacen que falsear la evidencia exija comprometer a los dos, que es el modelo de control dual de toda la industria.
- **Certificado de cierre**: al terminar, el notario firma un último registro que declara el contador final. Cualquier evidencia que aparezca después con un contador mayor es, por construcción, falsa.
- **Atestación del propio firmware**: el notario reporta el hash de su firmware y su `CHIP_ID.REVISION`, para que en el informe conste sobre qué silicio y qué código se firmó.
- **Modo auditoría de un registro ajeno**, para verificar la evidencia de otro equipo sin tener su notario, solo con su clave pública.

# Casos de uso y actores

**Actores:**

- **Operador** que necesita responder al deconflicting con algo más que su palabra.
- **Cliente** que quiere poder verificar la evidencia sin depender del proveedor que la produjo.
- **Perito o abogado** en una disputa sobre qué pasó durante la ventana del engagement.
- **Consultora** que quiere diferenciar su entregable de los de la competencia, que entregan un PDF.

**Casos de uso:**

- Demostrar que la acción de las 03:14 no está en tu registro **y que tu registro está completo**, que son dos afirmaciones y hoy solo se puede hacer la primera.
- Entregar al cliente, el día uno, la clave pública con la que verificará la evidencia el día treinta.
- Detectar que faltan seis lotes de registro porque el contador salta de 412 a 419.
- Cerrar un engagement con un certificado que impide ampliaciones posteriores de la evidencia.

# Qué existe ya y dónde se queda corto

El **sellado de tiempo RFC 3161** resuelve la fecha y necesita red y un tercero de confianza; dentro del edificio de un cliente, sin salida y a las tres de la mañana, no está disponible. Los **registros de transparencia** tipo Rekor publican el compromiso — <mark style="background: #FFB86CA6;">publicar el hash de la evidencia de un cliente en un log público es una fuga, no una solución</mark>. El **TPM** del portátil está atado a una máquina que el operador administra. Las **attestations de cadena de suministro** (in-toto, Sigstore) resuelven un problema parecido para artefactos de software y asumen una infraestructura de CI que aquí no hay.

Del lado del platform, hay precedente: `RS-Key` convierte una placa RP2350 en un llavero FIDO2/PIV abierto, lo que demuestra que la criptografía y el flujo de OTP en ese chip son terreno trillado. Y justo por eso el hueco es de **propósito**, no de capacidad: nadie ha construido un firmante **diseñado para no ser de confianza**, offline, con contador monótono y pensado para la cadena de custodia de un engagement.

# Lo que un perito te va a romper

Esta es la sección que en otros proyectos ocupa la defensa de 2026. Aquí el adversario es un contradictorio, y son sus preguntas las que hay que poder contestar.

- **«¿Qué hora marca esa firma?»** Ninguna. <mark style="background: #FF5582A6;">Un MCU sin batería no tiene reloj de confianza: el contador ordena, no fecha</mark>. Fingir lo contrario hunde el proyecto en la primera pregunta. La respuesta honesta es un diseño híbrido: el contador da el orden siempre, y cuando hay red se ancla el inicio y el cierre con un sello RFC 3161 de una TSA real. El resultado es «entre T0 y T1, en este orden», que es verdad y es suficiente.
- **«¿Quién presenció la generación de la clave?»** Si la respuesta es «yo solo, en mi casa», el notario demuestra integridad pero no independencia. La ceremonia tiene que ser presenciable y estar documentada en el acta de arranque.
- **«¿Cuándo recibió el cliente la clave pública?»** Si fue al entregar el informe, no vale: el operador pudo generar un notario nuevo a medida de la historia que quería contar. **La clave pública antes del primer paquete, o esto no es nada.**
- **«¿Y si perdiste el notario a mitad?»** Hay que tener protocolo: un notario nuevo arranca una cadena nueva con su propia clave, y el salto queda documentado y firmado por los dos cuando es posible. Lo que no puede pasar es que el hueco se rellene en silencio.
- **«¿El chip es A4?»** Y hay que poder contestarlo con el `CHIP_ID.REVISION` que el propio notario reporta, no con la factura.

# Por qué C en el notario y Go en el anfitrión

El firmware es C sobre `pico-sdk` porque es donde viven la ROM de arranque, el flujo de OTP y `picotool`, y porque el programa es diminuto: generar una clave, guardar un contador y firmar. Meter Rust o MicroPython añadiría una capa que hay que auditar sin ganar nada en un binario de esta talla — <mark style="background: #ADCCFFA6;">en el código que sostiene una cadena de custodia, «pocas líneas que se pueden leer enteras» es una propiedad de seguridad</mark>.

El anfitrión es Go por coherencia con el [[35 - Estándar de ingeniería del catálogo Go]] y porque es donde vive el registro de operación con el que se integra. El verificador, que es la pieza que acabará en manos del cliente, se beneficia especialmente del binario estático único: un perito no va a instalarse un entorno de Python para comprobar unas firmas.

# Arquitectura

```mermaid
flowchart TB
  subgraph CEREMONIA["Ceremonia · una vez por notario"]
    GEN["Genera clave en el chip<br/>el privado no sale nunca"] --> OTP["Huella en OTP<br/>irreversible"]
    OTP --> PUB["Clave pública al cliente<br/>POR ESCRITO, ANTES"]
  end
  subgraph HOST["Anfitrión · Go"]
    LOG["Registro de operación<br/>proyecto 01"] --> LOTE["Lote de entradas"]
    LOTE --> RAIZ["Raíz de Merkle"]
    RAIZ --> CLI["Cliente USB"]
    SIG["firma + contador"] --> ADJ["Se adjunta al registro"]
  end
  subgraph NOT["Notario · C sobre pico-sdk"]
    RX["Recibe raíz + engagement"] --> CHK{"¿contador == último+1?<br/>¿engagement coincide?"}
    CHK -->|no| REJ["RECHAZA<br/>y lo deja registrado"]
    CHK -->|sí| FIRMA["ECDSA P-256<br/>(raíz ‖ N ‖ engagement)"]
    FIRMA --> INC["contador ← N"]
  end
  CLI --> RX
  FIRMA --> SIG
  subgraph VER["Verificador · Go · sin confiar en el operador"]
    V1["Recalcula raíces"]
    V2["Comprueba firmas con la pública"]
    V3["Busca huecos en el contador"]
    V4["Contrasta anclas RFC 3161"]
  end
  ADJ --> VER
  PUB --> VER
  TSA["TSA RFC 3161<br/>solo apertura y cierre"] -.cuando hay red.-> V4
```

La decisión estructural: el verificador **no comparte código con el anfitrión**. Si verificar requiere el binario de quien produjo la evidencia, no se ha movido la confianza a ningún sitio.

# Stack de implementación

| Capa | Elección | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Firmware | C sobre `pico-sdk` | Es el camino de primera clase a OTP, `picotool` y la ROM; y el programa cabe en una pantalla | Rust `no_std` — defendible, pero añade cadena de herramientas sin reducir la superficie auditable aquí |
| Firma | ECDSA P-256 | Curva universal: la verifica cualquier cosa, incluido `openssl` en el portátil de un perito | Ed25519 — mejor criptografía, peor interoperabilidad con el ecosistema pericial |
| Hash | SHA-256 por el acelerador del chip | Está en hardware y es la primitiva que el propio arranque seguro usa | SHA-3 — sin razón |
| Estado monótono | Contador en OTP con esquema de desgaste, más espejo en flash verificado | La OTP es finita: hay que diseñar el avance para que dure el engagement, no quemar un bit por firma | Contador solo en flash — reescribible, se cae todo el modelo |
| Transporte | CDC-ACM sobre USB, tramas de longitud fija | Protocolo mínimo y sin parser que auditar; nada de JSON en el firmware | HID — más exótico sin ganancia |
| Anfitrión y verificador | Go, `crypto/ecdsa` de la stdlib | Verificación con la biblioteca estándar; binario único para el cliente | — |
| Pruebas | Simulador del notario + vectores de prueba | La lógica de secuencia y rechazo se prueba en CI sin hardware; el hardware valida al final | Solo pruebas con placa — no hay regresión |

# Plan de implementación por fases

1. **Protocolo y verificador (días 1-5).** El formato de la raíz, la firma, el contador y el verificador independiente, contra un notario simulado en software. Toda la lógica de secuencia probada aquí.
2. **Firmware mínimo (días 6-11).** Generación de clave, firma, contador y rechazo fuera de secuencia, **sin bloquear la OTP todavía**. Criterio: el verificador acepta firmas reales de la placa.
3. **OTP y ceremonia (días 12-16).** El flujo irreversible, con el ensayo hecho sobre placas sacrificables. Aquí es donde se rompen chips; ver el aviso de materiales.
4. **Integración y acta (días 17+).** Enganche con el registro de operación, anclaje RFC 3161, certificado de cierre, y la documentación de la ceremonia — que es entregable, no anexo.

# Lista de materiales

> [!warning]+ El Pico 2 que te llegue puede no ser A4, y eso hay que comprobarlo antes de diseñar sobre ello
> El *stepping* A4 entró en producción en julio de 2025 y los anteriores quedaron EOL, pero Raspberry Pi confirmó que **podía tardar en aparecer en las placas Pico 2**, y el canal sigue teniendo existencias antiguas. Se comprueba con `picotool info` leyendo `CHIP_ID.REVISION`: **`0x8` es A4**. No es un problema fatal para este proyecto —el modelo de amenaza ya asume la OTP comprometible—, pero es dato que va en el informe, así que hay que saberlo leer.

| Pieza | Modelo | Precio | Por qué este |
| --- | --- | --- | --- |
| Notario | **Raspberry Pi Pico 2** (RP2350) | desde 5 $ | OTP antifusible de 8 KB, SHA-256 por hardware, TRNG y detectores de *glitch*. Es la plataforma más documentada y más auditada públicamente de su precio, y eso último importa más que lo primero |
| Placas de sacrificio | 2-3 Pico 2 extra | 10-15 $ | <mark style="background: #FF5582A6;">La OTP es irreversible: un fusible mal quemado y el chip se tira</mark>. Nadie acierta a la primera con el flujo de bloqueo |
| Depuración | Segundo Pico como sonda SWD (`debugprobe`) | 5 $ | Más barato que una sonda comercial y es el camino oficial. Imprescindible en cuanto se toca el arranque |
| Carcasa | Caja impresa o termorretráctil + precinto numerado | ~5 $ | El precinto no es estética: es parte de la cadena de custodia física, y es lo que permite declarar en el acta que el notario no se abrió |
| Opcional | **Pico 2 W** en lugar del Pico 2 | ~7 $ | Solo si se quiere el anclaje RFC 3161 desde el propio notario. Añade pila de red al firmware, que es justo lo que la fase 2 quiere evitar |

**Total de referencia: ~10 $** para un notario, ~30 $ con sacrificables y sonda. **Es, con diferencia, el proyecto más barato del catálogo**, y el contraste con el valor que aporta es parte del argumento.

# Cosas a tener en cuenta

- **Quemar OTP es definitivo.** Programar la huella de clave en `BOOTKEY0_0`, deshabilitar los arranques no usados y activar `CRIT1.SECURE_BOOT_ENABLE` no tiene vuelta atrás: si te dejas fuera, el arreglo es reemplazar el chip. Ensayar el flujo completo en placa sacrificable **antes** de tocar la buena, y revisar la errata `RP2350-E15` sobre el bloqueo de OTP y la solución con los permisos de `picotool`.
- **No hay reloj.** Está dicho arriba y se repite porque es el error más fácil de cometer en la documentación: el contador ordena. Cualquier frase del README que sugiera fecha sin un ancla RFC 3161 detrás es falsa.
- **La ceremonia es el producto tanto como el firmware.** Una clave generada sin testigos y entregada tarde no aporta nada. Se escribe el acta antes de escribir el código.
- **El notario es un objeto físico en una cadena de custodia.** Se pierde, se roba, se moja. El protocolo de pérdida va definido desde el día uno, no improvisado el día que pasa.
- **Esto no sustituye al registro de operación.** Lo ancla. Sin el [[01 - Registro de operación a prueba de manipulación]] produciendo lotes coherentes, el notario firma raíces de nada.

# Dónde se tuerce

- **Se promete inviolabilidad.** El modo de fallo que destruye la credibilidad del proyecto, y con fuentes públicas en contra desde enero de 2025. La promesa correcta es coste y rastro, no imposibilidad.
- **El verificador acaba dentro del binario del anfitrión.** Por comodidad, y con ello la confianza vuelve al operador y el proyecto deja de tener sentido.
- **Se usa una clave compartida entre notarios** «para simplificar el despliegue». Es exactamente el escenario que IOActive señaló como el de riesgo sustancialmente mayor.
- **Se quema la OTP en la fase 2.** Antes de que la lógica de secuencia esté probada, y se tira el chip y una semana.
- **Se convierte en un llavero FIDO.** Es la deriva natural —el camino está trillado y es más vistoso— y el contador monótono, que era lo único diferencial, se queda sin escribir.

# Fuera de alcance

No es un HSM ni pretende resistir a un laboratorio. No cifra la evidencia (eso es otro problema y otra clave). No es un llavero de autenticación, ni firma commits, ni hace PIV. No fecha: ordena. No sustituye al registro de operación ni al informe. Ancla una cadena de evidencia en silicio que el operador no puede reescribir con software, y se detiene ahí.

# El entregable

**Criterio de terminado.** Dado un registro de operación de un engagement completo y la clave pública entregada al inicio, un verificador que **no comparte una línea de código con el anfitrión** confirma las firmas, reconstruye las raíces y declara la secuencia íntegra; al borrar a mano un lote del registro, el mismo verificador señala el hueco en el contador y el lote exacto que falta; y al intentar firmar una raíz fuera de secuencia, el notario la rechaza y deja el intento registrado.

**La métrica de impacto.** <mark style="background: #FF5582A6;">El coste mínimo de falsear un registro firmado, expresado en lo que hace falta para conseguirlo</mark>. La forma de la cifra es «antes: un editor de texto; ahora: acceso físico al notario y un banco de inyección de fallos», y es el argumento entero del proyecto en una línea.

**El laboratorio.** Dos notarios provisionados en una ceremonia grabada, un registro de engagement real de varios días, y los casos difíciles plantados: un lote borrado, un lote insertado a posteriori, una firma reutilizada de otro engagement, un notario sustituido a mitad, y un intento de firmar el contador 200 cuando el último fue el 199.

**La demo.** Un minuto. Se abre el registro, se borra una línea, se guarda. El verificador lo canta con el número de lote. Después se intenta lo que un operador haría de verdad —recalcular la cadena entera con el mismo código que la generó, que es lo que hoy funciona— y el verificador lo vuelve a cantar, porque las firmas no se pueden rehacer. El README abre con la frase: *tu cadena de hashes demuestra que nadie más tocó el registro; el cliente quiere saber si lo tocaste tú*.

# Conexiones en el vault

La pieza que ancla es el [[01 - Registro de operación a prueba de manipulación]], y el problema operativo que resuelve está descrito en [[03 - Coordinación de operadores y deconflicting]]. La disciplina de evidencia y custodia es la de [[02 - Evidencias, capturas y redacción]] y [[01 - Toma de notas y organización]]; el entregable final, el de [[05 - Componentes de un informe II (hallazgos y apéndices)]] y [[07 - Consejos y buenas prácticas de reporting]]. El cierre documentado del engagement es [[15 - Cierre del engagement]]. Alimenta al [[14 - Orquestador de operación]], que es quien debería emitir los lotes en una operación de verdad, y comparte con el [[11 - Auditor de visibilidad de EDR]] la tesis de calibrar la promesa a lo que de verdad se puede medir. El contrato de ingeniería del tramo está en el [[35 - Estándar de ingeniería del catálogo Go]].

> [!info]+ Fuentes
> - Raspberry Pi, [*Understanding RP2350's security features*](https://pip-assets.raspberrypi.com/categories/1260-security/documents/RP-009377-WP-1-Understanding%20RP2350_s%20security%20features.pdf) — firma de arranque opcional impuesta por la ROM de máscara, huella de clave pública en OTP, 8 KB de antifusible, SHA-256 acelerado, TRNG y detectores de *glitch* (consultado 2026-12-28).
> - IOActive, [*Raspberry Pi RP2350 Hacking Challenge*](https://www.ioactive.com/raspberry-pi-2350-hacking-challenge/) — la extracción física de la OTP antifusible y, lo decisivo para el diseño, que el riesgo adicional recae sobre los **secretos compartidos** y mucho menos sobre los **secretos por dispositivo**.
> - Marius Muench et al., [*Security through Transparency: Tales from the RP2350 Hacking Challenge*](https://www.usenix.org/system/files/woot25-muench.pdf), USENIX WOOT '25 — los cinco ataques que rompen el arranque seguro de un chip bloqueado.
> - Ledger Donjon, [*Photon-Emission-Guided Laser Fault Injection Enables RP2350 Secure Debug*](https://donjon.ledger.com/blog/rp2350-secure-debug-laser-fault-injection/) — el nivel de equipo que hace falta hoy, que es justo la métrica de impacto del proyecto.
> - Raspberry Pi, [*RP235x A4 stepping PCN 28*](https://pip.raspberrypi.com/categories/1263-pcn/documents/RP-008771-CC/RP235x-A4-stepping-PCN.pdf) — producción en masa en A4 desde julio de 2025 y EOL de los anteriores. Que el array de bits de la OTP **no** quede corregido en A4 viene de comentario secundario ([Meritong](https://meritong.com/en/blog/rp2350-vs-rp2040/)): contrastar contra la errata oficial del chip antes de citarlo en un informe.
> - [TheMaxMur/RS-Key](https://github.com/TheMaxMur/RS-Key) y [PicoKeys · OTP fuses](https://docs.picokeys.com/production/otp-fuses/) — precedente del RP2350 como firmante y la mecánica práctica del quemado de fusibles, errata `RP2350-E15` incluida.
