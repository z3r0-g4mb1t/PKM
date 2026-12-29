---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-29
Estado: Aceptada
---

## Contexto

El copiloto de auditoría (ADR 078) consume notas `Tipo/Playbook` en su modo *atasco*, pero el eje solo cubría **18 de 173 sub-temas**, y los 18 no compartían estructura: unos tenían diagrama de flujo, otros no; ninguno tenía una sección homogénea que tradujera **lo que devuelve el objetivo** a la rama que toca.

Dos mediciones de esta sesión fijaron el problema:

- El vault **no indexa evidencia**. Literales como `NT_STATUS_ACCOUNT_LOCKED_OUT`, `NT_STATUS_PASSWORD_MUST_CHANGE`, `Access denied for user` o `Login failed for user` devolvían **cero notas** en todo `Red Team/`. El pentester atascado pega un error literal; el vault estaba indexado por nombre de técnica.
- Faltaba el **post-explotación entero**. Había playbook de web y de Wi-Fi, pero ninguno de «ya tengo un foothold»: ni privesc Linux, ni privesc Windows, ni pivoting, ni las cuatro fases de AD. Es justo donde queda más superficie por delante.

## Decisión

1. **Estructura fija para toda nota `Tipo/Playbook`**, aplicada a los 37: diagrama de flujo en mermaid · sección **`Señales`** · pasos numerados · pata de reporte · criterio de abandono · callout con las notas que sostienen cada paso.
2. **`Señales` es una tabla de tres columnas** —*lo que ves* → *qué significa* → *a dónde va*— poblada con el **string literal** que devuelve el objetivo: códigos `KDC_ERR_*`, `NT_STATUS_*`, prefijos de hash (`$krb5tgs$23$` vs `$18$`), privilegios de token, lecturas de `/proc`, flags de plantilla de CA. Cada tabla lleva debajo un callout `> [!danger]+ Sin control, no hay oráculo` con la comprobación que hay que hacer **antes** de interpretar nada.
3. **19 playbooks nuevos**, llevando el eje de 18 a **37 de 173**: 12 de web (XSS, SQLi, SSRF, File Upload, File Inclusion, autenticación, IDOR, GraphQL, APIs, deserialización, race conditions, lógica de negocio), 4 de AD por fase (credenciales, ACLs+delegación, ADCS, escalada y lateral) y 3 de Pentesting (pivoting, privesc Linux, privesc Windows).
4. **Densidad por alcance** (plantilla `Nota de eje - Playbook` actualizada): 1.000-1.600 palabras para un playbook de sub-tema; 2.000-3.500 para uno de área, que encadena varios sub-temas. Por encima, se parte.
5. **ACLs y delegación comparten un solo playbook**, en `05 - Delegación de Kerberos/38b`, porque son el mismo problema a dos escalas: un principal tiene un derecho sobre un objeto que vale más de lo que su dueño cree.

## Alternativas descartadas

- **Capa de señales como notas aparte**, una por sub-tema. Descartada: duplica el mantenimiento y separa la señal de la rama que dispara, que es precisamente lo que la hace útil. Elegido ponerla dentro del playbook.
- **Capa de señales en todas las notas de técnica**, no solo en los playbooks. Descartada por volumen: son ~1.500 notas y la señal se diluiría. El playbook es el punto natural porque ya es el nodo de decisión del sub-tema.
- **Un playbook por fase de AD en su propia carpeta `15 - Playbook/`**, junto al de compromiso completo. Descartada: rompe la proximidad con las notas que cada uno referencia, y el `Area` quedaría apuntando a un `.base` que no es el del sub-tema.
- **Playbooks separados de ACLs y de delegación.** Descartada: la delegación es un caso de atributo escribible, y separarlos obliga al lector a saber de antemano cuál de los dos tiene delante — que es justo lo que no sabe cuando está atascado.
- **Generar los playbooks que faltaban y dejar los 18 viejos como estaban.** Descartada: sin estructura homogénea el copiloto no puede confiar en que exista la sección `Señales`, y la heterogeneidad es la razón por la que el eje rendía poco.

## Consecuencias

- **El eje pasa de 18 a 37 sub-temas**, y los 37 verifican: 37/37 con diagrama, sección `Señales` nombrada, pata de reporte y criterio de abandono.
- **Seis playbooks preexistentes ganaron pata de reporte** (`AI 16/00`, `AI 17/00`, recon web `34`, Common Applications `19/00`, bug bounty `30/03`, servicios comunes `07/01`), cada una apuntando a la nota de reporting **de su área**, no a una genérica. Una verificación anterior de esta sesión los daba por completos: era laxa, y se corrigió.
- **Los literales que devolvían cero ya se recuperan**: `NT_STATUS_ACCOUNT_LOCKED_OUT` y `NT_STATUS_PASSWORD_MUST_CHANGE` (1 nota cada uno, verificados contra [MS-SAMR § 2.2.1.15](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-samr/7440cfac-6052-4925-84e4-c32e417de300) y [MS-APDS § 2.2](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-apds/172385bd-8812-42e7-a278-3b8a57a47dbd)), `KDC_ERR_PREAUTH_REQUIRED` (3), `EDITF_ATTRIBUTESUBJECTALTNAME2` (3), `krb5tgs$23` (4).
- **Cuatro playbooks de AD entran a mitad de cadena** (`29b`, `38b`, `44b`, `50b`): la cadena Zettelkasten de Active Directory es continua y numerada globalmente, así que fueron inserciones de tres ficheros, no añadidos. Misma razón para `13b - Playbook de IDOR`, que se insertó entre `13 - Herramientas para IDOR` y `14 - Introducción a XXE`.
- **`mapa-del-vault.md` del copiloto** lleva ahora el índice completo de los 37 con ruta, la cobertura corregida a 37/173 y la fila de «tengo un usuario de dominio» enrutando a los cuatro playbooks de fase.
- **El set de regresión sigue en 13 ✅ / 0 ❌** sobre 1.888 ficheros (eran 1.869).
- **Pendiente**: la plantilla pide `Señales` pero las notas de técnica no la tienen, así que un sub-tema sin playbook sigue sin capa de evidencia — quedan 136 de 173.
