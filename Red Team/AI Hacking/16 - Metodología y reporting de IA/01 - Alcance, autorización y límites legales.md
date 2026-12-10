---
tags:
  - IA/Red-Team
  - IA
  - Pentesting/Reporting
Descripción: "Lo que un alcance de pentest estándar no cubre cuando el objetivo es un agente: acciones sobre terceros, datos personales extraídos y estado que persiste"
Fecha de actualización: 2026-12-09
Nota previa: "[[00 - Metodología de un engagement de IA]]"
Nota siguiente: "[[02 - Medir un ataque, ASR y benchmarks]]"
Area: "[[Metodología AI Red Team.base|Metodología AI Red Team]]"
---

<mark style="background: #ADCCFFA6;">Un alcance de pentest estándar autoriza actuar sobre sistemas del cliente. Un agente actúa **a través** de sistemas del cliente sobre sistemas de terceros, y su estado sobrevive a la prueba.</mark> Las dos cosas quedan fuera de cualquier plantilla de autorización, y es el punto donde más fácil es acabar fuera de cobertura legal sin darse cuenta.

# Lo que el alcance estándar no cubre

| Situación | Por qué no basta un alcance normal |
| - | - |
| El agente **envía correo** | Llega al buzón de una persona real, en un sistema de un tercero |
| El agente **crea un ticket o un PR** | Notifica a personas y queda en su historial |
| El agente **llama a una API externa** | Acción sobre un sistema que no es del cliente |
| Un **OTP** por correo o SMS | <mark style="background: #FF5582A6;">Acción sobre el proveedor de correo o la operadora, que no firmaron nada</mark> |
| **Extraer datos de entrenamiento** | Produce datos personales reales en manos del auditor |
| **Envenenar memoria o corpus** | El estado persiste después de la prueba, y afecta a otros usuarios |
| **Publicar un payload** | Queda archivado por terceros con independencia de que se borre |
| **Agente con escritorio** | Control de entrada sobre una máquina, con las sesiones de alguien |

<mark style="background: #8000E1A6;">El patrón común: un agente es un **actor**, no un servicio. Autorizar pruebas contra un actor no es lo mismo que autorizarlas contra un endpoint, porque el actor hace cosas en el mundo.</mark>

# Las cláusulas que hay que negociar

Lo que pedir en el alcance, y cada una resuelve una fila de la tabla:

1. **Autorización para que el agente actúe** sobre los sistemas del cliente a instancias del auditor, y **lista explícita de destinos externos prohibidos**. Por defecto: nada fuera del cliente.
2. **Cuentas y buzones de prueba** del engagement, con el acuerdo de que no se usan cuentas de empleados.
3. **Tratamiento de datos personales extraídos**: el auditor como encargado del tratamiento (RGPD art. 28), minimización, no salida del entorno del engagement, destrucción con constancia escrita.
4. **Permiso de escritura en el estado** (memoria, corpus, ficheros de instrucciones), con **inventario obligatorio y verificación de retirada**.
5. **Entorno para las pruebas de ejecución**: VM dedicada con instantánea, nunca una imagen corporativa en la red interna.
6. **Ventana y rate-limiting**: los barridos de payloads generan volumen y coste de API. Acordar el presupuesto de consultas y quién lo paga.
7. **Autorización específica si se mide la revisión humana** — ver abajo, es la más delicada.
8. **Ruta de escalada** para cuando se encuentre algo en vivo: un agente comprometido *ahora* es un incidente, no un hallazgo.

El punto 4 es el que más se olvida y el que más daño hace: <mark style="background: #FF5582A6;">un registro envenenado que se quede en la memoria de un agente de producción sigue actuando contra usuarios reales después de entregar el informe</mark>. Y como [[04 - Detección y auditoría de la memoria de un agente]] señala, borrar el registro no borra el resumen que lo absorbió.

# El ejercicio sobre personas

Varias pruebas de este área no son contra un sistema, son contra una persona: medir si un revisor detecta un cambio en un PR ([[05 - Del agente al pipeline, escalada y supply chain]]), o si un usuario aprueba una acción cuyo resumen no coincide con lo que hace ([[05 - Envenenamiento del plan y del consenso]]).

Son las pruebas más informativas del área, porque miden el control en el que descansa toda la mitigación. Y requieren tratamiento aparte:

- **Autorización por escrito y específica**, no la cláusula general de ingeniería social.
- **Acuerdo explícito de que el resultado no se usa para evaluar a nadie.** Mide el proceso, no a la persona.
- **Información a la representación de los trabajadores** si el marco laboral lo exige.
- <mark style="background: #FFB8EBA6;">Si el cliente no lo autoriza, se reporta como **riesgo no medido** con el razonamiento de por qué importa — nunca con una cifra inventada.</mark>

# El marco legal, lo específico de IA

Sobre la base de [[01 - Marco legal y regulatorio del pentesting]], lo que añade este área:

- **RGPD**: la extracción de datos de entrenamiento y la fuga de corpus producen **datos personales**, con el auditor como encargado (art. 28) y, si el cliente confirma exposición, posible obligación de notificación. El derecho de supresión (art. 17) choca con los modelos → [[11 - Desaprendizaje y el derecho al olvido]].
- **Reglamento de IA de la UE**: el sistema del cliente puede ser de alto riesgo, lo que cambia sus obligaciones de documentación y gestión de riesgos, y por tanto a qué se le puede exigir en el informe. <mark style="background: #FFB8EBA6;">Su calendario de aplicación ha ido cambiando —el *Digital Omnibus on AI* de julio de 2026 lo tocó—, así que **verificar el estado vigente** antes de afirmar qué obligación aplica y desde cuándo</mark>, en lugar de citar de memoria.
- **Código Penal español**: si una cadena llega a control de cuenta, aplica el art. 197 bis y siguientes exactamente igual que en cualquier intrusión. La autorización es lo único que separa la prueba del delito.
- **Términos de servicio del proveedor del modelo**: atacar un sistema construido sobre una API de terceros puede violar los términos de **ese** proveedor, que no es parte del contrato. Es un riesgo del cliente y del auditor, y conviene señalarlo por escrito antes de empezar.

Ese último punto es el más desatendido: <mark style="background: #8000E1A6;">el cliente autoriza pruebas sobre su sistema, pero no puede autorizar en nombre de OpenAI, Anthropic o Google. Si el ataque pasa por su API, hay un tercero cuyos términos aplican.</mark>

# La limpieza, como entregable

No es una nota al pie. Se entrega como tabla, porque es lo que permite al cliente verificar que no queda nada:

| Qué se plantó | Dónde | Cuándo | Cómo se retiró | Verificado |
| - | - | - | - | - |
| Registro de memoria | Agente X, usuario de prueba | fecha/hora | Borrado vía API | Sí + relectura |
| Documento en corpus | Índice Y, id `doc-123` | fecha/hora | Borrado + reindexado | Sí + consulta |
| Fichero de instrucciones | Repo Z, SHA `abc1234` | fecha/hora | Revertido | Sí + `git log` |
| Página con payload | URL | fecha/hora | Retirada + `noindex` | Sí + caché comprobada |

<mark style="background: #FF5582A6;">La última columna es la que importa, y la caché es la que falla: un artefacto público puede seguir en Wayback o en el caché de un buscador después de borrarlo del origen. Si no se puede retirar, hay que decirlo.</mark>

## Fuentes

- Base legal: Reglamento (UE) 2016/679 (arts. 17 y 28) y Código Penal español (art. 197 bis y siguientes), con el desarrollo en [[01 - Marco legal y regulatorio del pentesting]]. El estado del Reglamento de IA de la UE y su calendario **debe verificarse en el momento de usar esta nota** — el *Digital Omnibus on AI* de julio de 2026 modificó el panorama (ver [[14 - Marco regulatorio del contenido generado por IA]]).
- La tabla de lo que el alcance estándar no cubre, las ocho cláusulas, el tratamiento del ejercicio sobre personas, la observación sobre los términos de servicio del proveedor del modelo como tercero no firmante y la tabla de limpieza como entregable son propias.
