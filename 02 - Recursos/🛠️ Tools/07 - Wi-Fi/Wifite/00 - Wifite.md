---
tags:
  - Wi-Fi
  - Pentesting/Explotacion
  - Tipo/Introduccion
Descripción: "El automatizador de ataques a WPA, WPS y WEP, y el lío de versiones que hay que resolver antes de usarlo: wifite2, wifit3 y el fork de kimocoder"
Fecha de actualización: 2026-12-16
Nota previa: 
Nota siguiente: 
Area: "[[Wifite.base|Wifite]]"
---

<mark style="background: #ADCCFFA6;">`wifite` ataca todo lo que oye, por orden de facilidad, sin preguntar</mark>: escanea, ordena los objetivos por potencia, prueba WPS, luego PMKID, luego handshake, luego WEP, y guarda lo que consigue. Es el "apunta y dispara" del Wi-Fi, y su valor real no es atacar sino **barrer un parque entero rápido** para saber dónde merece la pena insistir.

Antes de usarlo hay que resolver qué versión se está usando, porque la más citada es la abandonada.

# El lío de versiones

> [!danger]+ `derv82/wifite2` ya no es el repositorio bueno
> Su propio README lo dice en la primera línea: *"A new version of Wifite has been released: **wifit3**"*, y poco después: *"If you are looking for wifite2, check out https://github.com/kimocoder/wifite2 for the most-supported version of wifite2"*.
>
> <mark style="background: #FF5582A6;">El repositorio con más estrellas es el que su propio autor desaconseja</mark>, y es el que citan casi todos los temarios.

| Repositorio | Estado | ★ |
| ----------- | ------ | - |
| `derv82/wifite` | La versión original, histórica | — |
| **`derv82/wifite2`** | <mark style="background: #FFB86CA6;">Desaconsejado por su autor</mark>; push 2026-08-05 | 8 317 |
| **`derv82/wifit3`** | **v0.8.1 (2026-12-16)**: el sucesor | 4 194 |
| **`kimocoder/wifite2`** | **3.0.0 (2026-11-11)**: el fork mantenido de la rama 2 | 1 783 |

En Kali, el paquete `wifite` apunta históricamente a la rama 2. Hay que comprobar qué versión está instalada antes de dar por hecho nada:

```shell-session
$ wifite --version
$ apt-cache policy wifite
```

# Qué ataca, por orden

| # | Ataque | Flag para forzarlo |
| - | ------ | ------------------ |
| 1 | **PMKID** (activado por defecto) | `--pmkid` |
| 2 | **WPS Pixie-Dust** offline (por defecto) | `--wps-only --pixie` |
| 3 | WPS fuerza bruta de PIN online (por defecto) | `--wps-only --no-pixie` |
| 4 | **Handshake** 4-way y crackeo offline (por defecto) | `--no-wps` |
| 5 | WEP: replay, chopchop, fragment, hirte, p0841, caffe-latte | — |

<mark style="background: #8000E1A6;">Que el PMKID vaya primero y por defecto es lo que hace útil a la herramienta en 2026</mark>: es el único ataque de la lista que no necesita clientes ni desautenticación, así que es el que funciona contra una red con PMF → [[03 - PMKID en 2026 y los APs que siguen respondiendo]].

# Las opciones que importan

| Opción | Efecto |
| ------ | ------ |
| `-c <canal>` | Fija el canal: **necesario** para el decloaking automático |
| `--no-deauths` | <mark style="background: #FF5582A6;">Desactiva toda desautenticación</mark> |
| `-5` | Habilita 5 GHz (*"for some wireless cards"*) |
| `--cracked` | Muestra lo ya crackeado, con BSSID, nombre y fecha |
| `--crack` | Prueba handshakes o PMKID guardados contra un diccionario |
| `--bully` | Usa `bully` en vez de `reaver` para WPS |

`--no-deauths` es la opción que convierte a `wifite` en una herramienta usable en un engagement con restricciones: <mark style="background: #FFB8EBA6;">sin ella, la herramienta desautentica por su cuenta como parte del flujo normal</mark>, lo que es denegación de servicio contra usuarios reales. Hay que ponerla siempre que la deauth no esté explícitamente autorizada → [[00 - Metodología de un engagement Wi-Fi]].

# La validación de handshakes

Una función que casi nadie conoce y que vale por sí sola: *"Validates handshakes against `pyrit`, `tshark`, `cowpatty`, and `aircrack-ng` (when available)"*.

<mark style="background: #8000E1A6;">Cuatro validadores distintos sobre el mismo fichero reducen los falsos positivos</mark>, que son el problema clásico de la captura de handshakes: `aircrack-ng` da por bueno material que `cowpatty` rechaza y viceversa. Si los cuatro están instalados, un handshake que pase los cuatro es un handshake de verdad → [[02 - El formato 22000 y los message pairs]].

# Dependencias

| Grupo | Herramientas |
| ----- | ------------ |
| Obligatorias | `aircrack-ng`, `aireplay-ng`, `iw`, `ip`, `tshark` |
| WPS | `reaver` (con su `wash`) o `bully` |
| PMKID | `hashcat`, `hcxdumptool`, y el conversor de `hcxtools` |

> [!warning]+ Errata en el propio README: `hcxpcaptool`
> El README cita **`hcxpcaptool`**, que es el nombre **retirado** de la herramienta. Desde la rama 6.x de `hcxtools` el conversor se llama **`hcxpcapngtool`**, y la rama actual es la **8.1.0**.
>
> <mark style="background: #FF5582A6;">Un montaje que siga el README al pie de la letra buscará un binario que ya no existe</mark>, y el fallo se manifiesta como "no se pudo convertir la captura" sin más explicación → [[00 - La suite hcx]].

Su README avisa además de algo que conviene retener: *"Other pen-testing distributions (such as BackBox or Ubuntu) have outdated versions of the tools used by Wifite"*. La herramienta es tan buena como la pila que tiene debajo.

# Cuándo usarlo

| Situación | ¿Wifite? |
| --------- | -------- |
| Barrer un parque grande y ver qué cae | **Sí**: es para lo que sirve |
| Laboratorio, CTF, validar una configuración propia | Sí |
| Engagement con restricción de deauth | Sólo con `--no-deauths` |
| Un objetivo concreto y una hipótesis | **No**: la cadena `hcx` a mano |
| WPA3, Enterprise, OWE | **No**: no los cubre |
| Hay que explicar en el informe qué se hizo | No: ataca por su cuenta |

<mark style="background: #FFB86CA6;">La última fila es la pega de fondo</mark>: `wifite` decide qué ataques lanza, así que el informe no puede afirmar con precisión qué se probó contra cada AP. Para eso hace falta una secuencia explícita → [[11 - Arsenal de cracking Wi-Fi]].

> [!info]+ Fuentes de esta nota
> Lista de ataques, opciones, dependencias, el aviso sobre distribuciones desactualizadas, la lista de validadores de handshake y las dos recomendaciones de versión, del [README de `derv82/wifite2`](https://github.com/derv82/wifite2), consultado el 2026-12-16. Versiones y fechas de `derv82/wifite2`, `derv82/wifit3` (v0.8.1, 2026-12-16) y `kimocoder/wifite2` (3.0.0, 2026-11-11), de la API de GitHub la misma fecha. El cambio de nombre de `hcxpcaptool` a `hcxpcapngtool` está en el changelog de [`ZerBea/hcxtools`](https://github.com/ZerBea/hcxtools).
