---
tags:
  - Web/Red-Team
  - Pentesting/Post-Explotacion
  - Server-Side/SSRF
Descripción: "Qué se hace con unas credenciales IAM robadas por SSRF - la llamada que siempre funciona, cómo medir el alcance del rol y qué no tocar en un engagement"
Fecha de actualización: 2026-12-22
Nota previa: "[[05 - Evasión de defensas SSRF]]"
Nota siguiente: "[[07 - Prevención de SSRF]]"
Area: "[[SSRF.base|SSRF]]"
---

Casi todo el material sobre SSRF termina donde empieza lo importante: *"y obtienes las credenciales IAM"*. <mark style="background: #FF5582A6;">Unas credenciales sin alcance medido no son un hallazgo crítico, son una captura de pantalla</mark> — y el triaje te devolverá el reporte pidiendo impacto. Esta nota cubre el tramo que va del token a la severidad demostrada.

# Lo que recoges, y qué es cada cosa

De `/latest/meta-data/iam/security-credentials/<rol>` sale un JSON con tres valores que se montan así:

```shell-session
$ export AWS_ACCESS_KEY_ID="ASIA..."
$ export AWS_SECRET_ACCESS_KEY="..."
$ export AWS_SESSION_TOKEN="..."
```

> [!warning]+ Las tres, o ninguna
> <mark style="background: #ADCCFFA6;">Las credenciales de IMDS son **temporales**</mark>, y eso significa que `AWS_SESSION_TOKEN` es obligatorio: sin él, las otras dos fallan con un error de firma que parece "credenciales inválidas" y hace perder un rato largo. El prefijo del *access key id* lo delata: AWS documenta que las claves temporales de STS *"use this prefix"* — `ASIA` —, mientras que `AKIA` aparece en su tabla simplemente como *"Access key"*. <mark style="background: #FFB8EBA6;">Que `AKIA` equivalga a "permanente" es una inferencia de esa tabla, no texto de AWS</mark>, y la propia página avisa: *"Prefixes may vary based on when they were created."*
>
> Caducan. El JSON trae su `Expiration`: mira esa fecha antes de planificar nada, y vuelve a pedirlas si la SSRF sigue viva.

# La llamada que siempre funciona

Antes de probar nada que pueda fallar por permisos, hay **una** llamada cuyo resultado no depende de permiso alguno:

```shell-session
$ aws sts get-caller-identity
```

La documentación de AWS es inequívoca sobre por qué importa:

> *"No permissions are required to perform this operation."*
>
> *"Permissions are not required because the same information is returned when access is denied."*
>
> — [AWS CLI, `sts get-caller-identity`](https://docs.aws.amazon.com/cli/latest/reference/sts/get-caller-identity.html)

<mark style="background: #8000E1A6;">Ni siquiera un `Deny` explícito sobre `sts:GetCallerIdentity` bloquea la llamada.</mark> Devuelve `UserId`, `Account` y `Arn`, y eso ya es el reporte mínimo viable: demuestra que las credenciales son válidas, de qué cuenta son, y qué identidad asumes — sin tocar un solo recurso del cliente.

Es, por tanto, **la primera y a veces la única llamada que hay que hacer** en un engagement con alcance estrecho.

# Medir el alcance sin tocar nada

El salto de "credenciales válidas" a "esto es crítico" es saber qué puede hacer el rol. Ordenado de menos a más intrusivo:

| Paso | Llamada | Qué cuesta |
| - | - | - |
| 1 | `sts get-caller-identity` | **Nada**: no requiere permisos |
| 2 | `iam get-role --role-name <rol>` · `iam list-attached-role-policies` | Lecturas de IAM; <mark style="background: #FFB8EBA6;">suelen fallar</mark>, porque un rol de instancia rara vez puede leerse a sí mismo |
| 3 | `iam simulate-principal-policy` | La vía limpia para saber qué permite el rol sin ejercerlo — si tienes permiso para simular |
| 4 | Lecturas por servicio (`s3 ls`, `ec2 describe-instances`, `secretsmanager list-secrets`) | Son acciones reales sobre la cuenta: **generan eventos en CloudTrail** |
| 5 | Cualquier escritura | Fuera de alcance salvo autorización explícita |

> [!important]+ El `AccessDenied` también es información
> Un `AccessDenied` de AWS nombra la acción y el ARN del recurso: `User: arn:aws:sts::123…:assumed-role/app-role/i-0abc is not authorized to perform: s3:GetObject on resource: arn:aws:s3:::clientes-prod/…`. <mark style="background: #FFB86CA6;">Eso te da el nombre del bucket y el nombre del rol sin haber leído nada</mark>. En un reporte, una cadena de denegaciones que nombra recursos de producción demuestra el alcance tan bien como una lectura — y es mucho más defendible.

El paso 2 falla casi siempre, y conviene saberlo para no concluir que las credenciales no sirven: un rol de instancia típico tiene permisos sobre S3, SQS o Secrets Manager, y **ninguno sobre IAM**.

# Los otros proveedores

| Proveedor | De dónde sale el token | Con qué se verifica |
| - | - | - |
| **AWS** | `/latest/meta-data/iam/security-credentials/<rol>` | `aws sts get-caller-identity` |
| **GCP** | `/computeMetadata/v1/instance/service-accounts/default/token` (cabecera `Metadata-Flavor: Google`) | Es un *access token* OAuth2: se usa como `Authorization: Bearer`, y su alcance se lee en el endpoint `tokeninfo` de Google |
| **Azure** | Identidad administrada, vía IMDS con `Metadata: true` y la `api-version` obligatoria | El token es un JWT: su `aud` y sus claims dicen contra qué sirve |

<mark style="background: #ADCCFFA6;">La diferencia estructural: AWS te da credenciales de API; GCP y Azure te dan un **token portador**</mark>. Eso cambia la pinta del reporte — un JWT de Azure se puede decodificar y enseñar sus claims sin hacer ni una llamada a la nube, que es la demostración de impacto menos intrusiva que existe.

En GCP hay un matiz de alcance que conviene mirar: el endpoint de token acepta `scopes`, y los scopes efectivos de la service account limitan lo que el token puede hacer aunque el rol IAM permita más.

# Qué pide el triaje

```mermaid
flowchart TD
    A["Credenciales obtenidas"] --> B["sts get-caller-identity<br/>(sin permisos)"]
    B --> C{"¿Alcance autorizado<br/>para enumerar?"}
    C -->|No| D["Reportar con ARN + cuenta<br/>+ la petición SSRF"]
    C -->|Sí| E["Lecturas mínimas<br/>o simulate-principal-policy"]
    E --> F["Reportar con el recurso<br/>concreto alcanzado"]
    D --> G["Pedir permiso para<br/>demostrar más"]
```

El reporte mínimo defendible lleva: **la petición SSRF que lo provoca**, la respuesta del endpoint de metadatos **con las credenciales redactadas**, y la salida de `get-caller-identity` que prueba que son válidas. Con eso ya es crítico; lo demás es escalado opcional.

> [!danger]+ Lo que no se hace
> - **No se listan ni se descargan datos de clientes** aunque el rol lo permita. Alcanzar un bucket se demuestra con el `AccessDenied` o con un `HeadObject`, no bajándose la base de datos. Ver [[01 - Reglas, legalidad y conducta|las reglas]].
> - **Las credenciales se redactan** en el reporte, y se avisa al cliente de que **las rote** — porque han salido del perímetro y han pasado por tu máquina.
> - **Cada llamada deja rastro en CloudTrail** con tu IP de origen y el `userIdentity` del rol asumido. Eso es bueno (el cliente puede auditar lo que hiciste) y obliga a que lo que hagas sea defendible una por una.
> - **No se asumen otros roles** (`sts assume-role`) sin autorización: es movimiento lateral dentro de la cuenta, otra categoría de alcance.
> - **El impacto se determina por etapas, no enumerando a lo bruto.** Pasar de «la credencial es válida» a una severidad defendible con el mínimo de llamadas es un procedimiento con su propio diseño: [[32 - Triaje de radio de impacto de credenciales filtradas]].

## Fuentes

- [AWS CLI — `sts get-caller-identity`](https://docs.aws.amazon.com/cli/latest/reference/sts/get-caller-identity.html) — las dos frases verbatim sobre que no requiere permisos y que devuelve lo mismo aunque el acceso esté denegado
- [Google Cloud — Querying metadata](https://docs.cloud.google.com/compute/docs/metadata/querying-metadata) — la ruta exacta `/computeMetadata/v1/instance/service-accounts/default/token`, el parámetro `scopes` y la obligatoriedad de `Metadata-Flavor: Google`
- [Microsoft — Azure Instance Metadata Service](https://learn.microsoft.com/en-us/azure/virtual-machines/instance-metadata-service) — `Metadata: true` y la `api-version` obligatoria
- Verificado el 2026-12-22. **No verificado contra doc primaria**: los nombres de las tres variables de entorno de la CLI de AWS (ninguna de las páginas consultadas las cubre) y la ruta exacta del token de identidad administrada de Azure, que su página solo enlaza
