---
tags:
  - Active-Directory
  - Pentesting/Explotacion
  - ADCS
  - Tipo/Playbook
Descripción: "El procedimiento completo: qué condición de la plantilla o de la CA habilita cada ESC, el orden por fiabilidad, y qué hay que restaurar al terminar"
Fecha de actualización: 2026-12-29
Nota previa: "[[44 - Persistencia por ADCS y detección]]"
Nota siguiente: "[[45 - Acceso privilegiado]]"
Area: "[[AD ADCS.base|AD ADCS]]"
---

AD CS es la vía más fiable a Domain Admin cuando el directorio está bien configurado por lo demás, porque <mark style="background: #ADCCFFA6;">un certificado de autenticación **es** una credencial, y nadie lo trata como tal</mark>. Tres reglas:

1. **Cada ESC es una condición, no un exploit.** La enumeración no busca «vulnerabilidades»: busca qué plantilla permite elegir el sujeto, qué EKU está puesto y quién puede inscribirse. La condición *es* el hallazgo.
2. **Primero las plantillas, después la CA.** Los ESC de plantilla (1-4) son los más comunes y los más limpios. Los de CA (6, 7, 8, 11) tocan configuración del servidor o requieren coerción, y se notan más.
3. <mark style="background: #FF5582A6;">**ESC4 y ESC7 modifican configuración de producción.**</mark> Guarda el estado original **antes** del primer cambio o no hay vuelta atrás.

> [!tip]+ Los 17 ESC en un lienzo clicable
> El mismo árbol, navegable por la condición que observas, con los controles de 2026 que lo frenan y la telemetría de cada paso.
>
> ![[ADCS - árbol de decisión de los 17 ESC.excalidraw|100%]]

# El flujo

```mermaid
flowchart TD
    A["1 · Enumerar<br/>CA · plantillas · inscripción"] --> B{"¿Qué condición<br/>encuentras?"}
    B -->|"el solicitante elige el sujeto"| C["ESC1 — pide el cert<br/>como administrator"]
    B -->|"EKU Any Purpose o sin EKU"| D["ESC2"]
    B -->|"plantilla de agente de inscripción"| E["ESC3 — cert de agente<br/>→ cert en nombre de otro"]
    B -->|"ACL de plantilla escribible"| F["ESC4 — guarda config,<br/>conviértela en ESC1, restaura"]
    B -->|"SAN arbitrario en la CA"| G["ESC6"]
    B -->|"ACL abusable sobre la CA"| H["ESC7 — officer:<br/>aprueba tu propia solicitud"]
    B -->|"inscripción web o RPC expuesta"| I["ESC8 / ESC11 — relay NTLM<br/>+ coerción del DC"]
    B -->|"mapeo débil"| J["ESC9-ESC17"]
    C --> K["2 · Autentica con el .pfx<br/>→ TGT + NT hash"]
    D --> K
    E --> K
    F --> K
    G --> K
    H --> K
    I --> K
    J --> K
    K --> L["3 · Restaurar lo cambiado<br/>y reportar"]
    style B fill:#ffb86c
    style K fill:#ff5582,color:#fff
    style L fill:#8000e1,color:#fff
```

# Señales

| La condición que ves | Es | Qué permite |
| - | - | - |
| La plantilla deja que el **solicitante especifique el sujeto** (SAN) y permite autenticación de cliente | **ESC1** | pedir un certificado *como* cualquier usuario → [[41 - Escalada por plantillas (ESC1-ESC4)\|41]] |
| EKU `Any Purpose`, o **sin** EKU | **ESC2** | el certificado vale para todo, incluida la autenticación |
| Plantilla de **agente de inscripción** inscribible | **ESC3** | pides un cert de agente y luego uno *en nombre* del administrador |
| La **ACL de la plantilla** es escribible por tu principal | **ESC4** | <mark style="background: #FF5582A6;">la reescribes como vulnerable a ESC1</mark>, y luego la restauras |
| ACL abusable sobre objetos de la PKI en AD (objeto CA, contenedor de plantillas) | **ESC5** | control de la infraestructura de certificados |
| El flag `EDITF_ATTRIBUTESUBJECTALTNAME2` en la CA | **ESC6** | SAN arbitrario **a nivel de CA**: cualquier plantilla sirve |
| `ManageCA` o `ManageCertificates` sobre la CA | **ESC7** | te nombras officer, habilitas `SubCA`, y <mark style="background: #FFB86CA6;">apruebas tu propia solicitud denegada</mark> |
| Inscripción **web** (`certsrv`) accesible | **ESC8** | relay NTLM a la CA pidiendo un cert de `DomainController` |
| Interfaz **RPC** de inscripción accesible (`MS-ICPR`, `ICertPassage`) | **ESC11** | lo mismo que ESC8 pero sobre RPC |
| `YubiHSM` mal protegido en la CA | **ESC12** | shell en la propia CA |
| Mapeo implícito débil, *issuance policy*, mapeo explícito | **ESC9 / ESC13 / ESC14 / ESC16** | [[43 - Mapeo débil y ESCs modernos (ESC9-ESC17)\|43]] |
| Inyección de *application policies* | **ESC15** (EKUwu, `CVE-2024-49019`) | <mark style="background: #FFB8EBA6;">está parcheado, pero verifícalo</mark> |
| Plantilla de servidor con SAN libre | **ESC17** (enero 2026) | no es relay ni es propio de WSUS: es una mala plantilla |

> [!danger]+ Sin control, no hay oráculo
> <mark style="background: #FF5582A6;">Guarda la configuración original antes de tocar nada</mark> — vale para ESC4 (la plantilla) y para ESC7 (los roles de la CA). Es el paso 0 literal de ambos procedimientos, y sin él dejas una plantilla vulnerable en producción. Segundo control: desde 2025 el *strong certificate mapping* exige que el certificado lleve **UPN y SID**; si pides uno sin el SID, autentica mal y parece que el ESC no funciona cuando sí.

# 2 · Del certificado a la credencial

El certificado no es el final: se usa para obtener un TGT, y con él el **NT hash** de la cuenta suplantada. Eso es lo que convierte un `.pfx` en acceso persistente e independiente de la contraseña. El procedimiento está en [[41 - Escalada por plantillas (ESC1-ESC4)|41]].

Y por eso ADCS es también **persistencia**: robo de certificados (THEFT), *golden certificate* robando la clave privada de la CA → [[44 - Persistencia por ADCS y detección|44]]. <mark style="background: #8000E1A6;">Un certificado sobrevive al cambio de contraseña</mark>, que es exactamente lo que el cliente hará cuando reciba tu informe.

# 3 · Reporte

La **condición exacta** —qué plantilla, qué flag, qué ACL— con el nombre tal y como sale en la enumeración, el ESC correspondiente, la prueba mínima (un certificado emitido, no un DCSync encadenado) y <mark style="background: #FF5582A6;">la lista de lo que cambiaste y restauraste</mark>. Formato y severidad: `Red Team/Pentesting/11 - Documentación y reporting/06 - Cómo redactar un hallazgo.md`.

> [!warning]+ Lo que queda registrado
> ESC7 deja cambios de configuración de la CA. ESC8 y ESC11 generan una **autenticación de máquina inesperada** por la coerción. Y toda emisión de certificado queda en el log de la CA con el solicitante y la plantilla. Declara esas huellas en el informe: son la base de la detección que vas a recomendar → [[44 - Persistencia por ADCS y detección|44]].

# Criterio de abandono

- Enumeración completa: ninguna plantilla permite elegir el sujeto, los EKU son específicos, las ACL de plantilla y de CA están cerradas, y no hay endpoint de inscripción expuesto → <mark style="background: #FFB8EBA6;">la PKI está bien configurada</mark>. Es un resultado valioso y se reporta con el inventario de plantillas revisadas.
- Encuentras la condición pero no puedes **inscribirte** en esa plantilla → la condición sola no basta. Mira si otro principal sí puede, y si puedes llegar a él por ACLs.
- El certificado se emite pero no autentica → casi siempre es el *strong mapping*: comprueba que lleva UPN **y** SID antes de concluir que el ESC está mitigado.
- La CA solo acepta solicitudes aprobadas manualmente y no tienes `ManageCertificates` → ESC1-ESC3 quedan pendientes de un humano. No es explotable sin ESC7.
- Los endpoints web y RPC de inscripción están desactivados o exigen autenticación con canal protegido → ESC8 y ESC11 cerrados. Control efectivo.
- Tienes un `.pfx` que autentica como Domain Admin → **para**. Demuéstralo con el TGT y pasa a reportar; no encadenes DCSync encima para «asegurarte».

> [!info]+ Notas que sostienen cada paso
> [[39 - Primer de ADCS|39 · las piezas que importan]] · [[40 - Enumeración de ADCS|40 · enumeración con Certipy y Certify]] · [[41 - Escalada por plantillas (ESC1-ESC4)|41 · ESC1-4]] · [[42 - Escalada por la CA y sus endpoints (ESC6, ESC7, ESC8, ESC11)|42 · ESC de CA]] · [[43 - Mapeo débil y ESCs modernos (ESC9-ESC17)|43 · ESC modernos]] · [[44 - Persistencia por ADCS y detección|44 · persistencia y detección]]. La coerción que alimenta ESC8/ESC11: [[22 - Coerción de autenticación|coerción]] · [[23 - NTLM Relay|relay]]. El playbook de área: `Red Team/Active Directory/15 - Playbook/80 - Playbook de un compromiso de AD.md`.
