---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Enumeracion
Descripción: "Un *trust* enlaza dos dominios para que los usuarios de uno accedan a recursos del otro: tipos, dirección, transitividad y por qué el bosque es el límite de seguridad"
Fecha de actualización: 2026-12-10
Nota previa: "[[55 - Detección y OPSEC de MSSQL y SCCM]]"
Nota siguiente: "[[57 - Ataque a trust hijo a padre]]"
Area: "[[AD Trusts de dominio.base|Trusts de dominio]]"
---

<mark style="background: #ADCCFFA6;">Un *trust* (relación de confianza) enlaza dos dominios para que los usuarios de uno accedan a recursos del otro</mark>. Es lo que convierte "controlo un dominio" en "controlo el bosque" — o, con suerte, el bosque de otra empresa. Entender el tipo y la dirección de cada trust es el paso previo a abusarlo.

# Tipos y propiedades

Un trust se define por dos ejes:

- **Dirección**: unidireccional (A confía en B, no al revés) o bidireccional.
- **Transitividad**: transitivo (la confianza se extiende a los dominios en los que el otro confía) o no transitivo.

| Tipo | Contexto | Transitivo | Dirección |
| --- | --- | --- | --- |
| Parent-child | Dentro de un bosque | Sí | Bidireccional |
| Tree-root | Entre árboles de un bosque | Sí | Bidireccional |
| External | Entre dominios de bosques distintos | No | Uni/bi |
| Forest | Entre dos bosques | Sí | Uni/bi |
| Shortcut | Entre dominios del mismo bosque (acorta rutas de autenticación largas) | Sí | Uni/bi |
| Realm | Con un reino Kerberos no-Windows (MIT KRB5 / Unix) | Configurable | Uni/bi |

# Por qué importan

<mark style="background: #FFB86CA6;">El límite de seguridad real en AD es el bosque, no el dominio</mark>. Dentro de un bosque, todos los dominios confían transitivamente entre sí, así que <mark style="background: #8000E1A6;">comprometer un dominio hijo lleva al dominio raíz</mark> (y por tanto a `Enterprise Admins`) — es [[57 - Ataque a trust hijo a padre]]. Entre bosques, un trust mal filtrado puede dejar escalar de una empresa a otra ([[58 - Abuso de trust cross-forest]]).

# Cómo autentica un trust (y de dónde salen los ataques)

El mecanismo explica de golpe los dos ataques que siguen. Al crear un trust, ambos dominios guardan un **Trusted Domain Object (TDO)** y comparten una **clave de confianza** (*trust key*), derivada de una contraseña común que se rota sola (~30 días). Esa clave es, en la práctica, la contraseña de una cuenta `<DOMINIO_CONFIADO>$`.

Cuando pides un recurso al otro lado del trust, tu KDC no puede emitir el TGS directamente (no conoce la clave del servicio remoto): te entrega un **TGT inter-realm** (*referral ticket*) cifrado con la **trust key**, que presentas al KDC del dominio de confianza; este lo descifra con esa misma clave y emite el TGS final. <mark style="background: #8000E1A6;">El referral ticket es el único punto por el que pasa la autenticación entre dominios</mark> — y por tanto el que se ataca.

De aquí salen las dos ideas a retener:

- <mark style="background: #FF5582A6;">Si vuelcas la **trust key**</mark> (DCSync del TDO, `lsadump::trust` en mimikatz, o `secretsdump` que la muestra como `[domain trust]`), puedes **forjar tickets inter-realm** y entrar en el otro dominio sin credenciales allí — un golden ticket que cruza la frontera.
- El **SID filtering** se aplica justo en este borde inter-realm y decide qué SIDs del PAC sobreviven al cruce. Que esté **desactivado dentro del bosque** (hijo↔padre) es lo que hace trivial el [[57 - Ataque a trust hijo a padre|ataque ExtraSids]]; que esté **activo entre bosques** es lo que obliga a [[58 - Abuso de trust cross-forest]] a usar otras vías.

# Enumeración

```powershell
Get-DomainTrust                 # PowerView
Get-DomainTrustMapping          # mapea toda la red de trusts
Get-ADTrust -Filter *           # módulo AD
```

Desde CMD, `nltest /domain_trusts` y `netdom query trust`. <mark style="background: #FFB8EBA6;">BloodHound los dibuja como aristas entre dominios</mark>, la forma más rápida de ver rutas entre dominios y bosques.

> [!info]+ El bosque manda
> Que el bosque sea el límite de seguridad tiene una consecuencia ofensiva directa: si comprometes cualquier dominio hijo, el dominio raíz está a un ataque de distancia. Por eso, tras dominar un dominio, lo siguiente es siempre mapear los trusts.
