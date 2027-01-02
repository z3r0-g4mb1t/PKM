---
tags:
  - Wi-Fi/Trama
  - Pentesting/Explotacion
  - Tipo/Introduccion
Descripción: "La familia de ataques que ataca el formato de la trama y no el handshake, por qué son idénticos contra WPA2 y WPA3, y el mapa de KRACK, FragAttacks y Kr00k"
Fecha de actualización: 2026-12-16
Nota previa: 
Nota siguiente: "[[01 - KRACK y la reinstalación de clave]]"
Area: "[[Trama.base|Trama]]"
---

Todo lo demás de este área ataca **cómo se acuerda la clave**: el handshake, el PMKID, SAE, EAP. <mark style="background: #ADCCFFA6;">Esta familia ataca lo que pasa **después**: cómo se trocea, se agrega, se numera y se descifra cada trama</mark>. Y como ese tratamiento es idéntico en WPA2 y en WPA3, migrar no cierra ninguno de estos fallos.

Es la parte que los temarios no cubren y la que más distingue a un operador que entiende 802.11 de uno que ejecuta herramientas.

# La frase que lo resume

El README de FragAttacks lo dice sin rodeos:

> *"Note that the attacks are identical against WPA2 and WPA3 because their CCMP and GCMP encryption ciphers are identical."*

<mark style="background: #FF5582A6;">WPA3 cambió el handshake, no el cifrado</mark>. CCMP y GCMP son los mismos, el encapsulado es el mismo, la fragmentación y la agregación son las mismas. Cualquier fallo en esa capa sobrevive a la migración.

Y el propio proyecto añade que los ataques aplican también a TKIP y, en parte, a **WEP**: *"To illustrate that Wi-Fi has been vulnerable since its creation"*. Son fallos de diseño de 1997 que nadie miró hasta 2020.

# El mapa de la familia

```mermaid
graph TD
    A["Ataques a nivel de trama"] --> B["KRACK · 2017<br/>Reinstalación de clave<br/>→ reutilización de nonce"]
    A --> C["Kr00k · 2019<br/>Clave todo-ceros tras<br/>la disociación"]
    A --> D["FragAttacks · 2021<br/>Fragmentación y agregación<br/>3 de diseño + 8 de implementación"]
    A --> E["Bypass de PMF<br/>Lo que la protección de<br/>gestión NO cubre"]
    B --> F["Parcheado en<br/>el suplicante"]
    C --> G["Parcheado en<br/>el firmware"]
    D --> H["Parcheado parcialmente;<br/>el diseño sigue"]
```

| Familia | Qué rompe | Estado en 2026 |
| ------- | --------- | -------------- |
| **KRACK** (2017) | La instalación de la PTK/GTK | Parcheado; residual en IoT → [[01 - KRACK y la reinstalación de clave]] |
| **Kr00k** (2019) | El vaciado del búfer al disociar | Parcheado en firmware → [[02 - Kr00k y la clave de ceros]] |
| **FragAttacks** (2021) | Fragmentación y agregación (11 CVE) | <mark style="background: #FFB86CA6;">Diseño sin arreglar</mark> → [[03 - FragAttacks - fragmentación y agregación]] |
| **Bypass de PMF** | Lo que 802.11w deja fuera | Por diseño → [[04 - Los límites reales de PMF]] |

# Por qué importan en un engagement de 2026

La objeción evidente es que todo esto está parcheado. Tres respuestas:

| Realidad | Consecuencia |
| -------- | ------------ |
| **El parque IoT no se parchea** | Cámaras, sensores y controladores de 2018 siguen desplegados |
| Los fallos de diseño de FragAttacks **no se parchearon** | Mitigados en el receptor, no eliminados |
| El parche depende del **cliente**, no de la red | Un AP perfecto no protege a un cliente vulnerable |
| Son **pruebas de auditoría**, no sólo ataques | La herramienta dice si cada dispositivo es vulnerable |

<mark style="background: #8000E1A6;">La cuarta fila es el uso realista</mark>: estas herramientas se usan en un engagement para **probar dispositivos**, no para tomar la red. Un informe que dice "los 14 terminales de punto de venta son vulnerables a CVE-2020-24588 y no tienen ruta de actualización" es un hallazgo sólido, y es lo que se obtiene aquí.

# El requisito que lo condiciona todo

> [!danger]+ Hace falta hardware específico y drivers parcheados
> FragAttacks sólo funciona con una lista cerrada de tarjetas, *"because some network cards may overwrite the sequence or fragment number of injected frames, or may reorder frames of different priority"*. Una tarjeta que no esté en la lista puede decir que un dispositivo es seguro **cuando no lo es**.
>
> <mark style="background: #FF5582A6;">Ésa es la trampa: un falso negativo silencioso</mark>. El detalle de las tarjetas y los modos está en [[03 - FragAttacks - fragmentación y agregación]].

| Tarjeta | 5 GHz | Modo mixto | Modo inyección |
| ------- | ----- | ---------- | -------------- |
| **Alfa AWUS036ACM** | **Sí** | Driver parcheado | **Sí** |
| Intel Wireless-AC 8265 / 3160 | Sí | Driver parcheado | Sí |
| Alfa AWUS036NHA | No | Driver y firmware parcheados | Driver y firmware parcheados |
| TP-Link TL-WN722N **v1.x** | No | Driver y firmware parcheados | Ídem |
| Alfa AWUS036ACH | Sí | **No** | Sí |

La AWUS036ACM es la única que cubre 5 GHz y los dos modos sin firmware parcheado, lo que la convierte en la elección para este trabajo además de para todo lo demás → [[11 - Arsenal del evil twin]].

# Qué se prueba en una auditoría

| Pregunta | Herramienta |
| -------- | ----------- |
| ¿Los clientes aceptan tramas en claro en una red protegida? | FragAttacks, `ping I,P` |
| ¿Aceptan A-MSDU manipulados? | FragAttacks, §3 |
| ¿Son vulnerables a reinstalación de clave? | `krackattacks-scripts` |
| ¿El firmware vacía el búfer al disociar? | Prueba de Kr00k |
| ¿La red exige PMF, y qué deja fuera PMF? | → [[04 - Los límites reales de PMF]] |
| ¿El aislamiento de clientes es real? | `macstealer` → [[05 - MacStealer y el aislamiento que no aísla]] |

<mark style="background: #FFB8EBA6;">La última es la más reciente y la más aplicable</mark>: `macstealer` comprueba si un cliente puede suplantar a otro dentro de la misma red cuando el AP no aísla correctamente, y es de 2022, no de 2017.

# Cómo se recorre este sub-tema

1. [[01 - KRACK y la reinstalación de clave]] — el fallo que abrió la categoría.
2. [[02 - Kr00k y la clave de ceros]] — el de firmware, el más simple de entender.
3. [[03 - FragAttacks - fragmentación y agregación]] — los doce CVE y las pruebas.
4. [[04 - Los límites reales de PMF]] — qué protege y qué no.
5. [[05 - MacStealer y el aislamiento que no aísla]] — el más moderno.
6. [[06 - Detección y arsenal de la capa de trama]] — qué se ve y con qué se hace.
7. [[07 - Playbook de los ataques a nivel de trama]] — el procedimiento completo de auditoría.

> [!info]+ Fuentes de esta nota
> La cita sobre la equivalencia de los ataques en WPA2 y WPA3, la aplicabilidad a TKIP y WEP, la advertencia sobre tarjetas que falsean el resultado y la tabla de tarjetas soportadas con sus modos, del [README de `vanhoefm/fragattacks`](https://github.com/vanhoefm/fragattacks), consultado el 2026-12-16. El paper es *"Fragment and Forge: Breaking Wi-Fi Through Frame Aggregation and Fragmentation"*, Mathy Vanhoef, USENIX Security 2021.
