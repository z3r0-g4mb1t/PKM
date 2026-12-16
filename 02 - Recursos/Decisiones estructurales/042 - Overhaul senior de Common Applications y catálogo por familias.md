---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-14
Estado: Aceptada
---

## Contexto

El área `19 - Common Applications` venía del módulo 113 de HTB (2021) con **36 notas**, de las cuales WordPress era la única desarrollada (8 notas, ampliada con el módulo 17). El resto de aplicaciones tenía **una o dos notas de 301–520 palabras**: suficientes para reconocer la aplicación, insuficientes para operar contra ella.

Tres carencias concretas:

1. **Ningún eje 2 ni eje 3.** Salvo WordPress, ninguna aplicación documentaba qué telemetría deja un atacante ni qué herramientas se usan y cómo. Las menciones eran del tipo *"usar `droopescan` para el fingerprint"*, sin el comando ni el criterio.
2. **El catálogo de 2021 está desfasado.** Faltaban por completo las aplicaciones que dominan el panorama de 2026: Spring Boot Actuator, Grafana, Argo CD, Harbor, Keycloak, Jupyter, Airflow, MinIO, Metabase, los servidores de inferencia autoalojados.
3. **Erratas de la fuente sin corregir**, algunas verificables contra documentación oficial (el puerto 8500 de ColdFusion descrito como "comunicación por SSL" cuando es el servidor web integrado en claro; la dirección del oráculo 400/404 en la enumeración de tilde de IIS presentada como regla fija cuando las fuentes se contradicen).

## Decisión

**Dos tratamientos según el valor real de la aplicación**, no un formato uniforme:

- **Tier 1 — cuatro notas por aplicación** (`00` enumeración · `01` ataques · `02` detección y evasión · `03` arsenal), en carpeta propia: Tomcat, Jenkins, Splunk, GitLab, **Atlassian** (Confluence/Jira, carpeta nueva). Drupal y Joomla reciben una tercera nota combinada `02 - Detección y arsenal`, porque su telemetría y su arsenal no dan para dos notas de 1100 palabras sin relleno.
- **Tier 2 — nota única expandida a ~1200 palabras** con telemetría y arsenal como secciones internas: PRTG, osTicket, ColdFusion, Shellshock, enumeración de tilde en IIS, thick clients.
- **Carpeta `Catálogo/` nueva, organizada por familias**, con 7 notas: endpoints de gestión · observabilidad · paneles de datos y almacenamiento · Java empresarial · cadena de suministro · datos e IA · identidad federada. Cada familia se define por **el criterio que une a sus miembros**, no por un año ni por una etiqueta de moda.
- `Misc/Otras aplicaciones destacables` pasa de cajón de sastre a **índice del catálogo**, con la tabla de familias y el *mindset* para una aplicación desconocida.

Total: **36 → 56 notas** (+20).

## Alternativas descartadas

- **Una nota por aplicación nueva** (24 notas de 800–1000 palabras para Grafana, Keycloak, Argo CD, Harbor, Zabbix, Nagios, phpMyAdmin, Adminer…). Descartada por dos razones: produce notas que repiten la misma estructura con otro nombre de producto, y **pierde lo que de verdad enseña**, que es el criterio compartido — un Grafana y un Zabbix se atacan distinto pero se priorizan igual, porque los dos guardan credenciales contra todo lo que monitorizan. La nota por familia obliga a formular ese criterio.
- **Carpeta `Catálogo 2026/`** con el año en el nombre. Descartada: es una categoría temporal, el mismo anti-patrón que la skill `pkm-design-grilling` señala. En 2028 el nombre miente.
- **Cuatro notas para todas las aplicaciones**, uniformemente. Descartada: forzaría 1100 palabras de telemetría sobre osTicket, que no las tiene, y produciría relleno — exactamente lo que la guía del vault prohíbe.
- **Partir `Common Applications.base` en bases hermanas por familia** (servidores · CMS · DevOps · datos). Descartada **por ahora**: el `.base` actual agrupa por carpeta con una fórmula, así que las familias nuevas ya aparecen como grupos propios sin tocar nada. Se reconsiderará si el área pasa de ~80 notas.
- **Fusionar los thick clients fuera del área**, a `37 - Whitebox Attacks`. Descartada: su contenido es análisis de binario, no de código fuente, y la cadena del módulo los sitúa aquí.

## Consecuencias

- **La cadena Zettelkasten del área pasa de 36 a 56 eslabones**, con una sola cabeza (`00 - Introducción y metodología`) y una sola cola (`Endurecimiento de aplicaciones`). Verificada la invariante `X.next = Y ⟹ Y.prev = X` en las 56. Atlassian se insertó entre GitLab y CGI; el catálogo, entre `Otras aplicaciones destacables` y `Endurecimiento de aplicaciones`.
- **`Common Applications.base` no se toca.** Su filtro es `Area == link(...)` y su fórmula deriva el nombre de la aplicación de la carpeta, así que `Atlassian` y `Catálogo` aparecen como grupos nuevos sin intervención.
- **Enlaces entrantes añadidos** desde cuatro áreas, para que el catálogo no quede aislado: `37 - Whitebox Attacks/04` (Spring), `10 - Authentication/06` (credenciales por defecto), `12 - SSRF/03` (el proxy de Grafana como SSRF con credenciales) y `38 - Deserialización avanzada/00` (protocolos propietarios de servidores de aplicaciones).
- **Erratas corregidas en el contenido**, con la fuente primaria citada: el puerto 8500 de ColdFusion; la dirección del oráculo en la enumeración de tilde de IIS, sustituida por el método diferencial; el estado de mantenimiento del arsenal de thick clients (dnSpy archivado el 2020-12-21, de4dot y de4dot-cex archivados, JD-GUI estancado desde 2024-07-08), verificado contra la API de GitHub; y la afirmación extendida de que Spring Boot Actuator expone `heapdump` y `env` por defecto, que la documentación de Spring desmiente.
- **`mapeo-paths.md` actualizado** en la fila del módulo 19, y corregida la ruta de SQLMap (`Tools/SQLMap/` → `Tools/03 - Web/SQLMap/`) ahí y en `📋 Temario.md`, donde estaba mal en dos líneas.
- **Sin impacto en `CLAUDE.md`**: la decisión no cambia ninguna convención, solo aplica las existentes a un área que no las tenía.
- **Deuda que deja**: las aplicaciones del catálogo no tienen `.base` propio ni tags por producto (`Grafana`, `Keycloak`…), así que no son filtrables individualmente. Es deliberado — crear 20 tags de producto para 7 notas empeoraría la taxonomía — pero si alguna familia crece hasta justificar carpeta propia, habrá que extraerla y darle su tag.
