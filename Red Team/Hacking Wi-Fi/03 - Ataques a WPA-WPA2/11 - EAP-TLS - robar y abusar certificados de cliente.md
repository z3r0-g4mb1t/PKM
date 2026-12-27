---
tags:
  - Wi-Fi/Enterprise
  - Pentesting/Explotacion
Descripción: "Cuando no hay contraseña que robar: extraer el certificado de cliente del host, emitirse uno propio desde ADCS y la fuga de identidad de EAP-TLS sobre TLS 1.2"
Fecha de actualización: 2026-12-16
Nota previa: "[[10 - PEAP relay - autenticarse sin saber la contraseña]]"
Nota siguiente: "[[12 - EAP-MD5 y los métodos heredados]]"
Area: "[[WPA2.base|WPA2]]"
---

EAP-TLS es el método que cierra la discusión: autenticación mutua con certificados, sin contraseña en ningún punto del intercambio. <mark style="background: #ADCCFFA6;">Ni el evil twin, ni el downgrade, ni el relay sirven de nada contra él, porque no hay secreto reutilizable que capturar</mark>. Lo que cambia no es que la red deje de ser atacable: es que el objetivo se mueve del aire al host y a la PKI que emite los certificados.

# Las tres vías contra EAP-TLS

| Vía | Dónde se ejecuta | Qué requiere |
| --- | ---------------- | ------------ |
| **Robar el certificado del cliente** | En un equipo ya comprometido | Ejecución en el host y clave privada exportable |
| **Emitirse un certificado propio** | Contra ADCS | Permiso de solicitud sobre una plantilla con *Client Authentication* |
| **Cosechar identidades** | Desde el aire, pasivo | Que la red use TLS 1.2 o anterior |

La segunda es la que convierte esto en un problema de Active Directory y no de Wi-Fi, y es la que más se pasa por alto.

# Vía 1: extraer el certificado del host

En Windows el certificado vive en el almacén personal, de usuario o de máquina según cómo se haya aprovisionado:

```powershell
# Certificados con clave privada y EKU de autenticación de cliente (1.3.6.1.5.5.7.3.2)
Get-ChildItem Cert:\CurrentUser\My, Cert:\LocalMachine\My |
  Where-Object { $_.HasPrivateKey -and
                 $_.EnhancedKeyUsageList.ObjectId -contains '1.3.6.1.5.5.7.3.2' } |
  Select-Object Subject, Issuer, NotAfter, Thumbprint,
                @{n='Exportable';e={ $_.PrivateKey.CspKeyContainerInfo.Exportable }}
```

La columna que decide todo es **`Exportable`**:

| Estado de la clave | Qué se puede hacer |
| ------------------ | ------------------ |
| **Exportable** | `certutil -exportPFX` o `Export-PfxCertificate` y se lleva el par completo |
| **No exportable (CAPI/CNG en software)** | La marca es una política del proveedor, no una protección criptográfica: `mimikatz` la levanta con `crypto::capi` y `crypto::cng` sobre el proceso `lsass` y entonces la exportación funciona |
| **Respaldada por TPM** | <mark style="background: #FFB8EBA6;">La clave **no sale** del chip</mark>. Pero se puede **usar** desde el host comprometido: el certificado sirve para autenticarse mientras se mantenga el acceso, no después |

```powershell
# Con la clave ya exportable
certutil -exportPFX -p "ClaveTemporal" My <Thumbprint> C:\Windows\Temp\cli.pfx
```

> [!important]+ El TPM cambia el objetivo, no lo elimina
> Contra una flota con certificados en TPM el certificado no es exfiltrable, así que el acceso a la red se pierde al perder el host. La consecuencia operativa es que **conviene usar ese host como punto de entrada a la red inalámbrica desde dentro** —un túnel, un proxy SOCKS— en vez de intentar replicar la autenticación desde el equipo del operador. Y desde el punto de vista del informe, una flota con TPM es un control que funciona y hay que decirlo.

En Linux la ruta es más corta: `wpa_supplicant` apunta a la clave con `private_key=` y, en despliegues hechos con prisa, ese `.pem` acaba con permisos de lectura general en `/etc/wpa_supplicant/` o copiado en un recurso compartido de despliegue. En macOS el par vive en el llavero del sistema y la extracción exige derechos de administrador más la contraseña de desbloqueo.

# Vía 2: emitirse el certificado desde ADCS

Si la red valida el certificado contra la CA del dominio, cualquier certificado emitido por esa CA con el EKU adecuado vale para entrar. No hace falta robar ninguno: basta con que exista **una plantilla que permita solicitar un certificado de autenticación de cliente** y cuyo ACL deje solicitarlo a usuarios normales.

```shell-session
# Buscar plantillas con Client Authentication y permiso de inscripción amplio
$ certipy find -u 'jdorian@corp.local' -p '...' -dc-ip 10.10.10.10 -vulnerable -stdout

# Solicitar un certificado de la plantilla encontrada
$ certipy req -u 'jdorian@corp.local' -p '...' -ca 'CORP-CA' -template 'WiFiUser'
```

<mark style="background: #FF5582A6;">Un ESC1 clásico —plantilla con `ENROLLEE_SUPPLIES_SUBJECT` y EKU de autenticación de cliente— da acceso Wi-Fi a cualquier usuario del dominio, suplantando a quien se quiera</mark>. El catálogo completo de escaladas está en [[41 - Escalada por plantillas (ESC1-ESC4)]] y [[43 - Mapeo débil y ESCs modernos (ESC9-ESC17)]]; lo que aporta esta nota es el enlace: la red inalámbrica es **un consumidor más** de la PKI del dominio, y hereda todos sus fallos.

El recíproco también vale, y es el que convierte un hallazgo Wi-Fi en un hallazgo crítico: si el certificado robado del host tiene además EKU de *Smart Card Logon* o de *Client Authentication* aceptada por `PKINIT`, <mark style="background: #FFB86CA6;">ese mismo fichero autentica contra Kerberos</mark>, no sólo contra el Wi-Fi. Un `.pfx` sacado de un portátil puede ser, literalmente, la cuenta de dominio:

```shell-session
$ certipy auth -pfx cli.pfx -dc-ip 10.10.10.10     # TGT + hash NT por UnPAC-the-hash
```

# Vía 3: la fuga de identidad de EAP-TLS sobre TLS 1.2

Esta es la que casi nadie documenta. En **TLS 1.2 el mensaje `Certificate` del cliente viaja antes del `ChangeCipherSpec`**, es decir, **en claro**. Un AP falso —o incluso una captura pasiva— obtiene el certificado completo del cliente: su `Subject`, su UPN en el `subjectAltName`, la plantilla que lo emitió, la CA emisora y las fechas de validez.

RFC 9190 lo confirma por contraste al describir qué mejora TLS 1.3: *"EAP-TLS with TLS 1.3 further improves security and privacy by always providing forward secrecy, **never disclosing the peer identity**, and by mandating use of revocation checking"*. Si TLS 1.3 deja de revelar la identidad del par, es porque las versiones anteriores la revelaban.

```shell-session
# Certificados de CLIENTE vistos en la captura (handshake type 11 en sentido cliente→servidor)
$ tshark -r ent.pcapng -Y 'tls.handshake.type == 11' \
    -T fields -e wlan.sa -e x509sat.uTF8String -e x509ce.dNSName | sort -u
```

Lo que eso entrega sin atacar nada:

| Dato | Valor para el engagement |
| ---- | ------------------------ |
| **UPN del `subjectAltName`** | Inventario de cuentas de dominio, igual que la fuga de identidad externa de PEAP pero **imposible de mitigar con `anonymous_identity`** |
| **Nombre de la plantilla** | Punto de partida directo para la enumeración de ADCS |
| **CA emisora y cadena** | Mapa de la PKI interna antes de pisar la red |
| **Fechas de validez** | Certificados caducados o de validez excesiva (5-10 años) son hallazgos propios |

> [!warning]+ La mitigación existe pero casi nadie la tiene
> EAP-TLS 1.3 (RFC 9190, febrero de 2022) cifra el certificado del cliente. Está soportado en `hostapd`/`wpa_supplicant` modernos, pero **requiere que servidor y cliente lo negocien**, y buena parte del parque de NPS y de suplicantes empresariales sigue en TLS 1.2. Comprobarlo es una línea de `tshark` (`tls.handshake.version`) y es una recomendación concreta y barata para el informe.

# Lo que de verdad se reporta

Una red con EAP-TLS bien desplegado es, en materia inalámbrica, un control que funciona. El informe debe decirlo, y luego acotar:

1. **La superficie se ha movido al endpoint y a la PKI.** El riesgo residual es el robo de certificado en un host comprometido y la emisión indebida desde ADCS — no el Wi-Fi.
2. **Claves exportables son el hallazgo concreto.** Recomendación: emisión con clave no exportable y, donde el hardware lo permita, respaldo en TPM.
3. **Revocación efectiva.** De poco sirve el robo detectado si la CRL no se publica o el RADIUS no la comprueba. RFC 9190 convierte la comprobación de revocación en obligatoria para TLS 1.3; en TLS 1.2 hay que verificar que el RADIUS la tiene activada.
4. **TLS 1.3 para cerrar la fuga de identidad.**

> [!info]+ Fuentes de esta nota
> Cifrado del certificado del par y comprobación obligatoria de revocación: [RFC 9190 · EAP-TLS 1.3](https://www.rfc-editor.org/rfc/rfc9190), febrero de 2022, que actualiza el [RFC 5216](https://www.rfc-editor.org/rfc/rfc5216). EKU de autenticación de cliente (`1.3.6.1.5.5.7.3.2`): [RFC 5280](https://www.rfc-editor.org/rfc/rfc5280) §4.2.1.12. Abuso de plantillas y `UnPAC-the-hash`: notas del área ADCS de este vault y la documentación de [Certipy](https://github.com/ly4k/Certipy). Nombres de campo del filtro: [Display Filter Reference · TLS](https://www.wireshark.org/docs/dfref/t/tls.html).
