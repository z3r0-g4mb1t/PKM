---
tags:
  - Wi-Fi/Moderno
  - Pentesting/Explotacion
Descripción: "Un cliente con varios enlaces simultáneos, una sola PTK derivada de la MAC del MLD y claves de grupo por enlace: qué rompe eso en el arsenal clásico"
Fecha de actualización: 2026-12-16
Nota previa: "[[01 - Descubrimiento de APs en 6 GHz]]"
Nota siguiente: "[[03 - Captura y herramientas en la banda alta]]"
Area: "[[Wi-Fi moderno.base|Wi-Fi moderno]]"
---

<mark style="background: #ADCCFFA6;">MLO rompe la premisa sobre la que está construido todo el instrumental de 802.11: que un cliente vive en un canal</mark>. Bajo *Multi-Link Operation* un cliente se asocia simultáneamente por 2,4, 5 y 6 GHz, y reparte o duplica el tráfico entre esos enlaces. Capturar una banda deja la conversación incompleta.

Pero la consecuencia interesante no es ésa, sino la de las claves.

# La arquitectura de direcciones

Wi-Fi 7 introduce dos niveles de dirección MAC, y es donde está todo:

| Nivel | Qué es | Dónde aparece |
| ----- | ------ | ------------- |
| **MLD MAC** | La dirección del *dispositivo* lógico | Cuerpo de (Re)Association, **tramas de datos**, 4-way handshake, 802.1X |
| **Link MAC** | La dirección de cada radio | **Cabecera** de las tramas, tramas de gestión |

```mermaid
graph TD
    A["STA MLD<br/>MAC: AA:AA:…"] --> B["Enlace 2,4 GHz<br/>MAC: AA:01:…"]
    A --> C["Enlace 5 GHz<br/>MAC: AA:02:…"]
    A --> D["Enlace 6 GHz<br/>MAC: AA:03:…"]
    E["AP MLD<br/>MAC: BB:BB:…"] --> F["Radio 2,4"]
    E --> G["Radio 5"]
    E --> H["Radio 6"]
```

<mark style="background: #FFB86CA6;">La cabecera de la trama lleva la MAC del enlace; el cuerpo de la asociación y el handshake llevan la del MLD</mark>. Un analizador que extraiga las direcciones de la cabecera —que es lo que hacen todas las herramientas de 2020— obtiene las equivocadas.

# El cambio que rompe el arsenal

La PTK se deriva **una sola vez**, usando las MAC del MLD, y la misma clave sirve en todos los enlaces:

| Clave | Ámbito |
| ----- | ------ |
| **PTK** | **Una** para todo el MLD, derivada de las MAC del **MLD** |
| **GTK** | Una **por enlace** (difusión) |
| **IGTK** | Una por enlace (protección de gestión) |
| **BIGTK** | Una por enlace (protección de beacons) |

> [!danger]+ La derivación usa la MAC del MLD, no la del enlace
> La PTK sale de la PMK, los dos nonces y **las dos MAC del MLD**. Las herramientas que reconstruyen la PTK —o que preparan un hash `22000` para `hashcat`— toman las MAC de la cabecera de las tramas EAPOL.
>
> <mark style="background: #FF5582A6;">Con MLO esas MAC son las del enlace, y la derivación con ellas da un resultado incorrecto</mark>: un handshake capturado sale de la cadena `hcxpcapngtool` → `hashcat -m 22000` como material que nunca va a casar, sin que nada indique por qué.

Es un fallo silencioso, y es el tipo de cosa que hace perder días: la captura parece buena, el hash se genera, `hashcat` corre, y la contraseña correcta nunca aparece. La conversión tiene que tomar las MAC del **cuerpo** de la (Re)Association, no de la cabecera.

# La autenticación ocurre en un solo enlace

El otro hecho estructural: la autenticación se hace sobre **un único enlace de establecimiento**; las demás radios no se autentican por separado, porque la credencial se vincula a nivel de MLD.

| Consecuencia | Para el atacante |
| ------------ | ---------------- |
| El 4-way está en **un** enlace | <mark style="background: #8000E1A6;">No hay que capturar los tres: hay que capturar **el bueno**</mark> |
| No se sabe cuál es de antemano | Hay que cubrir las tres bandas o acertar |
| No hay tres oportunidades | Una asociación = un handshake, no tres |

<mark style="background: #FFB8EBA6;">Esto contradice la intuición de que MLO complica la captura</mark>. No multiplica el material; lo concentra en un enlace que el atacante no elige. Y como el AP MLD puede establecer el enlace por 6 GHz —donde casi nadie tiene radio en monitor— la dificultad práctica es de hardware, no de criptografía → [[03 - Captura y herramientas en la banda alta]].

# Por qué MLO exige WPA3 y SAE-EXT-KEY

Wi-Fi 7 **no permite** operar a tasas 802.11be ni usar MLO sin WPA3 o Enhanced Open con PMF, más protección de beacons en AP y cliente. Y el AKM que se usa es **SAE-EXT-KEY** (`00-0F-AC:24`), que exige *hash-to-element*.

| Efecto | Detalle |
| ------ | ------- |
| Sin WPA2 en MLO | El repertorio de PSK clásico no aplica |
| **PMF obligatorio** | La deauth no funciona contra un MLD |
| **H2E obligatorio** | <mark style="background: #FF5582A6;">El canal lateral de Dragonblood queda cerrado</mark> |
| Beacon protection en ambos extremos | Los beacons del AP real no se pueden modificar |

La tercera fila es la que cierra la discusión: el ataque de *hunting-and-pecking* que permitía inferir la contraseña por canal lateral **no existe con H2E**, y H2E es obligatorio aquí → [[03 - Dragonblood - canales laterales y downgrade de grupo]] y [[04 - WPA3, SAE y OWE]].

# Lo que sigue funcionando

| Vector | ¿Aplica a un MLD? |
| ------ | ----------------- |
| **Evil twin** | **Sí**: el cliente busca el SSID, no el MLD → [[00 - Anatomía de un evil twin]] |
| **Captura en 2,4 GHz del M2 del cliente** | Sí, si existe una variante WPA2 del SSID |
| **Robo de PSK desde un host** | Sí → [[03 - Robo de PSK desde máquinas comprometidas]] |
| **Ataque al portal cautivo** | Sí: es capa de aplicación → [[00 - Anatomía de un portal cautivo]] |
| **802.1X: spraying, relay, EAP downgrade** | Sí: el EAP va por encima |
| Deauth | **No** |
| PMKID | **No**: SAE no lo produce igual |
| Dragonblood (canal lateral) | **No**: H2E obligatorio |

<mark style="background: #8000E1A6;">La lista de lo que sobrevive es la lista de lo que no depende del enlace radio</mark>: suplantar el SSID, robar la credencial del endpoint, y atacar lo que corre por encima. Eso es exactamente donde se concentra el trabajo útil contra un despliegue Wi-Fi 7, y es la conclusión que tiene que estar en el informe.

# Superficie nueva, sin explorar

| Pregunta abierta | Por qué importa |
| ---------------- | --------------- |
| ¿Se puede forzar el **enlace de establecimiento**? | Llevarlo a 2,4 GHz lo pone al alcance de un monitor corriente |
| ¿Qué pasa si se desactiva un enlace a mitad de sesión? | Transición de estado no explorada públicamente |
| ¿Las GTK por enlace se renuevan de forma coherente? | Un desfase recuerda a *mixed key* → [[03 - FragAttacks - fragmentación y agregación]] |
| ¿Verifica el MLD la autenticidad de las MAC de enlace? | Hay solicitudes de patente que lo proponen, lo que sugiere que no era automático |

<mark style="background: #FFB86CA6;">Ninguna de las cuatro tiene PoC pública en 2026</mark>, y la primera es la que más rendimiento tendría: si un atacante puede influir en qué banda se usa como enlace de establecimiento, recupera la capacidad de capturar el handshake con hardware de 2,4 GHz. Es superficie de investigación, no de engagement.

> [!info]+ Fuentes de esta nota
> Que las tramas de datos —incluidos el 4-way handshake y las de 802.1X— usan la MLD MAC mientras las de gestión usan la link MAC, de los [requisitos de WiFiCx para Wi-Fi 7](https://learn.microsoft.com/en-us/windows-hardware/drivers/netcx/wificx-wi-fi-7) de Microsoft. Que la PTK se deriva una vez con la MLD MAC para aplicarse a todos los enlaces, y que GTK, IGTK y BIGTK son **por enlace**, del análisis de [*Wi-Fi 7 Multi-Link Association* en mrn-cciew](https://mrncciew.com/2025/09/08/wi-fi-7-multi-link-association/); esa misma fuente describe que el cuerpo de la (Re)Association lleva la MLD MAC y la cabecera la link MAC. Que la autenticación ocurre en un único enlace de establecimiento y la credencial se vincula a nivel de MLD, del mismo análisis. Que Wi-Fi 7 exige WPA3 o Enhanced Open con PMF y protección de beacons para operar a tasas 802.11be y usar MLO, de la [guía técnica de Wi-Fi 7 de Cisco Meraki](https://documentation.meraki.com/Wireless/Design_and_Configure/Architecture_and_Best_Practices/Wi-Fi_7_(802.11be)_Technical_Guide), citada también en [[00 - El estándar 802.11 y sus generaciones]]. La verificación de autenticidad de las MAC durante el handshake aparece descrita en solicitudes de patente (p. ej. US 11824980), no en el estándar: se recoge aquí como indicio, no como hecho normativo. `SAE-EXT-KEY` como AKM `00-0F-AC:24` y su requisito de H2E se verificaron en hostap 2.12 y están en [[04 - WPA3, SAE y OWE]].
