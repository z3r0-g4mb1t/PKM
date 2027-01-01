---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Enumeracion
Descripción: "Qué es un trust, cómo autentica por el referral ticket, y cómo decodificar trustAttributes para saber si ExtraSids va a funcionar antes de intentarlo"
Fecha de actualización: 2026-12-31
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


# Leer el trust: el decodificador de `trustAttributes`

Saber «qué tipo y qué dirección» no se adivina del nombre: está en el atributo **`trustAttributes`** del TDO, que es una **máscara de bits**. <mark style="background: #FF5582A6;">Decodificarla te dice, antes de intentar nada, si el ataque de la nota siguiente va a funcionar</mark>.

| Bit | Nombre | Qué significa para ti |
| --- | --- | --- |
| `0x00000001` | `NON_TRANSITIVE` | «the trust cannot be used transitively» — la confianza no se propaga |
| `0x00000004` | `QUARANTINED_DOMAIN` | <mark style="background: #FFB86CA6;">SID filtering **activo**</mark>: «the trusted domain is quarantined and is subject to the rules of SID Filtering». ExtraSids no pasa |
| `0x00000008` | `FOREST_TRANSITIVE` | trust entre las raíces de **dos bosques** distintos |
| `0x00000010` | `CROSS_ORGANIZATION` | el otro lado «is not part of the organization» |
| `0x00000020` | `WITHIN_FOREST` | mismo bosque → SID filtering desactivado por defecto → **ExtraSids viable** |
| `0x00000040` | `TREAT_AS_EXTERNAL` | <mark style="background: #FF5582A6;">un admin ha **relajado** un trust de bosque</mark> |
| `0x00000200` | `..._NO_TGT_DELEGATION` | «tickets granted under this trust MUST NOT be trusted for delegation» |
| `0x00000800` | `..._ENABLE_TGT_DELEGATION` | <mark style="background: #8000E1A6;">lo contrario: la delegación **sí** cruza el trust</mark> |
| `0x00000100` | `TRUST_USES_AES_KEYS` | los TGT que cruzan el trust van en AES, no RC4 |

Tres lecturas que cambian el plan:

- **`0x20` (`WITHIN_FOREST`) sin `0x04`** es el caso cómodo: estás dentro del bosque y el SID filtering no está, así que [[57 - Ataque a trust hijo a padre|ExtraSids]] funciona. Es el escenario por defecto de un bosque normal.
- **`0x40` (`TREAT_AS_EXTERNAL`) sobre un trust de bosque es un hallazgo que va al informe tal cual.** Microsoft lo dice sin rodeos: «Cross-forest trusts are more stringently filtered than external trusts. **This attribute relaxes those cross-forest trusts to be equivalent to external trusts**». Alguien debilitó deliberadamente la frontera entre bosques, casi siempre para arreglar una aplicación.
- **`0x800` (`ENABLE_TGT_DELEGATION`)** es el que casi nadie mira: con ese bit, un TGT delegable cruza la frontera del bosque, y por tanto <mark style="background: #FFB86CA6;">la delegación sin restricciones deja de ser un problema de un solo bosque</mark>. Si lo ves, mira quién tiene unconstrained al otro lado ([[35 - Delegación sin restricciones (unconstrained)]]).

Un valor típico se descompone sumando: `trustAttributes = 32` es `WITHIN_FOREST` a secas; `trustAttributes = 8` es un trust de bosque limpio; `trustAttributes = 72` es `FOREST_TRANSITIVE | TREAT_AS_EXTERNAL`, es decir, un trust de bosque al que le han quitado el filtrado fuerte.

```powershell
Get-ADTrust -Filter * | Select-Object Name,Direction,TrustType,
    @{n='Attr';e={'0x{0:X}' -f $_.TrustAttributes}},SIDFilteringQuarantined
Get-DomainTrust | Select-Object SourceName,TargetName,TrustDirection,TrustAttributes
```

```shell-session
$ nxc ldap DC_IP -u user -p pass -M enum_trusts
$ ldapsearch -H ldap://DC_IP -x -D 'user@dom' -W -b 'CN=System,DC=dom,DC=local' \
      '(objectClass=trustedDomain)' trustPartner trustDirection trustType trustAttributes
```

> [!warning]+ La dirección se lee al revés de lo que parece
> `trustDirection` se interpreta **desde el dominio que guarda el TDO**. Un trust *entrante* significa que el otro dominio confía en este, y por tanto que **sus** usuarios pueden entrar aquí; un trust *saliente* es lo contrario. `Get-ADTrust` y PowerView lo muestran ya resuelto (`Inbound`, `Outbound`, `Bidirectional`), y conviene fiarse de esa etiqueta en lugar de interpretar el número a ojo: equivocar la dirección es planificar el ataque hacia el lado que no es.

> [!info]+ Fuentes
> Los nombres, valores hexadecimales y definiciones de `trustAttributes` están citados literalmente de [MS-ADTS — trustAttributes](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-adts/e9a2d23c-c31e-4a6f-88a0-6646fdb51a3c) (consultado 2026-12-31), que es la fuente normativa; el vínculo entre `QUARANTINED_DOMAIN` y el SID filtering y la frase sobre `TREAT_AS_EXTERNAL` son de esa misma página. El mecanismo del PAC al cruzar el borde, en [MS-PAC] § 4.1.2.2.

> [!info]+ El bosque manda
> Que el bosque sea el límite de seguridad tiene una consecuencia ofensiva directa: si comprometes cualquier dominio hijo, el dominio raíz está a un ataque de distancia. Por eso, tras dominar un dominio, lo siguiente es siempre mapear los trusts.
