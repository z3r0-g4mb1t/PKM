---
tags:
  - Redes
  - Protocolos
  - Windows
Descripción: "WinRM de 0: WS-Management y PowerShell Remoting, por qué 5985 no es texto plano, los proveedores de auth y el problema del double-hop"
Fecha de actualización: 2026-11-28
Area: "[[Protocolos de red.base|Protocolos de red]]"
---
---

<mark style="background: #ADCCFFA6;">`WinRM` (*Windows Remote Management*) es la implementación de Microsoft del protocolo **WS-Management**</mark>: administración remota de Windows mediante mensajes **SOAP sobre HTTP(S)**. Es el motor que hay debajo de **PowerShell Remoting** (`Enter-PSSession`, `Invoke-Command`) y de muchas herramientas de administración modernas.

# Puertos

- **`TCP 5985`** — WinRM sobre HTTP.
- **`TCP 5986`** — WinRM sobre HTTPS.

Está **habilitado por defecto desde Windows Server 2012**; en Windows cliente (10/11) sigue **desactivado** por defecto.

> [!warning]+ `5985` (HTTP) NO significa texto plano
> Un error típico: pensar que WinRM sobre el puerto HTTP manda credenciales en claro. <mark style="background: #FFB8EBA6;">El contenido va cifrado a nivel de **mensaje** mediante SPNEGO (Negotiate/Kerberos)</mark> aunque el transporte sea HTTP — el `5986` sólo añade TLS **de transporte** encima. La excepción real es la **autenticación `Basic`** (sin Negotiate): ahí sí la credencial viaja en base64 trivial, y por eso Basic sin HTTPS es el *finding*.

# Autenticación y autorización

- Negocia **`Negotiate`** (NTLM/Kerberos), y puede aceptar `Basic`, `CredSSP` o certificado.
- <mark style="background: #FFB8EBA6;">Para obtener shell hace falta ser miembro de `Remote Management Users` o administrador local</mark>. Por eso WinRM es un vector **post-credencial**: primero consigues credenciales (o un hash), luego lo usas para ejecutar.

# El problema del double-hop

Un concepto que confunde a muchos y es puro WinRM. Cuando entras por WinRM con NTLM/Kerberos, tus credenciales autentican en **ese** host (primer salto) pero **no se delegan** a un tercero: si desde la sesión WinRM intentas acceder a **otro** recurso de red (un share, otro host), falla con *access denied* porque el host no tiene credenciales que reenviar. <mark style="background: #8000E1A6;">Eso es el *double-hop problem*</mark>. Soluciones: usar **CredSSP** (`-Authentication CredSSP`, que sí delega — pero deja la credencial en el host), pasar las credenciales explícitas (`-Credential`), o configurar **delegación Kerberos** (unconstrained/constrained). Saberlo evita horas de "¿por qué no puedo acceder al share desde evil-winrm?".

# Relevancia ofensiva

Con credenciales válidas (o un hash, vía Pass-the-Hash), WinRM da una **shell PowerShell completa** en el host remoto — la vía de ejecución preferida en pentest de Windows/AD (la herramienta estrella es `evil-winrm`). La enumeración y explotación se tratan en [[16 - Gestión remota Windows]].

> [!info]+ Fuentes
> - [MS-WSMV] (WS-Management de Microsoft) y la documentación de PowerShell Remoting (`about_Remote_Troubleshooting` cubre el double-hop).
