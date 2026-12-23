---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-21
Estado: Aceptada
---

## Contexto

Auditando el área de Hacking web contra el bug bounty moderno apareció un hueco medible: `Server Actions` daba **0 resultados** en todo el vault y `persisted quer` también 0, mientras que Next.js, Nuxt, SvelteKit y Remix están hoy bajo una fracción grande de los objetivos de los programas públicos.

El hueco no era "falta una nota de Next.js". El vault ya cubría bien dos fallos *que ocurren en* estos frameworks —el bypass de `middleware` con `CVE-2025-29927` en `10 - Authentication/11`, y el XSS de hidratación en `04 - XSS/Avanzado/10`—, pero ninguno de los dos toca el modelo de confianza propio de la arquitectura: que la frontera servidor/cliente se declara con una directiva dentro de un fichero de componente, y que por tanto hay superficie sin URL que el recon clásico no puede descubrir.

## Decisión

Crear `Red Team/Hacking web/43 - Frameworks SSR modernos/` como sub-tema hermano, con su `.base` Level 2 y cuatro notas: introducción al modelo de frontera, Server Actions como endpoints públicos, fuga de datos en el payload RSC, y metodología/arsenal.

Registrado en `Web Pentesting.base` (Level 1) en la familia `8 · Lógica y avanzado` y como `Net-new (libro / módulos extra)` en la vista por certificación — no es contenido de ningún path de HTB.

## Alternativas descartadas

- **Notas sueltas dentro de `10 - Authentication`** — el bypass de `middleware` vive ahí con razón, pero las Server Actions no son un fallo de autenticación: son control de acceso sobre una superficie que el framework crea. Meterlo ahí habría enterrado el modelo bajo un tema que no lo contiene.
- **Dentro de `02 - Reconocimiento Web`** — tentador porque el método es leer el bundle, y `29 - Recon de JavaScript` ya cubre el pipeline general de JS y *source maps*. Descartado porque el recon es el *medio*, no el tema: el contenido es explotación y modelo de confianza. Resuelto con cross-link bidireccional en vez de ubicación.
- **Un `43 - Frameworks modernos` paraguas que absorbiera también el XSS de hidratación y el bypass de middleware** — habría obligado a mover dos notas que están bien donde están y a romper dos cadenas Zettelkasten sanas, a cambio de agrupar por *tecnología* en lugar de por *clase de fallo*, que es el criterio del vault (regla 1 de «Dónde ubicar contenido»).
- **Esperar a que HTB publique un módulo** — no hay ninguno anunciado, y el valor en bug bounty es inmediato.

## Consecuencias

- `Web Pentesting.base` pasa a 40 sub-temas; la familia `8 · Lógica y avanzado` queda con cinco.
- Queda **deuda explícita**: el sub-tema no cubre los equivalentes de Nuxt, SvelteKit y Remix más allá del *fingerprinting*, porque no se han verificado contra su documentación primaria. Las notas lo dicen en vez de rellenar con suposiciones.
- Se detecta de paso que Web Cache Poisoning **no tiene `.base` propio**: sus 6 notas (`01`-`05` más `18 - Web Cache Deception`) viven dentro de `25 - HTTP/Misconfigurations/`, indexadas por `HTTP Misconfigurations.base`. El contenido existe y está completo; lo que no hay es sub-tema independiente. Queda flaggeado, no tocado — partirlo sería una decisión estructural propia.
- Las citas de la documentación de Next.js llevan fecha de consulta: es un framework con ciclo de cambio rápido y la propia documentación se contradice en un apartado (eliminación de código muerto), lo que obliga a re-verificar antes de dar por buena cualquier garantía.
