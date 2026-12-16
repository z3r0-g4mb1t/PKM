---
tags:
  - Wi-Fi/Evil-Twin
  - Tipo/Introduccion
Descripción: "El portal cautivo que valida la contraseña contra un handshake capturado, cómo encadena sus dos ataques y los dos requisitos que lo descalifican en redes modernas"
Fecha de actualización: 2026-12-16
Nota previa: 
Nota siguiente: 
Area: "[[Fluxion.base|Fluxion]]"
---

<mark style="background: #ADCCFFA6;">`fluxion` hace una sola cosa y la hace mejor que nadie: pedirle la contraseña del Wi-Fi al usuario y **comprobar que es la correcta** antes de darla por buena</mark>. Esa validación es lo que separa un phishing útil de una lista de contraseñas inventadas por gente molesta.

| | |
| - | - |
| Repositorio | [`FluxionNetwork/fluxion`](https://github.com/FluxionNetwork/fluxion) |
| Versión | **v6.39** (2026-11-06) |
| Último *push* | 2026-11-06 |
| Estrellas | 6 075 |
| Origen | *"a remake of linset by vk496"* |

# El flujo completo

Tal como lo describe su propio README:

```mermaid
graph TD
    A["1· Escanear y elegir objetivo"] --> B["2· Handshake Snooper:<br/>capturar un handshake"]
    B --> C["3· Captive Portal:<br/>AP falso imitando al real"]
    C --> D["4· Servidor DNS que<br/>redirige TODO al portal"]
    D --> E["5· Servidor web con el<br/>portal que pide la clave"]
    E --> F["6· Jammer: deauth a los<br/>clientes del AP real"]
    F --> G["7· El usuario teclea<br/>la contraseña"]
    G --> H["8· VALIDACIÓN contra<br/>el handshake capturado"]
    H --> I["9· Si acierta: fin automático<br/>y los clientes se reconectan"]
```

Son **dos ataques encadenados**, y hay que lanzarlos en ese orden:

| Ataque | Qué hace |
| ------ | -------- |
| **Handshake Snooper** | Captura el handshake, *"necessary for password verification"* |
| **Captive Portal** | Levanta el AP falso, el DNS, el web y el jammer |

<mark style="background: #FFB86CA6;">Saltarse el primero deja el portal sin validador</mark>, y entonces `fluxion` no vale más que cualquier otro portal de phishing.

# Por qué la validación importa

Su README: *"All authentication attempts at the captive portal are checked against the handshake file captured earlier. The attack will automatically terminate once a correct key has been submitted."*

| Sin validación | Con validación |
| -------------- | -------------- |
| El usuario teclea lo que sea para quitarse el aviso | Sólo cuenta la contraseña real |
| El informe acaba con una clave que la red rechaza | La clave está confirmada contra el material criptográfico |
| El ataque sigue corriendo indefinidamente | **Se detiene solo** al acertar |
| Varios intentos basura que hay que filtrar a mano | Cero ruido |

<mark style="background: #8000E1A6;">La tercera fila es la que más vale en campo</mark>: un ataque que se detiene solo deja de desautenticar a los usuarios en cuanto tiene lo que buscaba, lo que reduce el impacto y el tiempo de exposición. El README añade que *"the key will be logged and clients will be allowed to reconnect to the target access point"*.

# Los dos requisitos que lo descalifican

> [!danger]+ No sirve contra WPA3-SAE, ni contra una red con PMF
> 1. **Necesita un handshake capturable.** Contra WPA3-SAE puro no existe verificador offline, así que el paso de validación es imposible por construcción → [[00 - Superficie de ataque de WPA3]].
> 2. **Necesita el jammer**, es decir desautenticación sostenida. Con `MFPR=1` las tramas de desasociación van protegidas y el cliente las ignora → [[02 - Forzar el handshake sin romper la red]].
>
> <mark style="background: #FF5582A6;">El segundo requisito es el que lo mata en un parque certificado desde Wi-Fi 6</mark>, donde PMF es obligatorio. Antes de plantear `fluxion` hay que comprobar la columna `pmf` → [[02 - La base de datos del engagement]].

Y un tercer aviso, del propio README: *"Fluxion's attacks' setup is mostly manual, but experimental auto-mode handles some of the attacks' setup parameters"*. No es una herramienta de un comando.

# El detalle legal de las plantillas

Su propio aviso de licencia reconoce que *"Authors do not own the logos under the `/attacks/Captive Portal/sites/` directory"*, acogiéndose al *fair use* de la ley estadounidense.

<mark style="background: #FFB8EBA6;">Eso es un problema real en un engagement europeo</mark>: usar el logotipo de un fabricante o de un operador en un portal de phishing es uso de marca ajena, y el amparo de *fair use* no aplica fuera de EE. UU. Lo correcto es usar una plantilla con la marca **del cliente auditado**, con su autorización por escrito, no la de un tercero.

# Cuándo usarlo

| Situación | ¿Fluxion? |
| --------- | --------- |
| Objetivo PSK concreto, se quiere **la contraseña validada** | **Sí**: es el mejor para eso |
| El diccionario se agotó sin resultado | Sí: es la vía que no depende de la entropía |
| Red con `MFPR=1` | **No**: sin jammer no hay ataque |
| WPA3-SAE | **No**: sin verificador no hay validación |
| Enterprise | No: eso es `EAPHammer` o `berate_ap` |
| Hace falta un montaje reproducible y guionizado | No: el flujo es manual |
| Cobertura amplia de técnicas | No: es monotemático → `airgeddon` |

El contexto, con la comparativa frente al resto de frameworks, está en [[04 - Frameworks automatizados y cuál usar]]; el fundamento del ataque, en [[02 - Evil twin contra WPA2-PSK]].

> [!info]+ Fuentes de esta nota
> Flujo de ataque paso a paso, la frase sobre la validación contra el handshake, la terminación automática, el aviso *"mostly manual"*, el origen como remake de `linset` y el descargo sobre los logotipos, del [README de `FluxionNetwork/fluxion`](https://github.com/FluxionNetwork/fluxion), consultado el 2026-12-16. Versión v6.39 (2026-11-06), último *push* y estrellas, de la API de GitHub la misma fecha.
