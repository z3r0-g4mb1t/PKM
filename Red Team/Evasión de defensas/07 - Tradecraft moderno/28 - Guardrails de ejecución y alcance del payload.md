---
tags:
  - Evasion
  - Pentesting/Explotacion
  - Tipo/Defensa
Descripción: "Que tu payload solo funcione donde está autorizado - kill date, atadura al alcance y control en la entrega, y por qué la irreversibilidad total es un pasivo"
Fecha de actualización: 2026-12-26
Nota previa: "[[27 - Firma, reputación y Mark-of-the-Web]]"
Nota siguiente: "[[29 - Control de aplicaciones - WDAC, AppLocker y Smart App Control]]"
Area: "[[Tradecraft moderno.base|Tradecraft moderno]]"
---

Las notas anteriores tratan de que tu código **se ejecute**. Esta trata de lo contrario: de que **no se ejecute donde no debe**. <mark style="background: #ADCCFFA6;">Un *guardrail* de ejecución es una condición que el payload comprueba antes de hacer nada, de modo que solo funciona en el objetivo previsto</mark>.

No es una técnica de sigilo, aunque tenga ese efecto secundario. Es una medida de **control del alcance**, y en un encargo profesional es obligatoria por las mismas razones por las que el RoE existe. MITRE lo recoge como **T1480 (*Execution Guardrails*)** y lo describe exactamente así: *«los guardrails aseguran que un payload solo se ejecute contra el objetivo previsto y reducen el daño colateral de la campaña»*.

# El problema que resuelve

Un artefacto sin ataduras se ejecuta **donde caiga**, y en un encargo real cae en más sitios de los que esperas:

| Dónde acaba | Cómo llega ahí |
| --- | --- |
| **Fuera del alcance** | El usuario lo reenvía, lo copia a un *share*, lo abre en su equipo personal |
| **En un tercero** | Un proveedor, una filial que no está en el contrato, un cliente del cliente |
| **En la cadena de análisis** | El SOC lo sube a un multiescáner y <mark style="background: #FF5582A6;">acaba público y descargable</mark> |
| **Fuera de la ventana** | Semanas después del cierre, porque alguien reabrió un documento viejo |

Las dos últimas son las que más cuestan. Un implante que sigue llamando a casa tres meses después del informe es un **incidente**, no un ejercicio; y si tu infraestructura ya no existe, es un host corporativo intentando conectar a un dominio que puede haber comprado cualquiera.

# Las cuatro clases, por orden de obligatoriedad

## 1 · Kill date

La única que no es opcional. <mark style="background: #FFB86CA6;">Todo artefacto que dejes en el entorno del cliente lleva una fecha a partir de la cual deja de funcionar</mark>, comprobada contra una fuente de tiempo que no dependa del reloj local (un servidor tuyo, un recurso firmado).

Los tres C2 de referencia lo implementan, pero **en capas distintas**, y confundirlas es la forma habitual de creer que tienes *kill date* cuando no la tienes:

| C2 | Dónde se fija | Comportamiento documentado |
| --- | --- | --- |
| **Sliver** | En el **implante**, al generarlo: `--limit-datetime` (`-w`), *«limit execution to before datetime»* | Es una más de sus seis `--limit-*`, todas de compilación |
| **Cobalt Strike** | En el **team server**, al arrancarlo (desde la 3.4) | Se propaga <mark style="background: #FFB8EBA6;">a todas las *stages* que genere ese servidor</mark>, y **exige** que se le pase un perfil Malleable C2. El beacon sale de inmediato si se ejecuta en esa fecha o después, y también si un beacon ya corriendo **despierta** pasada la fecha |
| **Mythic** | En el **perfil C2**, como parámetro `killdate` de tipo fecha | *«Killdate for when the C2 Profile should stop working and exit the agent»*, con <mark style="background: #FF5582A6;">**`default_value=365`**</mark> — si no la tocas, tu agente vive un año |

> [!warning]+ Dos trampas verificables antes de desplegar
> - **No es «una opción de compilación» en los tres.** Solo en Sliver va en el binario. En Cobalt Strike es una propiedad del *team server*, así que un beacon generado por otro servidor —o antes de que fijaras la fecha— **no la lleva**; y si olvidas el perfil Malleable, no se embebe nada. En Mythic cuelga del perfil C2, no del *payload*: dos perfiles en el mismo agente pueden caducar en fechas distintas.
> - **Comprueba el orden de los argumentos y el formato de fecha contra tu propia instalación**, no contra una guía. Para el arranque del team server las fuentes de terceros se contradicen sobre si el perfil va antes o después de la fecha, y la propia Cobalt Strike cambió ese manejo entre la 3.0/3.1 y la 3.4. La salida de ayuda de tu binario es la única referencia fiable.

Y el matiz que afecta a tu OPSEC: <mark style="background: #8000E1A6;">la fecha acaba **dentro de la configuración del beacon**</mark>, y extraer configuraciones de Cobalt Strike es rutina en cualquier laboratorio de análisis (Elastic publica el campo `kill_date` entre los que recupera). Si te cazan la muestra, el defensor sabe cuándo termina tu ejercicio.

La fecha va **acordada en el RoE** y suele ser el cierre del ejercicio más un margen corto. Y se documenta en el informe: el cliente tiene que saber qué caducó y cuándo.

## 2 · Atadura al alcance

El payload comprueba que está dentro del perímetro autorizado antes de operar. Los anclajes razonables, de más a menos robusto:

| Anclaje | Robustez | Fragilidad | Flag en Sliver |
| --- | --- | --- | --- |
| **FQDN del dominio** de AD | Alta: identifica la organización | Ninguna seria en un dominio estable | `--limit-domainjoined` (`-x`), que solo distingue *unido/no unido* |
| **Rango de red interno** | Alta | VPN y teletrabajo pueden sacarte del rango | — (no lo cubre) |
| **SID del dominio** | La más precisa | Requiere conocerlo de antemano | — (no lo cubre) |
| Lista de nombres de equipo | Quirúrgica | <mark style="background: #FFB8EBA6;">Se rompe con un renombrado o una reinstalación</mark> | `--limit-hostname` (`-z`) |
| Nombre de usuario | Útil para *phishing* dirigido | Se rompe si el objetivo cambia de puesto | `--limit-username` (`-y`) |
| **Fichero testigo** en la ruta esperada | Flexible: lo eliges tú | Hay que colocarlo o conocerlo | `--limit-fileexists` (`-F`) |
| Idioma/región del host | Útil para acotar geografía | Un portátil mal configurado te saca | `--limit-locale` (`-L`) |

Esas cinco `--limit-*` de Sliver, con `--limit-datetime` las seis que trae, son todas **de compilación** y la referencia práctica más cómoda de qué anclajes vale la pena implementar si tu *loader* es propio. <mark style="background: #FF5582A6;">Fíjate en lo que **no** cubren</mark>: ni rango de red ni SID de dominio, que son los dos anclajes más robustos de la tabla. `--limit-domainjoined` solo responde «¿está en *algún* dominio?», no «¿está en *el* dominio del cliente?» — para eso hace falta comparar el FQDN tú mismo.

> [!important]+ La diferencia entre comprobar y **atar**
> Hay dos formas de implementar esto y no son equivalentes:
> - **Comprobar**: `si (dominio != esperado) salir`. Es una rama condicional. Quien tenga el binario la encuentra y la parchea en un minuto; el payload entero sigue ahí para analizarlo.
> - **Atar criptográficamente** (*environmental keying*, **T1480.001**): el payload real va cifrado y la clave se **deriva** del valor del entorno. MITRE lo distingue de la evasión de sandbox con precisión: la evasión *«comprueba valores conocidos de análisis y continúa si no hay coincidencia»*, mientras que el *keying* *«exige que un valor específico del objetivo coincida»* para que el descifrado funcione.
>
> <mark style="background: #8000E1A6;">La consecuencia es arquitectónica: no hay rama que parchear, porque fuera del objetivo la clave **no existe**</mark>. En un host equivocado no es que el payload se niegue a correr: es que no hay payload, solo un blob.

## 3 · Control en la entrega

El guardrail más barato no vive en el binario, vive en tu **redirector**: que la infraestructura solo sirva el *stager* a la IP, el `User-Agent`, la cabecera y la ventana temporal esperadas, y devuelva contenido inocuo a todo lo demás ([[06 - Rotación de origen e infraestructura sacrificable|nota 06]]).

Esto resuelve de raíz un problema concreto y muy común: <mark style="background: #FF5582A6;">los escáneres de correo **recorren los enlaces antes de que el destinatario haga clic**</mark>. Si tu servidor entrega el payload a la primera petición que llega, se lo ha entregado al defensor. El filtro en el redirector es la respuesta correcta, y no añade ni un byte sospechoso a tu artefacto.

## 4 · Disciplina del operador

- **Un artefacto único por campaña y por cliente.** Nunca se reutiliza un binario, un dominio ni un certificado entre encargos: una quema arrastra a la otra y mezcla la evidencia de dos ejercicios.
- **Inventario de lo desplegado**: qué dejaste, dónde, con qué hash y con qué fecha de caducidad. Es lo que te permite limpiar al cierre y responder a un *deconfliction* ([[03 - Coordinación de operadores y deconflicting|deconflicting]]).

# El límite: la irreversibilidad total es un pasivo

Aquí está el juicio que separa el tradecraft de un operador del de un actor real, y conviene decirlo sin rodeos.

Un payload atado criptográficamente a un entorno **no se puede analizar fuera de él**. Para un adversario eso es la ventaja; para ti es un problema, por tres razones:

1. **El cliente tiene derecho a analizar lo que corriste en su red.** Buena parte del valor de un red team es que el *blue team* pueda reconstruir la cadena después. Un artefacto que nadie puede abrir destruye ese valor.
2. **El *deconfliction* exige que puedas demostrar qué ejecutaste.** Si aparece un hallazgo y no puedes probar que era tuyo —ni ellos verificarlo—, el ejercicio se convierte en una investigación de incidente real, con su coste.
3. **Tú tampoco podrás depurarlo.** Un artefacto que solo funciona en producción es un artefacto que no has probado.

> [!warning]+ La regla operativa
> <mark style="background: #ADCCFFA6;">Ata el payload al alcance, no al secreto</mark>. La atadura debe impedir que funcione **fuera del objetivo autorizado**, no impedir que el cliente entienda qué hizo **dentro**. En la práctica: guarda las claves y los artefactos sin cifrar, entrégalos en el informe o bajo petición, y deja constancia en el RoE de que el material estará disponible para el análisis posterior ([[04 - Pre-engagement II - RoE y kick-off|RoE y kick-off]], [[01 - Reglas, legalidad y conducta|reglas y conducta]]).
>
> Si el encargo es de **emulación de adversario** y el cliente pide explícitamente un artefacto no analizable para probar su capacidad de respuesta, eso se acuerda por escrito, con fecha y con procedimiento de entrega de las claves al cierre. No se decide sobre la marcha.

# El otro lado: qué ve el defensor

Para cerrar el círculo del área, un payload con atadura criptográfica tiene su propio perfil, y es bastante reconocible:

| Señal | Por qué aparece |
| --- | --- |
| **Blob de alta entropía + stub pequeño** | La estructura misma del esquema: casi todo el fichero es datos cifrados |
| **Consultas de entorno agrupadas justo antes de una asignación de memoria** | Nombre de equipo, de usuario, de dominio o del DC, y a continuación la reserva de la región ejecutable |
| **El payload no detona en el sandbox** | Un veredicto limpio en un artefacto con ese perfil es, por sí mismo, sospechoso |

Y de ahí sale una recomendación concreta para el informe: <mark style="background: #FFB86CA6;">si la detonación automática del cliente dio «limpio» a un artefacto que sí funcionó en su red, su cobertura de análisis tiene un hueco estructural</mark> — no detecta lo que está dirigido específicamente a ellos, que es justo el escenario que debería preocuparles. Es un hallazgo de los que cambian presupuesto.

Fuentes: [MITRE ATT&CK — T1480 *Execution Guardrails*](https://attack.mitre.org/techniques/T1480/) y [T1480.001 *Environmental Keying*](https://attack.mitre.org/techniques/T1480/001/) · [MITRE ATT&CK — T1497 *Virtualization/Sandbox Evasion*](https://attack.mitre.org/techniques/T1497/) · [Microsoft — *Block at First Sight*](https://learn.microsoft.com/en-us/defender-endpoint/configure-block-at-first-sight-microsoft-defender-antivirus) · [Red Team Infrastructure Wiki](https://github.com/bluscreenofjeff/Red-Team-Infrastructure-Wiki) (filtrado en redirectores) · *kill date* verificado contra fuente: [BishopFox/sliver — `client/command/generate/commands.go`](https://github.com/BishopFox/sliver/blob/master/client/command/generate/commands.go) (las seis `--limit-*`), [Cobalt Strike — *Starting the Team Server*](https://hstechdocs.helpsystems.com/manuals/cobaltstrike/current/userguide/content/topics/welcome_starting-cs-team-server.htm), [Mythic — *C2 Parameters*](https://docs.mythic-c2.net/customizing/c2-related-development/mythic-definition/2.1.2-c2-parameters) (`killdate`, `default_value=365`) y [Elastic — *Extracting Cobalt Strike Beacon Configurations*](https://www.elastic.co/security-labs/extracting-cobalt-strike-beacon-configurations) (el campo `kill_date` recuperable) · marco contractual en [[04 - Pre-engagement II - RoE y kick-off]].
