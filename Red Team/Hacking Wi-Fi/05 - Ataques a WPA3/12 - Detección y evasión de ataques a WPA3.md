---
tags:
  - Wi-Fi/WPA3
  - Evasion
  - Tipo/Deteccion
Descripción: "Qué huella deja cada ataque a WPA3 en el WIDS, en el controlador y en el cliente, qué evasión funciona de verdad y qué reglas no existen de serie en ningún producto"
Fecha de actualización: 2026-12-16
Nota previa: "[[11 - WPA3-Enterprise y el modo de 192 bits]]"
Nota siguiente: "[[13 - Arsenal de ataque a WPA3]]"
Area: "[[WPA3.base|WPA3]]"
---

Atacar WPA3 es **más ruidoso** que atacar WPA2, y por una razón estructural: <mark style="background: #FFB86CA6;">no hay ataque offline</mark>. Todo lo que se puede hacer contra SAE ocurre delante del AP, que lo cuenta, lo registra y puede alertarlo. Contra WPA2, un PMKID capturado y crackeado en casa no deja casi rastro; contra WPA3 no existe esa opción.

Eso invierte la prioridad: la evasión deja de ser "no dejar firma" y pasa a ser "mantenerse por debajo del umbral", que es un problema de ritmo, no de sigilo.

# Los tres planos de telemetría

| Plano | Qué ve | Quién lo mira |
| ----- | ------ | ------------- |
| **Radio (WIDS/WIPS)** | Tramas `Authentication` con `auth.alg=3`, BSSID duplicados, potencia anómala | Sensores dedicados; cobertura parcial por canal |
| **Controlador / AP** | Intentos SAE fallidos, `Confirm mismatch`, estado de anti-clogging, asociaciones | Siempre presente, casi nunca vigilado |
| **Cliente** | Qué SSID aceptó, qué AKM negoció, qué certificado validó | EDR / MDM; el único punto que siempre está en el sitio |

El segundo es el que importa contra WPA3 y el que menos se explota en defensa. <mark style="background: #8000E1A6;">Un AP que acumula diez mil `Confirm mismatch` desde una MAC ya tiene toda la evidencia necesaria</mark>; lo que falta es que alguien la lea.

# Qué dispara cada ataque

| Ataque | Firma | Dónde se ve |
| ------ | ----- | ----------- |
| **Downgrade de modo transición** | Un cliente que venía negociando SAE pasa a PSK | `CRYPTODROP` de Kismet · WIPS comerciales |
| **Evil twin SAE / collider** | Dos BSSID iguales, o el mismo SSID desde un BSSID no inventariado | `APSPOOF` + `OVERPOWERED` |
| **Fuerza bruta online** | Miles de `Auth alg=3 seq=1` desde una MAC; `Confirm mismatch` en el AP | Log del AP; ningún WIDS lo alerta de serie |
| **Inundación de `Commit`** | Muchas MAC distintas iniciando SAE sin completar | Contador de anti-clogging del AP |
| **DoS por `send-confirm`** | Errores de sincronización contra una MAC concreta | `sae_sync` en el log del AP |
| **Downgrade de grupo** | `status_code = 77` desde el BSSID legítimo | Captura; ninguna regla de serie |
| **Fuzzing (WPAxFuzz)** | Tramas de gestión malformadas | `MALFORMMGMT`, `NULLPROBERESP` |
| **Omisión del elemento OWE Transition** | Un BSS abierto con el SSID de la red OWE | <mark style="background: #FF5582A6;">Ninguna regla existente</mark> |

Las tres filas marcadas como "ninguna regla de serie" son el hueco real de detección de WPA3, y las tres se construyen fácil sobre los eventos que el AP ya emite. Eso es material directo para la sección de recomendaciones de un informe.

# Lo que sí funciona como evasión

| Técnica | ¿Funciona? | Por qué |
| ------- | ---------- | ------- |
| **Rotar la MAC entre intentos** | **No contra el log del AP** | El AP cuenta fallos globales, no sólo por MAC. Y rotar dispara el `PWE` por par de direcciones: con HnP, cada MAC nueva cuesta un bucle distinto |
| **Bajar el ritmo** | **Sí** | Los umbrales del WIDS son de **tasa**, no de presencia. 3 intentos por minuto no llegan a ningún umbral |
| **Atacar en un canal no muestreado** | **Sí** | Un WIDS que salta canales tiene ventanas ciegas; medirlas requiere observar sus sensores |
| **Atacar desde 2,4 GHz cuando el objetivo está en 6 GHz** | **Sí** | Menos sensores suelen cubrir 2,4 GHz; y es donde está el modo transición |
| **No transmitir nada (sólo escuchar)** | **Sí, trivialmente** | El reconocimiento de WPA3 es íntegramente pasivo salvo la prueba de grupos |
| **Suplantar la MAC de un cliente legítimo** | **Contraproducente** | Hace el ataque *más* visible: el cliente real empieza a fallar y alguien llama al soporte |

> [!important]+ Por qué rotar la MAC no esconde nada en SAE
> En WPA2 la MAC del atacante es un identificador y poco más. <mark style="background: #FFB8EBA6;">En SAE la MAC **entra en la derivación del `PWE`**</mark>: `pwd-seed = H(MAX(a1,a2) ‖ MIN(a1,a2), password ‖ counter)` con hunting-and-pecking, y `val = H(0^n, MAX(addrs) ‖ MIN(addrs))` con H2E. Cambiarla no reduce la huella —el AP sigue contando intentos fallidos— y en cambio obliga al AP a rehacer trabajo, que es precisamente la firma del DoS. Rotar la MAC en un ataque a SAE lo hace parecer un ataque de agotamiento.

# El punto ciego que siempre existe

Todo WIDS que no tenga un sensor por canal **salta canales**, y en una red de tres bandas eso son más de 60 canales posibles. Mientras el sensor está en el 149, nadie mira el 1.

```mermaid
graph LR
    A["Sensor WIDS<br/>salta canales"] --> B["Ventana de escucha<br/>por canal: ~200 ms"]
    B --> C["Ciclo completo:<br/>decenas de segundos"]
    C --> D["Ventana ciega por canal:<br/>la mayor parte del tiempo"]
    D --> E["Un ataque corto en un canal<br/>concreto puede no verse nunca"]
```

<mark style="background: #FF5582A6;">Esto no es una debilidad de un producto: es física de una sola radio</mark>. La única defensa es un sensor por banda, y eso cuesta dinero. Señalarlo en el informe, con el número de sensores desplegados frente al número de canales en uso, es un hallazgo cuantificable.

# Lado defensivo: cómo detectarlo de verdad

Por orden de impacto:

1. **Retirar el modo transición** de WPA3 y de OWE. No es detección, es prevención, y elimina el 80 % de lo atacable. El coste es el inventario de clientes antiguos, y ese inventario **es** un entregable.
2. **Encender las alertas que vienen apagadas.** En Kismet, `OVERPOWERED`, `NONCEREUSE` y `NONCEDEGRADE` tienen umbral cero de serie. `OVERPOWERED` es la mejor señal contra un evil twin, porque un AP falso casi siempre está más cerca del cliente que el legítimo.
3. **Inventariar los BSSID legítimos.** `APSPOOF` no dispara sin la lista:

   ```text
   apspoof=CorpWiFi:ssidregex="^CorpWiFi$",validmacs="00:11:22:aa:bb:cc,00:11:22:aa:bb:cd"
   ```

   En una red de 40 APs eso son 40 direcciones, generadas desde el inventario del controlador. El catálogo completo está en [[02 - Alertas y uso como WIDS]].
4. **Alertar sobre `Confirm mismatch` por encima de un umbral.** No existe como regla de serie en casi ningún producto y es la detección directa de la fuerza bruta online. El AP ya emite el evento.
5. **Alertar sobre `status_code = 77` emitido por un BSSID propio** con un grupo que ese AP sí soporta. Es la firma inequívoca de un suplantador haciendo downgrade de grupo.
6. **Alertar sobre un BSS abierto cuyo SSID coincida con el de una red OWE propia.** Es la detección del ataque de omisión del elemento de transición, y tampoco existe de serie.
7. **Telemetría del cliente.** Windows y Android registran el AKM negociado. Recolectarlo y alertar cuando un equipo que debería hablar SAE negoció PSK detecta el downgrade **desde el único punto que siempre está presente**: el equipo atacado.

> [!danger]+ La contención automática sigue teniendo riesgo legal
> Casi todos los WIPS comerciales pueden "contener" un AP no autorizado emitiendo deauth contra él — y con WPA3, además, el intento fracasará por PMF mientras sigue siendo una emisión hostil. Si el AP contenido resulta ser el de la cafetería de al lado, la organización está emitiendo una denegación de servicio contra la red de un tercero. La recomendación correcta es **contención manual previa validación**, no automática por regla.

# Qué va en el informe

El umbral bajo el que hay que mantenerse en cada fase está integrado en [[14 - Playbook de ataque a WPA3]].

Separar siempre dos cosas: **qué detectó el cliente durante la prueba** y **qué habría podido detectar**. Contra WPA3 la segunda es casi siempre la parte valiosa, porque los ataques son ruidosos por diseño y la pregunta real no es si se pueden ver, sino si alguien los está mirando.

Un informe que diga *"lanzamos 4.000 intentos SAE en 90 minutos y nadie los vio; el AP registró 4.000 `Confirm mismatch` desde una única MAC y no existe ninguna regla que los agregue"* es accionable. Uno que diga *"el WIDS no nos detectó"* no lo es.

> [!info]+ Fuentes de esta nota
> Alertas y umbrales de Kismet tomados de su configuración de serie, recogidos en [[02 - Alertas y uso como WIDS]]; `OVERPOWERED`, `NONCEREUSE` y `NONCEDEGRADE` vienen con umbral cero. Fórmulas del `PWE` que incluyen las direcciones MAC, de `sae_derive_pwe_ecc()` y `sae_derive_pwe_from_pt_ecc()` en [`src/common/sae.c`](https://github.com/sensepost/hostapd-mana/blob/2.12/src/common/sae.c) de hostap 2.12. `sae_sync`, `anti_clogging_threshold` y el comportamiento de desconexión del *"offending SAE peer"*, de [`hostapd/hostapd.conf`](https://github.com/sensepost/hostapd-mana/blob/2.12/hostapd/hostapd.conf). `WLAN_STATUS_FINITE_CYCLIC_GROUP_NOT_SUPPORTED = 77`, de `src/common/ieee802_11_defs.h`. El riesgo legal de la contención automática está documentado en las sanciones de la FCC a cadenas hoteleras por bloqueo de puntos de acceso personales.
