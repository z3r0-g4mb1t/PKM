---
tags:
  - Wi-Fi/Rastreo
  - OSINT
Descripción: "El servicio de posicionamiento de Apple devuelve 400 BSSID vecinos por consulta sin autenticar: cómo se mapea el mundo y por qué afecta a quien viaja con un router"
Fecha de actualización: 2026-12-16
Nota previa: "[[01 - Derrotar la aleatorización de MAC]]"
Nota siguiente: "[[03 - Arsenal, legalidad y detección del rastreo]]"
Area: "[[Rastreo inalámbrico.base|Rastreo inalámbrico]]"
---

<mark style="background: #ADCCFFA6;">Un teléfono sabe dónde está sin GPS porque pregunta a un servicio qué BSSID hay cerca de los que ve. Esa base de datos es pública de facto, y consultarla al revés —de BSSID a coordenadas— es el eje de la inteligencia geográfica por Wi-Fi</mark>.

Hasta 2024 esto se consideraba un problema acotado. El trabajo de Rye y Levin, publicado en IEEE S&P 2024, demostró que es mucho peor.

# El hallazgo de 2024

| | |
| - | - |
| Trabajo | *"Surveilling the Masses with Wi-Fi-Based Positioning Systems"* |
| Autores | Erik Rye y Dave Levin (University of Maryland) |
| Publicado en | **IEEE S&P 2024** |

El mecanismo es sencillo y está en el diseño del servicio de Apple:

```mermaid
graph LR
    A["Consulta por UN BSSID"] --> B["Servicio de posicionamiento<br/>de Apple"]
    B --> C["Posición de ese BSSID"]
    B --> D["Posición de hasta 400<br/>BSSID vecinos<br/>QUE NADIE PIDIÓ"]
    D --> E["Siguiente consulta<br/>desde uno de ellos"]
    E --> B
```

| Dato verificado | Valor |
| --------------- | ----- |
| BSSID vecinos devueltos por consulta | **Hasta 400**, no solicitados |
| Autenticación | **Ninguna** |
| Límite de tasa | **Ninguno** |
| Coste | Gratuito |
| Corpus que reunieron los autores | **490 940 552 BSSID** |
| Tiempo para un mapa mundial | *"in only a matter of days"* |

<mark style="background: #FF5582A6;">Los 400 vecinos no solicitados son el fallo</mark>: convierten una consulta puntual en un rastreo exhaustivo por difusión. Se empieza con un BSSID conocido y se recorre el planeta saltando de vecino en vecino. La corrección que proponen los autores es exactamente ésa: que el servicio deje de devolver geolocalizaciones de vecinos no pedidos.

> [!warning]+ Cuidado con la cifra que circula
> Varias fuentes secundarias hablan de "más de 2 000 millones de puntos de acceso". <mark style="background: #FFB8EBA6;">El corpus que el propio paper declara es de **490 940 552** BSSID</mark>. Al citar esto en un informe, usar la cifra del paper, no la de la prensa.

# Por qué importa, y a quién

La consecuencia no es saber dónde está un router fijo —eso es público desde WiGLE— sino lo que pasa con los que **se mueven**:

| Dispositivo | Consecuencia |
| ----------- | ------------ |
| Router doméstico fijo | Revela la dirección del domicilio |
| **Punto de acceso móvil / hotspot de teléfono** | <mark style="background: #FFB86CA6;">Revela el recorrido de la persona</mark> |
| Terminal satelital portátil | Revela el despliegue y su movimiento |
| Router de una caravana o un barco | Revela el itinerario |
| AP de un vehículo de empresa | Revela rutas de reparto |

<mark style="background: #8000E1A6;">Un BSSID que aparece en coordenadas distintas a lo largo del tiempo es una traza de movimiento de quien lo transporta</mark>, y ni esa persona ni el fabricante tuvieron que hacer nada mal: basta con encender el dispositivo donde haya un iPhone cerca.

El equipo de seguridad de producto de SpaceX implementó aleatorización de BSSID en sus productos a raíz del trabajo, según los propios autores. Es la señal de que el riesgo se consideró real por un fabricante afectado.

# La defensa, y su límite

La recomendación de los autores es **aleatorizar el BSSID**: generar un identificador nuevo en cada arranque, o al cambiar de ubicación, para que el dispositivo aparezca como otro distinto ante el servicio de posicionamiento.

| Medida | Quién la aplica |
| ------ | --------------- |
| **Aleatorización de BSSID** | El fabricante del AP |
| Sufijo `_nomap` en el SSID | <mark style="background: #FFB8EBA6;">Google lo respeta; no es universal</mark> |
| `_optout` | Microsoft |
| Formulario de exclusión de Apple | Por BSSID, manual |
| Apagar el AP móvil cuando no se usa | El usuario |

> [!important]+ `_nomap` no borra lo ya recogido
> Añadir `_nomap` al SSID pide que **no se vuelva a indexar**; no retira lo que ya está en la base de datos. Y sólo lo honra quien decida honrarlo.
>
> La defensa real es la primera fila: que el BSSID no sea estable. Todo lo demás es confiar en la buena voluntad de terceros.

# WiGLE, que es la otra mitad

WiGLE es la base de datos comunitaria de BSSID geolocalizados, alimentada por contribuciones de wardriving. Es consultable por BSSID y por SSID.

| Consulta | Qué devuelve |
| -------- | ------------ |
| Por **BSSID** | Dónde se ha visto ese AP y cuándo |
| Por **SSID** | <mark style="background: #FF5582A6;">Todos los sitios donde existe una red con ese nombre</mark> |
| Por zona geográfica | Qué redes hay en un área |

La segunda es la que cierra el círculo con [[00 - Qué revela un dispositivo sin conectarse a nada]]: si un probe request revela que un teléfono busca `MOVISTAR_A4F2`, buscar ese SSID en WiGLE da la calle. <mark style="background: #8000E1A6;">De una trama de gestión capturada en la acera de una oficina al domicilio de un empleado, en dos pasos</mark>.

> [!danger]+ No subir las capturas del engagement a WiGLE
> El flujo de wardriving produce ficheros que se pueden exportar directamente al formato de WiGLE. <mark style="background: #FF5582A6;">Subir una captura hecha en el perímetro de un cliente publica la posición de sus APs y de los de sus vecinos</mark>, de forma permanente y para cualquiera.
>
> La herramienta lo hace en un comando y nadie avisa. El procedimiento correcto está en [[01 - Wardriving y cartografía de RF]].

# Cómo se usa en una auditoría

| Uso | Valor |
| --- | ----- |
| Confirmar que un AP del cliente está indexado públicamente | **Hallazgo directo** |
| Encontrar APs del cliente fuera del inventario | Alto: *shadow IT* geolocalizado |
| Demostrar la exposición de un AP móvil corporativo | Alto, y gráfico |
| Localizar a un empleado concreto | <mark style="background: #FF5582A6;">Fuera de alcance salvo mandato explícito</mark> |

La última fila es la frontera. Técnicamente es el mismo procedimiento; legalmente y contractualmente no lo es. Qué se puede hacer y bajo qué autorización está en [[03 - Arsenal, legalidad y detección del rastreo]].

# Qué reportar

| Hallazgo | Recomendación |
| -------- | ------------- |
| APs corporativos indexados en WiGLE y en el servicio de Apple | Asumir que la posición es pública; no depender de ella como control |
| **APs móviles corporativos sin aleatorización de BSSID** | Exigirla al fabricante o retirar el producto |
| SSID corporativo único y buscable | Valorar un nombre menos identificable |
| Empleados con hotspots personales en el perímetro | Política de dispositivos, no control técnico |

<mark style="background: #FFB86CA6;">La segunda es el hallazgo con más recorrido</mark>: afecta a cualquier organización con flota, con personal desplazado o con terminales portátiles, y la mitigación no está en sus manos sino en la del fabricante. Es exactamente el tipo de riesgo que un informe debe elevar en vez de cerrar con "configúrese correctamente".

> [!info]+ Fuentes de esta nota
> El hallazgo, el mecanismo de los hasta 400 BSSID vecinos no solicitados, la ausencia de autenticación y de límite de tasa, el corpus de **490 940 552** BSSID, la frase *"in only a matter of days"*, la mitigación propuesta de aleatorización de BSSID y su adopción por el equipo de seguridad de producto de SpaceX, de *"Surveilling the Masses with Wi-Fi-Based Positioning Systems"*, Erik Rye y Dave Levin, [IEEE S&P 2024](https://www.cs.umd.edu/users/dml/papers/wifi-surveillance-sp24.pdf). La discrepancia con la cifra de "2 000 millones" procede de coberturas secundarias y se señala como tal. Los sufijos `_nomap` (Google) y `_optout` (Microsoft) son los mecanismos de exclusión publicados por esos proveedores.
