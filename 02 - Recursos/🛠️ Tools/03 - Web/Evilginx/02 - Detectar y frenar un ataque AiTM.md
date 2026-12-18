---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Authentication
  - Tipo/Deteccion
Descripción: "Qué rastro deja un proxy AiTM antes y durante el ataque, qué detecciones existen de verdad y por qué la defensa más recomendada no cubre lo que Evilginx roba"
Fecha de actualización: 2026-12-17
Nota previa: "[[01 - Phishlets, lures y sesiones en Evilginx]]"
Nota siguiente:
Area: "[[Evilginx.base|Evilginx]]"
---

El problema de detectar un AiTM es que <mark style="background: #FF5582A6;">en el log del proveedor de identidad **no hay nada anómalo**: el usuario correcto introdujo su contraseña correcta y completó su MFA</mark>. Todo el rastro está fuera del evento de autenticación: antes, en la infraestructura que el atacante tuvo que levantar; y después, en cómo se usa la sesión.

# Antes del ataque: la infraestructura es visible

La herramienta necesita un dominio y un certificado TLS válido, y <mark style="background: #ADCCFFA6;">la emisión de ese certificado queda registrada públicamente en los logs de **Certificate Transparency**</mark>. Ese es el punto de detección más temprano y el menos explotado.

```shell-session
# Certificados emitidos para dominios que contienen el nombre de la organización
$ curl -s "https://crt.sh/?q=%25empresa%25&output=json" | jq -r '.[].name_value' | sort -u
```

Lo que se busca son variantes del dominio corporativo: `empresa-login.htb`, `login-empresa.htb`, `empresa.htb.otro-dominio.htb`, homógrafos. Monitorizarlo de forma continua —`certstream`, o el servicio de *brand monitoring* que se tenga— convierte una detección reactiva en una ventana de días antes de que llegue el primer correo.

Las otras señales previas:

| Señal | Dónde |
| - | - |
| Registro de dominios parecidos | Monitorización de registros DNS, servicios de *typosquatting* |
| Resolución DNS de esos dominios desde la red corporativa | Logs del resolver interno |
| <mark style="background: #FFB86CA6;">Peticiones salientes a un dominio registrado hace pocos días</mark> | Proxy de salida: la edad del dominio es uno de los indicadores de más señal |
| Enlaces en correo que pasan por un redirector antes del destino | Gateway de correo |

> [!warning]+ Por qué el enlace "no hace nada" cuando lo abre el analista
> Un lure puede llevar un `ua_filter` —una expresión regular contra el `User-Agent`— y un `redirector`, una página intermedia inocua. <mark style="background: #8000E1A6;">El efecto buscado es exactamente que los *crawlers* de seguridad y el analista que investiga reciban algo benigno mientras el objetivo recibe el proxy</mark>.
>
> Consecuencia operativa para un SOC: que una URL reportada por un usuario parezca inofensiva **no la descarta**. Hay que detonarla con el `User-Agent` y, si se puede, desde la geografía del objetivo, y comparar. Un enlace que responde distinto según quién lo pida es por sí solo un indicador.

# Durante y después: la sesión

La detección real no está en el login sino en el **uso** de la sesión resultante. Microsoft Entra ID Protection tiene detecciones específicas para esto, y conviene conocer sus nombres exactos porque es lo que aparece en el portal:

| Detección | Qué marca |
| - | - |
| **Attacker in the Middle** | Indicio directo de retransmisión de la autenticación |
| **Anomalous Token** | <mark style="background: #FFB86CA6;">Características atípicas del token o uso desde una ubicación no habitual</mark> |
| **Unfamiliar sign-in properties** | Desviación del patrón habitual del usuario |

> [!important]+ Un cambio reciente que afecta a la respuesta
> Microsoft **dejó de remediar automáticamente** las sesiones en las detecciones de robo de token —*Anomalous token* y *Attacker in the Middle* incluidas—: ahora expone los detalles de la sesión para que se investiguen, en vez de cortarlas sola.
>
> <mark style="background: #FF5582A6;">Eso traslada la responsabilidad al equipo</mark>: si una política de acceso condicional basada en riesgo de usuario se dispara con una de esas detecciones, el usuario tiene que cambiar la contraseña y reautenticarse con MFA, pero la contención de la sesión activa hay que ejecutarla. Una organización que diera por hecho el comportamiento anterior tiene hoy un hueco en su *playbook*.

Las señales genéricas, para quien no esté en Entra:

- **Misma sesión desde dos ASN o dos geografías** en una ventana corta. Es la señal de mayor valor y aplica a cualquier plataforma.
- **Cambio de `User-Agent` dentro de una sesión** sin reautenticación.
- <mark style="background: #8000E1A6;">**Registro de un método de autenticación nuevo** poco después del login</mark>: una passkey, un autenticador, un dispositivo unido. Es el paso de persistencia, y es el evento que convierte un incidente de sesión en uno de identidad.
- **Creación de reglas de reenvío de correo** justo después, el objetivo clásico de estas campañas.

# Las defensas, por eficacia real

| Medida | Qué cierra |
| - | - |
| <mark style="background: #FF5582A6;">**MFA resistente a phishing** (WebAuthn/passkeys)</mark> | El ataque entero, por construcción: la firma va atada al origen |
| Exigir **dispositivo conforme o unido** en acceso condicional | La sesión robada no sirve desde la máquina del atacante |
| **Comprobación de red conforme** (Global Secure Access) | Idem, por la vía de la ubicación |
| Bloquear el **device code flow** | El vector hermano, que esquiva al proxy por otro camino |
| [[18 - Gestión de sesión y cookies modernas#Cómo funciona DPoP, y cómo se prueba\|DPoP]] / tokens atados a mTLS | La cookie robada es inútil sin la clave privada |
| Monitorización de *Certificate Transparency* | Da aviso **antes** de la campaña |
| Formación anti-phishing | Poco: el dominio es plausible y el login es el real |

La última fila merece el matiz, porque es donde muchas organizaciones ponen el presupuesto: <mark style="background: #FFB8EBA6;">contra un AiTM bien montado, la formación rinde mucho menos que contra el phishing clásico</mark>. No hay faltas de ortografía, ni un formulario mal copiado, ni un certificado inválido: hay el login auténtico servido desde un dominio parecido. Pedirle al usuario que detecte eso es pedirle que compare cadenas de texto mejor que un navegador.

## Token Protection: la defensa que no cubre lo que se roba

Merece un apartado porque es la recomendación que más circula y la que más se malinterpreta. **Token Protection** en acceso condicional ata el token de inicio de sesión al dispositivo que lo emitió, de modo que un token retransmitido se rechaza. Es exactamente la defensa correcta en concepto.

El problema es el alcance. Cubre clientes nativos soportados —Exchange Online, SharePoint Online y Teams en Windows—, y <mark style="background: #FF5582A6;">**no** cubre las cookies de sesión del navegador, que es precisamente lo que roba un AiTM</mark>.

> [!warning]+ Atribución de este dato
> La cobertura de clientes nativos está en la documentación oficial de Microsoft. La afirmación concreta de que las cookies de sesión de navegador quedan fuera procede de una respuesta de **Microsoft Q&A**, no de la documentación del producto: es coherente con el alcance documentado, pero conviene comprobarlo contra la referencia de Token Protection antes de ponerlo en un informe como limitación citada.

La conclusión que sí se sostiene: <mark style="background: #8000E1A6;">Token Protection es una capa útil pero no sustituye a la MFA resistente a phishing contra este ataque concreto</mark>. Un informe que recomiende solo Token Protection para mitigar AiTM está recomendando una defensa que no toca el vector principal.

# Respuesta ante un AiTM confirmado

El orden importa, y el error más común es empezar por lo que no sirve:

1. **Revocar las sesiones**, no solo cambiar la contraseña. Un reset de contraseña no invalida por sí mismo las cookies ya emitidas en muchas configuraciones, y el atacante sigue dentro.
2. **Revisar los métodos de autenticación registrados** y los dispositivos unidos desde la fecha del compromiso, y retirar los que no reconozca el usuario. Es el paso que la mayoría se salta y el que determina si el atacante conserva acceso.
3. **Revisar reglas de reenvío y delegaciones** del buzón.
4. **Buscar la misma infraestructura** contra otros usuarios: una campaña rara vez tiene un solo objetivo, y el dominio ya identificado es un indicador que se puede cazar hacia atrás en los logs del proxy.
5. **Reautenticar con MFA** y, si la detección vino de una política de riesgo, cerrar el ciclo de riesgo del usuario.

> [!info]+ Fuentes
> - [Microsoft — Token theft playbook](https://learn.microsoft.com/security/operations/token-theft-playbook) (nombres de las detecciones *Anomalous Token* y *Attacker in the Middle*, y el cambio en la remediación automática) · [Remediate risks and unblock users](https://learn.microsoft.com/entra/id-protection/howto-identity-protection-remediate-unblock)
> - [Token protection en acceso condicional](https://learn.microsoft.com/entra/identity/conditional-access/concept-token-protection) · [Protecting tokens in Microsoft Entra ID](https://learn.microsoft.com/entra/identity/devices/protecting-tokens-microsoft-entra-id)
> - `ua_filter` y `redirector` como opciones de lure, leídas de `core/terminal.go` de [Evilginx](https://github.com/kgretzky/evilginx2).
