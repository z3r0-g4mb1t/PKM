---
tags:
  - Ingenieria
  - Transformacion-Digital
Descripción: "De las metodologías ágiles a DevOps: lean management y las prácticas que sostienen la entrega continua, de TDD a la integración continua"
Fecha de actualización: 2026-12-24
Nota previa: ""
Nota siguiente: ""
Area: "[[Transformación Digital.base|Transformación Digital]]"
---

Los **ciclos de vida en cascada y en V fracasaron** porque los ==proyectos complejos tenían muchos requisitos y las implementaciones no estaban supervisadas por los clientes==.

# Nacen las metodologías ágiles
Como **respuesta a la rigidez de los métodos tradicionales**.
* **Flexibilidad ante cambios**, ==entregas frecuentes== de software funcional, comunicación y ==colaboración con el cliente==.
* **Extreme programming:** enfoque en adaptabilidad, coste, tiempo, calidad, alcance, comunicación, simplicidad, feedback, respeto y valentía `=>` ==se basa en las exigencias del cliente==.
* **Manifiesto ágil:** ==prioriza individuos sobre herramientas==, ==software funcional== sobre documentación extensa, ==adaptabilidad== ante cambios.

*El desarrollo software es un proceso de aprendizaje.*

*Los sistemas modernos requieren adaptaciones constantes porque son imprevisibles.*

*Los ciclos de vida del software deben estar integrados con las operaciones.*

# DevOps
**Integra los equipos de desarrollo y operaciones** para eliminar silos → *Cambio de cultura*.
Promueve un ==flujo continuo desde el desarrollo hasta la operación==.

## Lean management
Aplicar los ==principios Lean a la gestión del proyecto==.
- `Definir el valor` + `mapear el flujo de valor` + `crear el flujo` + `crear un sistema "pull"` + `buscar la perfección`.

## Prácticas
### 1.- Desarrollo dirigido por pruebas (TDD)
1. **Fase red:** escribir los ==test==.
2. **Fase green:** ==arreglar== los test fallidos.
3. **Fase refactor:** ==mejorar== el código.

### 2.- Integración continua (CI)
**Cambios frecuentes y pruebas automatizadas** para ==detectar errores rápidamente==.
- `Plan` → `Code` → `Build` → `Test`

### 3.- Despliegue continuo (CD)
**Automatización hasta la entrega final** del código al entorno de producción.
- `Test` → `Release` → `Deploy` → `Operate`
