---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Supply-Chain
  - Tipo/Introduccion
Descripción: "Atacar lo que la aplicación confía en vez de la aplicación - resolución de paquetes, pipeline de build e infraestructura, y por qué el triaje aquí es distinto"
Fecha de actualización: 2026-12-29
Nota previa:
Nota siguiente: "[[01 - Dependency confusion y resolución de paquetes]]"
Area: "[[Supply chain web.base|Supply chain web]]"
---

Todas las clases de vulnerabilidad del resto del vault atacan **lo que la aplicación hace con tu entrada**. Esta ataca otra cosa: <mark style="background: #ADCCFFA6;">lo que la aplicación **confía** sin comprobarlo</mark> — el nombre de un paquete, el título de un pull request, un parámetro que su CDN interpreta, el contenido de un fichero de build que nadie pensaba publicar.

El cambio de perspectiva es el que cuesta. En un test clásico la pregunta es "¿qué le puedo mandar a este endpoint?". Aquí es: **"¿qué consume esta organización, de dónde, y quién puede poner algo ahí?"**

# Las tres capas

```mermaid
flowchart LR
    A["Dependencias<br/>npm, PyPI, Maven"] --> B["Pipeline de build<br/>CI/CD, Actions"]
    B --> C["Infraestructura<br/>CDN, proxy, storage"]
    C --> D["Aplicación en producción"]
    A -.->|"nombre no registrado"| X1["Dependency confusion"]
    B -.->|"input no confiable<br/>en un run:"| X2["Workflow injection"]
    C -.->|"feature documentada<br/>expuesta al cliente"| X3["Abuso de infraestructura"]
```

| Capa | Lo que se ataca | Dónde se mira |
| - | - | - |
| **Dependencias** | Cómo un cliente de paquetes resuelve un nombre a un registro | `package.json`, `.npmrc`, lockfiles, bundles publicados |
| **Pipeline** | Qué entrada no confiable llega a un paso con privilegios | `.github/workflows/*.yml`, logs de build |
| **Infraestructura** | Features del CDN/proxy/storage que el cliente puede activar | Cabeceras y parámetros que el edge interpreta |

Las tres comparten una propiedad que las hace raras de reportar: <mark style="background: #FFB86CA6;">el componente vulnerable suele estar funcionando **exactamente como está documentado**</mark>. npm resuelve un nombre no mapeado contra el registro público porque eso es lo que dicen sus docs. S3 acepta `response-content-type` porque es un parámetro de su API. Envoy no sanea cabeceras internas porque la petición le llegó clasificada como interna.

Hay una **cuarta superficie** que el esquema de arriba no recoge y que en la práctica es la más corta: <mark style="background: #FFB86CA6;">el puesto del propio desarrollador</mark>. Quien ejecuta código en la máquina de un mantenedor no necesita secuestrar un namespace ni envenenar un artefacto — firma y empuja commits con sus credenciales, y entra en el pipeline por la puerta principal. Se trata en [[08 - El puesto del desarrollador - servidores locales de las extensiones]].

# Por qué el triaje cambia

Eso tiene dos consecuencias prácticas que conviene interiorizar antes de invertir horas:

- **El reporte no puede ser "la librería/el servicio X es vulnerable".** El proveedor te responderá, con razón, que es el comportamiento documentado. El hallazgo es **la configuración de este cliente concreto**, y hay que demostrarlo sobre sus activos.
- **El impacto se demuestra, no se deduce.** "Este nombre de paquete interno no está registrado en npm" no es un hallazgo; "registré el nombre y el build de la organización lo descargó" sí lo es — y <mark style="background: #FF5582A6;">ese segundo paso puede estar fuera de alcance</mark>, porque implica publicar código en un registro público y provocar su ejecución en infraestructura ajena.

> [!danger]+ El límite legal y de alcance, que aquí es estrecho de verdad
> La supply chain es el área donde es más fácil cruzar la línea sin darse cuenta:
> - **Publicar un paquete** con un nombre interno de la organización es colocar código ejecutable en un registro público. Aunque sea inerte, lo descargará quien no debía. Si el programa no lo autoriza explícitamente, no se hace: se reporta el nombre no registrado y se deja que ellos lo reclamen.
> - **Abrir un pull request** para probar un workflow ejecuta código en los runners de la organización.
> - **Envenenar la caché del CDN** afecta a usuarios reales que no son parte del test.
>
> Lo correcto es **reproducir contra infraestructura propia** (tu repo, tu bucket, tu CDN con la misma configuración) y reportar el patrón con la evidencia de la configuración del objetivo. Ver [[01 - Reglas, legalidad y conducta|las reglas de alcance]].

# Qué cubre este sub-tema

- [[01 - Dependency confusion y resolución de paquetes]] — por qué un nombre sin registrar es un vector, qué dicen de verdad las docs de npm, y por qué el "arreglo" de los scopes no está documentado como arreglo.
- [[02 - Inyección en workflows de CI-CD]] — entrada no confiable en un `run:`, y la diferencia exacta entre `pull_request` y `pull_request_target`.
- [[03 - Abuso de infraestructura - features documentadas como superficie]] — overrides de respuesta en S3, cabeceras internas de Envoy, debugging de Akamai.
- [[04 - Fuga de código por source maps y artefactos de build]] — qué se publica sin querer junto al bundle y cómo se reconstruye el código fuente a partir de un mapa.
- [[05 - Patrones de ataque en GitHub Actions - pwn request, workflow_run y artefactos]] — los cuatro patrones que convierten un workflow mal escrito en escritura sobre el repositorio.
- [[06 - Plan especulativo - ejecución de código en plataformas de Terraform]] — por qué `terraform plan` no es una operación de solo lectura y cómo se roban las credenciales cloud del runner.
- [[07 - Repo jacking - reclamación de namespaces abandonados]] — el nombre de organización que queda libre tras un renombrado, y qué protege de verdad la retirada de namespaces de GitHub.
- [[08 - El puesto del desarrollador - servidores locales de las extensiones]] — la cuarta superficie: los servidores en `localhost` que levanta el tooling y el estado real de Local Network Access.

Y el recorrido operativo que las une —qué se mira primero, qué se puede demostrar sin cruzar la línea y cuándo parar— en [[09 - Playbook de supply chain web]].

Lo que queda **fuera** y vive en otro sitio: los registros de artefactos y GitOps como objetivo en sí (Argo CD, Harbor) están en [[04 - Cadena de suministro - Argo CD, Harbor y registros de artefactos]], y los agentes de IA en el SDLC en [[04 - Agentes en CI-CD y secretos de ambiente]].

## Fuentes

- Las notas del sub-tema citan sus fuentes primarias por-claim (docs de npm, docs de GitHub Actions, el draft ECMA-426 y la investigación de PortSwigger). Esta introducción no aporta datos propios que verificar
