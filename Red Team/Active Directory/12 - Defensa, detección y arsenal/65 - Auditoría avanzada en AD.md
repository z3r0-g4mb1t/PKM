---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Enumeracion
  - Tipo/Defensa
Descripción: "Auditar la postura de AD sirve a los dos bandos: al defensor para medir su exposición, y al pentester para obtener en minutos un mapa de misconfiguraciones del dominio"
Fecha de actualización: 2026-12-10
Nota previa: "[[64b - El bloqueo de NTLM y su retirada]]"
Nota siguiente: "[[66 - Detección y evasión en AD]]"
Area: "[[AD Defensa y arsenal.base|Defensa y arsenal]]"
---

Auditar la postura de AD sirve a los dos bandos: al defensor para medir su exposición, y al pentester para <mark style="background: #ADCCFFA6;">obtener en minutos un mapa de misconfiguraciones del dominio</mark>. Estas herramientas complementan a BloodHound.

# PingCastle

El escáner de postura de AD de referencia. Puntúa el dominio, detecta misconfiguraciones y las mapea a un modelo de madurez:

```shell-session
$ PingCastle.exe --healthcheck
```

<mark style="background: #FFB86CA6;">En 5 minutos te da un informe con las rutas de riesgo del dominio</mark> — de lo primero que conviene correr. (HTB lo etiqueta como "fin de soporte 2023", pero **Netwrix adquirió PingCastle en agosto 2024** — el repo se movió a `github.com/netwrix/pingcastle`, la edición community sigue gratis y el proyecto está muy activo en 2026.)

# AD Explorer (Sysinternals)

Permite navegar AD y, sobre todo, <mark style="background: #FFB8EBA6;">crear *snapshots* para analizar offline y comparar en el tiempo</mark> — útil para detectar cambios (persistencia, nuevas ACLs) entre dos momentos.

# Group3r y ADRecon

- `Group3r`: audita GPOs buscando misconfiguraciones y credenciales (<mark style="background: #FF5582A6;">el terreno de las GPP y los scripts de [[50 - Configuraciones erróneas varias]]</mark>).
- `ADRecon`: genera un informe Excel exhaustivo del dominio (usuarios, grupos, trusts, políticas) — foto completa de un vistazo.

# Auditoría específica: ADCS y delegación

Los escáneres generales (PingCastle, Purple Knight) tocan ADCS y delegación por encima; para esos dos frentes —los de mayor impacto del área— hay herramientas dedicadas que no conviene saltarse:

- <mark style="background: #ADCCFFA6;">**`Locksmith`** (Jake Hildreth / Trimarc) audita AD CS y detecta toda la familia `ESC1`-`ESC16`</mark> más misconfiguraciones de la CA (auditoría desactivada, `SchemaV1`, extensión CDP), y **genera los scripts de remediación**. Es el contrapunto defensivo de [[40 - Enumeración de ADCS|Certipy]]: lo que el atacante enumera, Locksmith lo cierra. Por defecto es solo-lectura; `Locksmith2` es la reescritura como módulo.

```powershell
Install-Module -Name Locksmith -Scope CurrentUser
Invoke-Locksmith              # por defecto: solo informe (modo 0); -Mode 4 genera los fixes
```

- <mark style="background: #FFB86CA6;">**`ADeleg`** (Matthieu Buffet) inventaría **todas las delegaciones** del bosque y marca las peligrosas</mark>: objetos *owned* por usuarios, ACE para usuarios, ACLs no canónicas, herencia desactivada, ACLs por defecto del esquema modificadas y *trustees* borrados. Cubre el punto ciego de PingCastle —el detalle fino de ACLs/delegación que alimenta [[31 - Enumeración de ACLs|BloodHound]]— y documenta el modelo de delegación en JSON. (En reescritura a C# a fecha de 2026.)

Ambas sirven a los dos bandos: el defensor remedia, el pentester saca en minutos el mapa de ESCs y delegaciones abusables sin disparar aún la recolección ruidosa de BloodHound.

> [!info]+ También del lado azul
> `Purple Knight` (Semperis) y el propio BloodHound se usan en modo defensivo para cazar rutas de ataque antes que el atacante. Si el cliente ya corre estas herramientas, tus técnicas ruidosas se detectarán antes — razón de más para el sigilo de [[66 - Detección y evasión en AD]].

> [!info]+ Fuentes
> [jakehildreth/Locksmith](https://github.com/jakehildreth/Locksmith) y [Locksmith2](https://github.com/jakehildreth/Locksmith2); [mtth-bfft/adeleg](https://github.com/mtth-bfft/adeleg). PingCastle: [netwrix/pingcastle](https://github.com/netwrix/pingcastle).
