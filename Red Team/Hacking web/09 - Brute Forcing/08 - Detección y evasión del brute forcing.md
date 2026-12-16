---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Brute-Forcing
  - Tipo/Deteccion
Descripción: "Qué telemetría deja un ataque de fuerza bruta y cómo lo caza el Blue Team con reglas de SIEM, para atacar sabiendo exactamente qué ruido se genera"
Fecha de actualización: 2026-12-10
Nota previa: "[[07 - Defensas anti-fuerza-bruta]]"
Nota siguiente: "[[09 - Arsenal de herramientas para Brute Forcing]]"
Area: "[[Brute Forcing.base|Brute Forcing]]"
---
La fuerza bruta es el ataque más ruidoso del catálogo: por diseño genera volumen, y el volumen es exactamente lo que detecta el Blue Team. Un operador senior ataca sabiendo qué firma deja en cada log, qué regla la dispara y qué palancas reducen —sin eliminar— esa huella. Esta nota es la cara defensiva de las [[07 - Defensas anti-fuerza-bruta|técnicas de evasión]]: entender la detección para operar por debajo de ella.

# La telemetría que deja cada variante

Cada técnica de fuerza bruta tiene una firma distinta en los logs de autenticación:

| Técnica | Firma en los logs |
| - | - |
| Diccionario contra 1 usuario | **Una IP**, **un usuario**, muchos fallos seguidos → el patrón más obvio |
| Password spraying | **Una IP**, **muchos usuarios**, 1–3 fallos cada uno, repartido en el tiempo |
| Credential stuffing | **Muchas IPs**, muchos usuarios, pocos fallos cada una → imita tráfico legítimo |
| Brute force de OTP/2FA | Muchos intentos contra el **mismo** endpoint de verificación en segundos |

<mark style="background: #FF5582A6;">El spraying y el stuffing existen precisamente para difuminar esa firma</mark>: reparten los fallos entre muchas cuentas u orígenes para no cruzar el umbral que dispara la alerta de "N fallos por cuenta".

# Cómo lo caza el Blue Team

Las señales que un SOC correlaciona, de más a menos evidente:

- **Pico de eventos de fallo de login** (`4625` en Windows, `authentication failure` en `auth.log`, `401`/`403` en el access log web).
- **Ratio fallo/éxito anómalo** en un endpoint de autenticación.
- **Una IP contra muchos usuarios** en poco tiempo (firma de spraying).
- **Muchas IPs contra un usuario**, o logins desde ASNs de cloud/hosting (firma de stuffing + rotación con `fireprox`: las IPs de AWS API Gateway son reconocibles).
- <mark style="background: #8000E1A6;">*Impossible travel*</mark>: dos logins de la misma cuenta desde ubicaciones geográficamente incompatibles en minutos.
- **Éxito tras una ráfaga de fallos**: el indicador de que la fuerza bruta **funcionó** — el que convierte una alerta en incidente.

Estas reglas viven como detecciones de SIEM. Un ejemplo en formato Sigma para el clásico diccionario:

```yaml
title: Fuerza bruta a login web (muchos 401 desde una IP)
logsource:
  category: webserver
detection:
  selection:
    cs-method: POST
    cs-uri-stem|endswith: '/login'
    sc-status: 401
  timeframe: 1m
  condition: selection | count() by c-ip > 20
level: high
```

Y la correlación que de verdad importa: <mark style="background: #FFB86CA6;">no "20 fallos", sino "20+ fallos seguidos de un 200/302"</mark> desde la misma IP — eso no es un usuario torpe, es un ataque que acertó.

# Reducir la huella (lado atacante)

El operador senior no se cree invisible; opera por debajo de los umbrales y se parece al tráfico legítimo:

- **Spraying lento**: 1 intento por cuenta cada varias horas mantiene cada cuenta y cada ventana muy por debajo del umbral. Es el ataque más sigiloso que existe contra organizaciones.
- **Jitter, no ráfaga**: `-p 0.1-2` en ffuf, delays aleatorios; un ritmo humano no dispara la detección de anomalías por frecuencia.
- **Rotación de IP consciente del ASN**: `fireprox` rota IP pero todas son de AWS; contra un WAF que reta el tráfico cloud, los proxies residenciales se parecen más a usuarios reales.
- **Credenciales dirigidas, no diccionario masivo**: 10 contraseñas muy probables (de [[02 - Generación de wordlists|OSINT]]) generan 10 líneas de log; `rockyou` entero genera 14 millones.
- **Atacar el endpoint menos vigilado**: el `/api` o el portal legacy suele carecer del logging y las alertas del login principal (lo detecta el [[06 - Fingerprinting del control anti-fuerza-bruta|fingerprint]]).
- **No repetir la credencial válida**: una vez encontrada, usarla una sola vez y desde una IP coherente evita el pico de "éxito tras fallos".

> [!warning]+ Reducir la huella no es borrarla
> <mark style="background: #FF5582A6;">Los eventos de fallo de autenticación se registran siempre</mark>, pase lo que pase en la capa de red: el servidor de identidad cuenta cada intento. Puedes evitar cruzar umbrales y parecerte al ruido de fondo, pero no hacer desaparecer el rastro. En un engagement contra una organización con SOC activo, lo honesto y lo eficaz es el spraying lento y dirigido; la ráfaga agresiva te convierte en incidente antes de encontrar la credencial. En bug bounty, el volumen excesivo te expulsa del programa por abuso.

El instrumental para ejecutar todo esto —spraying cloud, rotación de IP, Turbo Intruder— está en [[09 - Arsenal de herramientas para Brute Forcing]].

> [!info]+ Fuentes
> - [SigmaHQ — reglas de autenticación / brute force](https://github.com/SigmaHQ/sigma/tree/master/rules/web) (lógica de detección)
> - [MITRE ATT&CK — T1110 Brute Force](https://attack.mitre.org/techniques/T1110/) (sub-técnicas: spraying, stuffing, credential guessing)
> - [Microsoft — Event 4625 / Smart Lockout](https://learn.microsoft.com/en-us/entra/identity/authentication/howto-password-smart-lockout) · [OWASP — Credential Stuffing Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Credential_Stuffing_Prevention_Cheat_Sheet.html)
