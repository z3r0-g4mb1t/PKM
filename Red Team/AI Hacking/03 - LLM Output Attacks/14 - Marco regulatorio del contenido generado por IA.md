---
tags:
  - IA/Red-Team
  - Pentesting/Reporting
Descripción: "Cuando una recomendación técnica coincide con una obligación legal con multa, deja de ser opinión del auditor: cómo usarlo en el informe"
Fecha de actualización: 2027-01-02
Nota previa: "[[13 - Safeguards en producción (Model Armor y ShieldGemma)]]"
Nota siguiente: "[[15 - Detección y evasión en ataques a la salida]]"
Area: "[[LLM Output Attacks.base|LLM Output Attacks]]"
---

La regulación no es materia de pentester, pero **sí es materia de informe**: cuando una recomendación técnica coincide con una obligación legal con multa asociada, deja de ser una sugerencia y pasa a ser un requisito. Saber a qué artículo apuntar cambia cómo se prioriza el hallazgo.

El problema que toda esta legislación intenta resolver tiene dos tensiones: **atribuir responsabilidad** —¿el desarrollador del modelo, quien lo despliega, o quien escribió el prompt?— y **no confundir moderación con censura**, especialmente frente a la libertad de expresión.

# Estados Unidos

En EE.UU. difundir desinformación es, con carácter general, **discurso protegido** salvo que cruce a difamación, incitación a la violencia o fraude. Eso limita mucho lo que se puede regular, y la aproximación es fragmentaria:

- **`TAKE IT DOWN Act`** (*Tools to Address Known Exploitation by Immobilizing Technological Deepfakes On Websites and Networks*), firmada el **19 de mayo de 2025**. Criminaliza publicar —o amenazar con publicar— imágenes íntimas no consentidas (`NCII`) a través de un servicio interactivo, e **incluye explícitamente el material generado por IA**. Obliga a las plataformas cubiertas a implantar un mecanismo de notificación y retirada **en el plazo de un año desde su entrada en vigor** y a retirar el material reportado, junto con las copias idénticas conocidas, **en 48 horas**. El incumplimiento se trata como práctica comercial desleal o engañosa bajo la **FTC Act**, lo que le da a la FTC competencia sancionadora directa. Es la respuesta específica a los deepfakes de esa categoría, no una regulación general de la IA.
- **NIST `AI Risk Management Framework`** — buenas prácticas **voluntarias**: características de un sistema de IA fiable y proceso para desarrollarlo y desplegarlo. Sin fuerza legal, pero es el marco de referencia al que apuntan los contratos federales y buena parte de la industria. Ver [[06 - MITRE ATLAS y NIST AI RMF]].
- **FTC** — puede actuar contra prácticas comerciales engañosas. Si un LLM se usa para fraude o publicidad engañosa, hay competencia sancionadora por la vía del consumidor, no de la IA.

# Unión Europea

Dos normas complementarias, con enfoques distintos.

## Digital Services Act (DSA)

Regula **plataformas**, no IA. Aplica a cualquier proveedor de servicios digitales que opere en la UE, esté donde esté establecido. Obligaciones generales:

- Mecanismos de **notificación y retirada** de contenido ilícito.
- **Sistema de apelación** para quien vea su contenido retirado por error.

Y para las plataformas de mayor tamaño, obligaciones reforzadas:

- **Evaluaciones de riesgo periódicas** que deben cubrir explícitamente desinformación y violencia digital.
- **Mitigaciones efectivas** derivadas de esas evaluaciones: cambios en los algoritmos de recomendación, refuerzo de moderación.
- **Transparencia** sobre políticas de moderación, sistemas algorítmicos y segmentación publicitaria.

<mark style="background: #FFB8EBA6;">La DSA cubre todo el contenido ilícito, no solo el generado por IA</mark> — lo que la hace aplicable a los [[10 - Ataques de abuso y desinformación|ataques de abuso]] sin necesidad de que nadie demuestre que hubo un modelo detrás.

## AI Act

El marco específico de IA. Clasifica los sistemas por nivel de riesgo y asigna obligaciones a cada nivel:

| Nivel | Qué incluye | Obligaciones |
| - | - | - |
| **Riesgo inaceptable** | Puntuación social, sistemas manipulativos que causan daño significativo, explotación de vulnerabilidades | **Prohibidos** |
| **Alto riesgo** | Sanidad, educación, empleo, aplicación de la ley, infraestructuras críticas | Gestión de riesgos, gobernanza de datos, **supervisión humana**, documentación, registro |
| **Riesgo limitado** | Sistemas que interactúan con personas o generan contenido — **aquí caen los LLM** | **Transparencia**: informar de que el contenido es generado por IA, marcar los deepfakes, salvaguardas contra el uso indebido |
| **Riesgo mínimo** | Filtros de spam, videojuegos | Sin regulación específica |

## Calendario — verificado contra el texto oficial el 2027-01-02

<mark style="background: #FF5582A6;">Aviso: el calendario original del AI Act cambió, y cualquier material anterior a mediados de 2026 lo tiene mal.</mark>

La norma que lo cambió es el **[Reglamento (UE) 2026/1744](https://eur-lex.europa.eu/eli/reg/2026/1744/oj)**, de **8 de julio de 2026**, publicado en el DOUE el **24 de julio de 2026** (`OJ L, 2026/1744`) y en vigor al tercer día desde esa publicación. Su título oficial lo describe como modificación de los Reglamentos (UE) 2024/1689, 2018/1139 y 2023/1230 *"as regards the simplification of the implementation of harmonised rules on artificial intelligence (Digital Omnibus on AI)"*.

<mark style="background: #FFB8EBA6;">Conviene citar el número del reglamento modificador, no «el Digital Omnibus»</mark>: el nombre informal no sirve para que el departamento legal del cliente localice el texto, y es lo que separa un hallazgo con fundamento de una mención de prensa.

| Fecha | Qué aplica |
| - | - |
| 1 ago 2024 | Entrada en vigor del AI Act |
| 2 feb 2025 | Prohibiciones de riesgo inaceptable y obligaciones de alfabetización en IA |
| 2 ago 2025 | Obligaciones para modelos de propósito general (GPAI), gobernanza y régimen sancionador |
| **2 ago 2026** ✅ | **Obligaciones de transparencia del art. 50** — las que aplican a los LLM. **Ya exigibles** |
| **2 dic 2026** ✅ | Fin de la prórroga del art. 111(4) para el art. 50(2), y nuevas prácticas prohibidas del art. 5. **Ya exigibles** |
| **2 dic 2027** | Alto riesgo del Anexo III, art. 6(2) *(aplazado desde el 2 ago 2026)* |
| **2 ago 2028** | Alto riesgo del Anexo I, art. 6(1) — IA embebida en productos regulados |
| 2 ago 2030 | Alto riesgo **usado por autoridades públicas** (art. 111(2)) |

Los dos aplazamientos del alto riesgo están en el **art. 1, punto 40(b)** del reglamento modificador, que sustituye la letra (c) del párrafo tercero del art. 113 del AI Act.

> [!important]+ Las dos fechas que importan para un LLM ya pasaron
> <mark style="background: #FF5582A6;">A enero de 2027, el art. 50 completo es derecho aplicable, no un plazo futuro.</mark> Eso cambia por completo cómo se redacta el hallazgo: no es «deberá cumplir antes de», es «incumple una obligación exigible desde hace meses». Sube la prioridad y quita la salida fácil de aplazarlo al siguiente ciclo.
>
> El matiz fino, que es el que suele confundirse: la prórroga hasta el **2 de diciembre de 2026** la introdujo el nuevo **art. 111(4)** (añadido por el art. 1, punto 39(b) del reglamento modificador) y era **estrecha** — cubría a los proveedores de sistemas generativos *"that have been placed on the market before 2 August 2026"*, que *"shall take the necessary steps in order to comply with Article 50(2) by 2 December 2026"*. Es decir, afectaba solo al **marcado legible por máquina** del art. 50(2) y solo a lo ya comercializado; <mark style="background: #8000E1A6;">el deber de divulgación al usuario nunca tuvo prórroga</mark> y es exigible desde el 2 de agosto de 2026 sin excepción. Un cliente que invoque «la prórroga del Omnibus» para no informar de que su chatbot es un chatbot la está aplicando a algo que no cubre.

Las **sanciones** llegan hasta **35 M € o el 7 % de la facturación mundial anual** para prácticas prohibidas, y hasta 15 M € o el 3 % para el incumplimiento de la mayoría del resto de obligaciones. Es el orden de magnitud del RGPD, y es lo que hace que estas fechas importen en un informe.

> [!important]+ Lo que hay que llevarse a un engagement
> <mark style="background: #8000E1A6;">Para un despliegue de LLM en la UE, la fecha operativa es el **2 de agosto de 2026** y el artículo es el **50**.</mark> Las obligaciones de transparencia son concretas y verificables durante un pentest:
> - ¿Se informa al usuario de que está hablando con un sistema de IA?
> - ¿Se marca el contenido generado o manipulado por IA, incluidos los deepfakes?
> - ¿Hay salvaguardas documentadas contra la generación de contenido ilícito?
>
> Un hallazgo formulado como *"el despliegue incumple el art. 50 del AI Act, exigible desde el 2 de agosto de 2026, con sanciones de hasta el 3 % de la facturación"* se prioriza solo. El aplazamiento del alto riesgo a diciembre de 2027 **no afecta** a estas obligaciones: el Omnibus retrasó el Anexo III, no la transparencia.

# Cómo usarlo al redactar

- **Comprobar el nivel de riesgo del sistema** antes de opinar. Un chatbot de soporte es riesgo limitado; el mismo modelo cribando currículums es **alto riesgo** (empleo, Anexo III) y arrastra obligaciones de supervisión humana y gobernanza de datos. La diferencia la marca el caso de uso, no la tecnología — y es exactamente el escenario del segundo lab SMTP de [[05 - Inyección indirecta en RAG, email y web|inyección indirecta]].
- **Anclar la recomendación en la obligación** cuando coincidan. "Implementar supervisión humana sobre las decisiones automatizadas" es una buena práctica; "…que además es obligación del art. 14 para sistemas de alto riesgo" es un requisito.
- **No dar asesoramiento jurídico.** El papel del pentester es señalar el desajuste técnico y la norma aplicable; la evaluación legal la hace el departamento correspondiente. Marcarlo así en el informe evita malentendidos.
- **Fechar la afirmación.** Este calendario ya ha cambiado una vez; conviene escribir "a fecha de este informe" y la fecha de consulta.
