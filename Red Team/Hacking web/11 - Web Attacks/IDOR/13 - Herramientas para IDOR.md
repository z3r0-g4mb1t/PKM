---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - IDOR
  - Tipo/Arsenal
Descripción: "Autorize y Auth Analyzer configurados paso a paso, por qué uno falla donde el otro funciona, y qué parte del trabajo sigue siendo irreductiblemente manual"
Fecha de actualización: 2026-12-29
Nota previa: "[[12 - Detección, evasión y prevención de IDOR]]"
Nota siguiente: "[[13b - Playbook de IDOR]]"
Area: "[[IDOR.base|IDOR]]"
---
Ninguna herramienta sabe qué objeto *debería* ver un usuario, así que ninguna encuentra IDOR por sí sola. Lo que sí hacen —y es muchísimo— es <mark style="background: #ADCCFFA6;">reproducir todo tu tráfico con otra identidad y marcar dónde la respuesta no cambió</mark>. Eso convierte el trabajo de comparar cientos de peticiones a mano en revisar una lista de banderas rojas.

# Autorize: la configuración que decide si funciona

De Barak Tawily, y el estándar de facto. La idea: navegas con el usuario **privilegiado** y Autorize repite cada petición con la sesión del usuario **de bajo privilegio** y también sin sesión alguna.

<mark style="background: #FF5582A6;">La dirección importa y es la causa número uno de resultados inútiles</mark>: si lo configuras al revés —navegar como usuario raso con el token del administrador cargado— no estás probando nada, porque el administrador puede acceder a todo legítimamente.

Configuración, en orden:

1. Pestaña **Autorize** → pegar en el cuadro de texto las cabeceras de la sesión de **bajo privilegio**, una por línea. Normalmente `Cookie: session=...` o `Authorization: Bearer ...`.
2. **Intercept filters**: añadir un filtro de ámbito para que solo procese el host objetivo. Sin esto, Autorize repite peticiones a Google Analytics y el panel se vuelve ilegible.
3. **Enforcement detector**: definir qué marca una respuesta de "acceso denegado" en *esta* aplicación. <mark style="background: #FFB86CA6;">Es el paso que casi todo el mundo omite y el que determina si los resultados valen algo</mark>: por defecto compara longitud de respuesta, y basta un timestamp variable en el cuerpo para que todo salga amarillo.
4. `Autorize is off` → `Autorize is on`, y navegar la aplicación como privilegiado.

Los tres estados y qué hacer con cada uno:

| Estado | Significado | Acción |
| - | - | - |
| 🟢 `Enforced!` | La respuesta cambió: el control funciona | Nada |
| 🔴 `Bypassed!` | <mark style="background: #FF5582A6;">Respuesta idéntica con la sesión de bajo privilegio</mark> | Reproducir en Repeater y confirmar el dato |
| 🟡 `Is enforced??? (please configure)` | No puede decidir | Ajustar el *enforcement detector*, o revisar a mano |

> [!important]+ Configurar el *enforcement detector* bien
> La opción útil no es la longitud: es **una huella de contenido**. Busca la cadena que aparece *solo* cuando el acceso se deniega en esta aplicación —`"Unauthorized"`, `"forbidden"`, `"error":"403"`— y configúrala como *Fingerprint* en la respuesta "enforced". Si en cambio la aplicación no rechaza nunca y siempre devuelve `200` con un cuerpo distinto, configura la huella al revés: una cadena que solo aparece cuando **sí** hay datos (`"email":`).
>
> <mark style="background: #8000E1A6;">Un detector bien puesto convierte doscientos amarillos en tres rojos</mark>, y esos tres son el informe.

# Auth Analyzer: cuando Autorize se rompe

Resuelve dos limitaciones concretas de Autorize:

- **Varias sesiones a la vez.** Defines N identidades y repite cada petición para todas, así que pruebas escalada horizontal y vertical en una sola pasada.
- <mark style="background: #FFB8EBA6;">**Extracción y reemplazo automático de parámetros**</mark>. Autorize reenvía la petición tal cual, lo que la rompe en cualquier flujo con token anti-CSRF o con IDs encadenados: el token de A no vale para la sesión de B y recibes un error que no distingue de un bloqueo de autorización. Auth Analyzer extrae el valor de una respuesta anterior con una regla (`Extract` por regex o por nombre de parámetro) y lo sustituye en las peticiones siguientes de esa identidad.

La regla práctica: <mark style="background: #FF5582A6;">si la aplicación tiene CSRF tokens o identificadores que cambian por sesión, Autorize dará falsos "Enforced" y hay que usar Auth Analyzer</mark>. Si no los tiene, Autorize es más rápido de poner en marcha.

| Extensión | Dónde gana | Dónde pierde |
| - | - | - |
| **Autorize** | Configuración en dos minutos, panel claro | Se rompe con anti-CSRF y con IDs encadenados |
| **Auth Analyzer** | Varias identidades, parámetros dinámicos | Más configuración inicial |
| **AuthMatrix** | Matriz roles × peticiones, **repetible y exportable**: la mejor para un informe formal | Hay que construir la matriz a mano |
| **AutoRepeater** | Reemplazos arbitrarios en todo el tráfico; base para pruebas a medida | No interpreta nada: tú decides qué es un fallo |

# Descubrir las referencias antes de probar el acceso

```shell-session
# Parámetros ocultos de un endpoint concreto
$ arjun -u https://target/api/profile -m JSON --stable

# Superficie grande, muy rápido
$ x8 -u https://target/api/profile -w params.txt -X POST --body '{"%s":"%s"}'

# Endpoints y referencias desde el JavaScript del front-end
$ katana -u https://target -jc -kf all -d 3 -silent | tee urls.txt
$ grep -oE '"[a-z_]*(id|uuid|key|token)"' bundle.js | sort -u
```

**Param Miner** (Burp) hace lo mismo desde dentro del proxy y además descubre cabeceras no documentadas. Su valor en IDOR es concreto: encuentra el parámetro `user_id` que el endpoint acepta aunque el front-end no lo envíe nunca — <mark style="background: #FFB86CA6;">el caso en que la aplicación acepta una referencia que ni siquiera sabía que exponía</mark>.

# Enumeración y referencias opacas

```shell-session
# Barrido con el oráculo en el cuerpo, no en el estado
$ ffuf -w <(seq 1 5000) -u https://target/api/user/FUZZ \
    -b "session=$COOKIE" -mr '"email":' -rate 20 -o out.json -of json
```

Para referencias codificadas o hasheadas: [CyberChef](https://gchq.github.io/CyberChef/) para reconstruir la cadena de transformaciones, `hashid` para identificar el algoritmo y `hashcat` si hay que romper una preimagen corta. El método está en [[09 - Bypass de referencias codificadas|la nota 09]].

> [!warning]+ Lo que `nuclei` y los escáneres no van a encontrar
> `nuclei` tiene plantillas para patrones conocidos de `BOLA` —APIs con el `id` en la ruta—, y sirven para un barrido masivo inicial. Pero <mark style="background: #FF5582A6;">la cobertura es estructuralmente limitada</mark>: una plantilla no sabe si el objeto devuelto te pertenece. Encontrará el endpoint que responde `200` a cualquier ID; no te dirá si eso es un IDOR o el catálogo público de productos.
>
> Lo mismo vale para los escáneres comerciales. El trabajo irreductible es el de la nota 07: dos cuentas, el inventario de identificadores y el juicio sobre qué dato no debería ser visible.

> [!important]+ Flujo de referencia
> 1. **Recon**: Param Miner, `arjun`/`x8` y análisis del JS para inventariar referencias y endpoints ocultos.
> 2. **Detección**: Autorize o Auth Analyzer con dos sesiones, con el *enforcement detector* bien configurado.
> 3. **Confirmación manual** en Repeater, aplicando las [[12 - Detección, evasión y prevención de IDOR|ocho técnicas de evasión]] si el control resiste.
> 4. **Impacto**: `ffuf` o Intruder con *Grep-Extract*, parando en cuanto esté demostrado.
> 5. **Informe** de la cadena completa, no del eslabón: [[11 - Encadenamiento de IDOR|leak → privesc → ATO]].

Sobre una API con decenas de operaciones y varios roles, este flujo se queda corto: Autorize solo reproduce lo que navegas, así que hay que construir la **matriz identidad × operación × objeto** antes de probar nada, y rellenarla con un script sobre la especificación — [[11 - Autorización a escala - la matriz rol x endpoint]].

El último sub-tema es [[14 - Introducción a XXE|XXE Injection]], que ataca el motor XML del back-end.

> [!info]+ Fuentes de referencia
> - [Autorize](https://portswigger.net/bappstore/f9bbac8c4acf4aefa4d7dc92a991af2f) (BApp Store, Barak Tawily) — estados y *enforcement detector*.
> - [YesWeHack — Test privilege escalation with Auth Analyzer](https://www.yeswehack.com/learn-bug-bounty/pimpmyburp-auth-analyzer-test-horizontal-vertical-privileges-escalation) — configuración de identidades y extracción de parámetros.
> - [Arjun](https://github.com/s0md3v/Arjun) · [x8](https://github.com/Sh1Yo/x8) · [Param Miner](https://github.com/PortSwigger/param-miner) · [katana](https://github.com/projectdiscovery/katana)
> - [CyberChef](https://gchq.github.io/CyberChef/) (GCHQ)

> [!info]+ El procedimiento completo
> El orden de uso y el criterio de elección: [[13b - Playbook de IDOR]].
