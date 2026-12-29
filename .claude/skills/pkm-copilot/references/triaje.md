# Puerta de triaje — antes de que algo se llame hallazgo

Se lee **solo cuando hay un candidato a hallazgo**, no en cada consulta. Su trabajo es *matar el hallazgo sin matar el engagement*: un «no» aquí no termina la sesión, devuelve al pentester a la superficie sin tocar.

> [!success]+ Procedencia — el vault ya lo cubre (desde el 2026-12-29)
> Esta puerta nació como **metodología importada**, adaptada de `triage-validation` de [Claude-BugHunter](https://github.com/elementalsouls/Claude-BugHunter) (contenido CC BY 4.0, Sachin Sharma), porque el vault no tenía el criterio de muerte escrito.
>
> **Ya lo tiene.** La nota es `Red Team/Hacking web/30 - Bug Bounty/08 - Qué no reportar - falsos positivos, duplicados y N-A.md`, y es más precisa que este fichero en dos cosas que importan: trae la lista **P5 de la VRT de Bugcrowd** (v1.19.1, 2026-07-08) por variante en vez de por clase, y los costes reales de cada estado de cierre de HackerOne (`Not Applicable` −5, `Spam` −10, `Informative` 0, con el efecto sobre el Signal).
>
> Consecuencias para la respuesta:
>
> - <mark style="background: #FF5582A6;">Lo que está en esa nota **ya no se marca `Fuera del PKM`**: se cita con su ruta completa, como cualquier otra nota.</mark>
> - **Ante conflicto manda la nota**, no este fichero. Lo de aquí es el resumen operativo para decidir rápido; el criterio de verdad, con sus fuentes, está allí.
> - Sigue siendo `Fuera del PKM` lo que este fichero añade y la nota no desarrolla: la plantilla de retractación del final.
>
> El complemento de redacción sigue estando en `Red Team/Pentesting/11 - Documentación y reporting/` y en `Red Team/Hacking web/30 - Bug Bounty/05 - Escribir un buen reporte.md`.

## Las 7 preguntas · en orden · un «no» = muerto

1. **¿Lo puede hacer un atacante ahora, con una petición real?** Escríbelo como *setup → request → resultado → impacto → coste*. **Si el paso 2 no se puede escribir como una petición concreta, está muerto.**
2. **¿El impacto está en los que el programa acepta?** Fuera de la lista de impactos aceptados no es un hallazgo, por elegante que sea.
3. **¿El asset está en scope?** Ver § Preflight de alcance en `SKILL.md`.
4. **¿Exige privilegios que el atacante no puede conseguir?** *«Un admin puede hacer X»* = **muerto**. El rol que ya puede hacerlo no es un atacante.
5. **¿Es conocido o es comportamiento documentado?** Changelog, docs, issues, reportes divulgados del programa.
6. **¿Puedes demostrar impacto más allá de «técnicamente posible»?** Aquí **no se mata: se degrada**. Y para IDOR/BOLA/BFLA a High o Critical aplica el **gate de dos cuentas**: dos cuentas propias y ver **datos de B en la respuesta de A**. Sin eso, es Medium como mucho.
7. **¿Está en la lista de abajo?**

## Lista de «esto solo no se reporta»

Nada de esto es un hallazgo **por sí mismo**. Casi todo sí lo es *encadenado* (ver la tabla siguiente).

> [!warning]+ Esta lista es el resumen; la buena está en el vault
> Lo de abajo se mantiene porque es rápido de leer en mitad de un turno, pero es una lista **por clase** y por eso miente por los bordes. La correcta —**por variante**, que es como la publica Bugcrowd— está en `Red Team/Hacking web/30 - Bug Bounty/08 - Qué no reportar - falsos positivos, duplicados y N-A.md`. La diferencia no es cosmética: «SSRF» no es P5, `SSRF → External - DNS Query Only` sí; «IDOR» no es P5, `IDOR → View Non-Sensitive Information` sí.
>
> <mark style="background: #FF5582A6;">Si vas a decirle al pentester que algo no se reporta, abre la nota y comprueba la variante</mark>. Decirle que su clase de bug no vale cuando lo que no vale es su variante es exactamente el ruido que esta skill existe para no generar.

Cabeceras de seguridad ausentes · SPF/DKIM/DMARC · introspección de GraphQL a secas · banner de versión sin CVE explotable · clickjacking sin acción sensible detrás · tabnabbing · CSV injection sin ejecución demostrada · CORS wildcard sin exfiltración con credenciales · CSRF de logout · self-XSS · open redirect solo · SSRF que solo resuelve DNS · host header solo · falta de rate limit en formularios no críticos · sesiones concurrentes · IP interna en un mensaje de error · mixed content · cifrados débiles · cookies sin flags, solas · pre-account-takeover salvo condiciones muy concretas.

## Lo mismo, encadenado, sí vale

| Primitivo | Se encadena con | Techo |
| - | - | - |
| Open redirect | `redirect_uri` de OAuth | **ATO** |
| Subdomain takeover | `redirect_uri` registrada en el IdP | **Critical** |
| SSRF solo-DNS | servicio interno con datos | Medium |
| Self-XSS | login CSRF o `SameSite` permisivo | XSS con víctima real |
| CORS wildcard | endpoint con credenciales y datos | exfiltración |

El vault **sí** cubre el encadenamiento, y es la parada obligatoria cuando algo cae en la lista de arriba: `Red Team/Hacking web/40 - Encadenamiento de exploits/` (`00 - Anatomía de una cadena de explotación`, `01 - Catálogo de cadenas canónicas`, `02 - Del primitivo al impacto demostrable`) y `Red Team/Hacking web/04 - XSS/Avanzado/13 - Escalado de Self-XSS.md`.

## La trampa del orden de capas

> Un `400` de validación **no demuestra** que hayas pasado la autenticación.

Antes de cantar un bypass de auth: repite la misma petición con un cuerpo bien formado (`{}` basta) y mira si aparece el `401`. Si aparece, lo que viste fue el validador de entrada, que corre **antes** que el control de acceso. Es el mismo criterio que la Fase 1 aplica a los errores: *qué capa emite la respuesta* decide qué significa.

## Antes de etiquetar Critical o High

- ¿La cadena completa está validada de punta a punta, no solo cada eslabón por separado?
- ¿La has reproducido **dos veces**, desde cero?
- Para clases sin autenticar, ¿tienes un PoC **no destructivo**?
- ¿El impacto se mide en datos o en acciones reales, no en adjetivos?

Cómo se redacta a partir de aquí: `Red Team/Pentesting/11 - Documentación y reporting/06 - Cómo redactar un hallazgo.md` y `Red Team/Pentesting/11 - Documentación y reporting/02 - Evidencias, capturas y redacción.md`.

## Disciplina de retractación

Un hallazgo que no se reproduce **no se borra en silencio**: pasa al apéndice del estado del engagement con esta plantilla. La razón es dura y práctica: una conclusión caída puede tener otras colgando.

```markdown
### Retractado · <qué se creyó que era> · <fecha>
- Señal original: <qué se vio, literal>
- Evidencia que lo desmiente: <qué lo mata>
- Por qué parecía un bug: <la inferencia que falló>
- Qué más dependía de ello: <decisiones a revisar>
```

Si lo retractado estaba en *Refutado* y resulta que seguía vivo, se dice **en voz alta** en la respuesta: significa que se descartó superficie por un motivo equivocado.
