<#
  New-Excalidraw.ps1 - genera un .excalidraw.md para el plugin Excalidraw de Obsidian
  a partir de una spec compacta en JSON.

  Uso:
    powershell -File New-Excalidraw.ps1 -Spec <spec.json> -Out "<ruta>/<Nombre>.excalidraw.md"

  Spec:
  {
    "frames": [ {"id","name","x","y","w","h"} ],
    "nodes":  [ {"id","text","x","y","w","h","kind","shape","link","font","size","align"} ],
    "arrows": [ {"from","to","label","fromSide","toSide","kind","dashed"} ],
    "labels": [ {"id","text","x","y","w","kind","font","size","align","link"} ]
  }

  kind  -> main | decision | branch | output | trap | cross | neutral
  shape -> rectangle (def) | diamond | ellipse
  side  -> top | bottom | left | right   (opcional: si falta, se elige solo)
  font  -> hand | sans | code

  RUTEO: router ortogonal con deteccion de colisiones. Genera candidatos (recta, L,
  Z por carriles reales entre cajas, rodeos) y puntua: cruzar una caja penaliza
  fuerte, igual que salir/entrar en direccion contraria al lado pedido o dejar la
  etiqueta encima de una caja. Sin bindings a proposito: Excalidraw recalcula el
  extremo hacia el centro del nodo y eso rompe las rutas en L.
#>

param(
  [Parameter(Mandatory=$true)][string]$Spec,
  [Parameter(Mandatory=$true)][string]$Out
)

$ErrorActionPreference = 'Stop'

$PAL = @{
  main     = @{ s = '#1971c2'; b = '#a5d8ff' }
  decision = @{ s = '#f08c00'; b = '#ffec99' }
  branch   = @{ s = '#2f9e44'; b = '#b2f2bb' }
  output   = @{ s = '#9c36b5'; b = '#eebefa' }
  trap     = @{ s = '#e03131'; b = '#ffc9c9' }
  cross    = @{ s = '#0c8599'; b = '#99e9f2' }
  neutral  = @{ s = '#1e1e1e'; b = 'transparent' }
}
$FONT = @{ hand = 5; sans = 6; code = 7 }

$script:rng = New-Object System.Random 20261231
function New-Seed { return $script:rng.Next(1, 2147483647) }
$script:stamp = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()

$script:idxN = 0
$ALPHA = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz'
function New-Index {
  $n = $script:idxN; $script:idxN++
  $hi = [Math]::Floor($n / 62); $lo = $n % 62
  return ('a' * ($hi + 1)) + $ALPHA[$lo]
}
function Get-Pal([string]$kind) {
  if (-not $kind) { $kind = 'neutral' }
  if ($PAL.ContainsKey($kind)) { return $PAL[$kind] }
  return $PAL['neutral']
}

$sp = Get-Content -LiteralPath $Spec -Raw -Encoding utf8 | ConvertFrom-Json

$elements = New-Object System.Collections.ArrayList
$box      = @{}
$linkLines = New-Object System.Collections.ArrayList
$boundOf  = @{}
function Add-Bound([string]$owner, $entry) {
  if (-not $boundOf.ContainsKey($owner)) { $boundOf[$owner] = New-Object System.Collections.ArrayList }
  [void]$boundOf[$owner].Add($entry)
}

# ---------------- frames ----------------
foreach ($f in $sp.frames) {
  [void]$elements.Add([ordered]@{
    id = $f.id; type = 'frame'
    x = [double]$f.x; y = [double]$f.y; width = [double]$f.w; height = [double]$f.h
    angle = 0; strokeColor = '#bbb'; backgroundColor = 'transparent'; fillStyle = 'solid'
    strokeWidth = 2; strokeStyle = 'solid'; roughness = 0; opacity = 100
    groupIds = @(); frameId = $null; index = (New-Index); roundness = $null
    seed = (New-Seed); version = 1; versionNonce = (New-Seed); isDeleted = $false
    boundElements = $null; updated = $script:stamp; link = $null; locked = $false
    name = $f.name
  })
}
function Get-FrameFor([double]$x, [double]$y, [double]$w, [double]$h) {
  foreach ($fr in $sp.frames) {
    if ($x -ge $fr.x -and $y -ge $fr.y -and ($x + $w) -le ($fr.x + $fr.w) -and ($y + $h) -le ($fr.y + $fr.h)) { return $fr.id }
  }
  return $null
}

# ---------------- nodos ----------------
foreach ($n in $sp.nodes) {
  $p = Get-Pal $n.kind
  $shape = if ($n.shape) { $n.shape } else { 'rectangle' }
  $w = [double]$n.w; $h = [double]$n.h
  $txtId = "$($n.id)_t"
  $fid = Get-FrameFor ([double]$n.x) ([double]$n.y) $w $h

  [void]$elements.Add([ordered]@{
    id = $n.id; type = $shape
    x = [double]$n.x; y = [double]$n.y; width = $w; height = $h
    angle = 0; strokeColor = $p.s; backgroundColor = $p.b; fillStyle = 'solid'
    strokeWidth = 2; strokeStyle = 'solid'; roughness = 1; opacity = 100
    groupIds = @(); frameId = $fid; index = (New-Index)
    roundness = $(if ($shape -eq 'rectangle') { @{ type = 3 } } else { $null })
    seed = (New-Seed); version = 1; versionNonce = (New-Seed); isDeleted = $false
    boundElements = @(); updated = $script:stamp
    link = $(if ($n.link) { $n.link } else { $null }); locked = $false
  })
  Add-Bound $n.id @{ type = 'text'; id = $txtId }
  $box[$n.id] = @{ x = [double]$n.x; y = [double]$n.y; w = $w; h = $h }

  $fam = if ($n.font) { $FONT[$n.font] } else { $FONT['sans'] }
  if (-not $fam) { $fam = 6 }
  $fs = if ($n.size) { [double]$n.size } else { 16 }
  $txt = [string]$n.text
  [void]$elements.Add([ordered]@{
    id = $txtId; type = 'text'
    x = ([double]$n.x + 5); y = ([double]$n.y + 5); width = ($w - 10); height = ($h - 10)
    angle = 0; strokeColor = $p.s; backgroundColor = 'transparent'; fillStyle = 'solid'
    strokeWidth = 2; strokeStyle = 'solid'; roughness = 1; opacity = 100
    groupIds = @(); frameId = $fid; index = (New-Index); roundness = $null
    seed = (New-Seed); version = 1; versionNonce = (New-Seed); isDeleted = $false
    boundElements = $null; updated = $script:stamp; link = $null; locked = $false
    fontSize = $fs; fontFamily = $fam
    text = $txt
    textAlign = $(if ($n.align) { $n.align } else { 'center' }); verticalAlign = 'middle'
    containerId = $n.id; originalText = $txt; autoResize = $false; lineHeight = 1.25
  })
  if ($n.link) { [void]$linkLines.Add("$($n.id): $($n.link)") }
}

# ---------------- etiquetas sueltas ----------------
foreach ($l in $sp.labels) {
  $p = Get-Pal $l.kind
  $fam = if ($l.font) { $FONT[$l.font] } else { $FONT['hand'] }
  if (-not $fam) { $fam = 5 }
  $fs = if ($l.size) { [double]$l.size } else { 28 }
  $w = if ($l.w) { [double]$l.w } else { 400 }
  $txt = [string]$l.text
  $lines = ($txt -split "`n").Count
  $hh = $fs * 1.25 * $lines
  [void]$elements.Add([ordered]@{
    id = $l.id; type = 'text'
    x = [double]$l.x; y = [double]$l.y; width = $w; height = $hh
    angle = 0; strokeColor = $p.s; backgroundColor = 'transparent'; fillStyle = 'solid'
    strokeWidth = 2; strokeStyle = 'solid'; roughness = 1; opacity = 100
    groupIds = @(); frameId = (Get-FrameFor ([double]$l.x) ([double]$l.y) $w $hh); index = (New-Index); roundness = $null
    seed = (New-Seed); version = 1; versionNonce = (New-Seed); isDeleted = $false
    boundElements = $null; updated = $script:stamp
    link = $(if ($l.link) { $l.link } else { $null }); locked = $false
    fontSize = $fs; fontFamily = $fam
    text = $txt; textAlign = $(if ($l.align) { $l.align } else { 'left' }); verticalAlign = 'top'
    containerId = $null; originalText = $txt; autoResize = $true; lineHeight = 1.25
  })
  if ($l.link) { [void]$linkLines.Add("$($l.id): $($l.link)") }
}

# ================= ROUTER ORTOGONAL =================

$GAP   = 8      # separacion entre la caja y el extremo de la flecha
$CLEAR = 10     # holgura minima que se exige alrededor de una caja al cruzar

# obstaculos = todas las cajas
$OBST = @()
foreach ($k in $box.Keys) { $b = $box[$k]; $OBST += @{ id = $k; x = $b.x; y = $b.y; w = $b.w; h = $b.h } }

# carriles libres: centros de los huecos reales entre bandas ocupadas
function Get-Lanes([string]$axis) {
  $iv = @()
  foreach ($o in $OBST) {
    if ($axis -eq 'x') { $iv += ,@([double]$o.x, [double]($o.x + $o.w)) }
    else               { $iv += ,@([double]$o.y, [double]($o.y + $o.h)) }
  }
  $iv = $iv | Sort-Object { $_[0] }
  $lanes = @(); $curEnd = $null; $curStart = $null
  foreach ($i in $iv) {
    if ($null -eq $curEnd) { $curStart = $i[0]; $curEnd = $i[1]; continue }
    if ($i[0] -le ($curEnd + 2*$CLEAR)) { if ($i[1] -gt $curEnd) { $curEnd = $i[1] } }
    else { $lanes += (($curEnd + $i[0]) / 2.0); $curStart = $i[0]; $curEnd = $i[1] }
  }
  $minv = ($iv | ForEach-Object { $_[0] } | Measure-Object -Minimum).Minimum
  $maxv = ($iv | ForEach-Object { $_[1] } | Measure-Object -Maximum).Maximum
  $lanes += ($minv - 45); $lanes += ($maxv + 45)
  return ,($lanes | Sort-Object -Unique)
}
$LANEX = Get-Lanes 'x'
$LANEY = Get-Lanes 'y'

function Get-Anchor($b, [string]$side) {
  switch ($side) {
    'top'    { return ,@(($b.x + $b.w/2), ($b.y - $GAP)) }
    'bottom' { return ,@(($b.x + $b.w/2), ($b.y + $b.h + $GAP)) }
    'left'   { return ,@(($b.x - $GAP), ($b.y + $b.h/2)) }
    'right'  { return ,@((($b.x + $b.w) + $GAP), ($b.y + $b.h/2)) }
  }
  return ,@(($b.x + $b.w/2), ($b.y + $b.h/2))
}
function Test-SegHits([double]$x1,[double]$y1,[double]$x2,[double]$y2,$r) {
  $sx1 = [Math]::Min($x1,$x2); $sx2 = [Math]::Max($x1,$x2)
  $sy1 = [Math]::Min($y1,$y2); $sy2 = [Math]::Max($y1,$y2)
  $rx1 = $r.x - $CLEAR; $rx2 = $r.x + $r.w + $CLEAR
  $ry1 = $r.y - $CLEAR; $ry2 = $r.y + $r.h + $CLEAR
  return -not ($sx2 -lt $rx1 -or $sx1 -gt $rx2 -or $sy2 -lt $ry1 -or $sy1 -gt $ry2)
}
function Test-PointInBoxes([double]$px,[double]$py,$skip) {
  foreach ($o in $OBST) {
    if ($skip -contains $o.id) { continue }
    if ($px -ge $o.x -and $px -le ($o.x+$o.w) -and $py -ge $o.y -and $py -le ($o.y+$o.h)) { return $true }
  }
  return $false
}
function Get-Dir([double]$x1,[double]$y1,[double]$x2,[double]$y2) {
  if ([Math]::Abs($x2-$x1) -ge [Math]::Abs($y2-$y1)) { if ($x2 -ge $x1) { return 'right' } else { return 'left' } }
  if ($y2 -ge $y1) { return 'bottom' } else { return 'top' }
}

# puntua una ruta (lista de puntos absolutos). Menor = mejor.
function Measure-Route($pts, $skip, [string]$fs, [string]$ts, [string]$labelText) {
  $cross = 0; $len = 0.0
  for ($i = 0; $i -lt $pts.Count - 1; $i++) {
    $x1=$pts[$i][0]; $y1=$pts[$i][1]; $x2=$pts[$i+1][0]; $y2=$pts[$i+1][1]
    $len += [Math]::Abs($x2-$x1) + [Math]::Abs($y2-$y1)
    foreach ($o in $OBST) {
      if ($skip -contains $o.id) { continue }
      if (Test-SegHits $x1 $y1 $x2 $y2 $o) { $cross++ }
    }
  }
  # salir/entrar en la direccion pedida
  $bad = 0
  $d0 = Get-Dir $pts[0][0] $pts[0][1] $pts[1][0] $pts[1][1]
  if ($d0 -ne $fs) { $bad++ }
  $n = $pts.Count
  $dn = Get-Dir $pts[$n-2][0] $pts[$n-2][1] $pts[$n-1][0] $pts[$n-1][1]
  $want = switch ($ts) { 'top' {'bottom'} 'bottom' {'top'} 'left' {'right'} 'right' {'left'} default {$dn} }
  if ($dn -ne $want) { $bad++ }
  # etiqueta: Excalidraw la pone en el punto medio del recorrido
  $labelPenalty = 0
  if ($labelText) {
    $half = $len / 2.0; $acc = 0.0; $mx = $pts[0][0]; $my = $pts[0][1]
    for ($i = 0; $i -lt $pts.Count - 1; $i++) {
      $segLen = [Math]::Abs($pts[$i+1][0]-$pts[$i][0]) + [Math]::Abs($pts[$i+1][1]-$pts[$i][1])
      if (($acc + $segLen) -ge $half) {
        $t = if ($segLen -gt 0) { ($half - $acc) / $segLen } else { 0 }
        $mx = $pts[$i][0] + ($pts[$i+1][0]-$pts[$i][0]) * $t
        $my = $pts[$i][1] + ($pts[$i+1][1]-$pts[$i][1]) * $t
        break
      }
      $acc += $segLen
    }
    # la etiqueta ocupa ancho: hay que probar sus DOS extremos, no solo el centro
    $halfW = ($labelText.Length * 16 * 0.55) / 2.0
    foreach ($px in @(($mx - $halfW), $mx, ($mx + $halfW))) {
      # SIN skip: la etiqueta no puede pisar ni siquiera las cajas que une
      if (Test-PointInBoxes $px $my @()) { $labelPenalty = 1; break }
    }
  }
  return ($cross * 100000) + ($bad * 40000) + ($labelPenalty * 20000) + (($pts.Count - 2) * 300) + ($len * 0.1)
}

function Get-BestRoute($bf, $bt, [string]$fs, [string]$ts, $skip, [string]$labelText) {
  $S = Get-Anchor $bf $fs
  $E = Get-Anchor $bt $ts
  $sx=$S[0]; $sy=$S[1]; $ex=$E[0]; $ey=$E[1]
  $cands = New-Object System.Collections.ArrayList

  $horiz = ($fs -eq 'left' -or $fs -eq 'right') -and ($ts -eq 'left' -or $ts -eq 'right')
  $vert  = ($fs -eq 'top'  -or $fs -eq 'bottom') -and ($ts -eq 'top' -or $ts -eq 'bottom')
  # Snap: si los centros casi coinciden, recta pura. Evita el ganchito que la
  # curvatura hace sobre un tramo inicial de 20 px.
  if ($horiz -and [Math]::Abs($sy-$ey) -le 30) { [void]$cands.Add(@(,@($sx,$sy)) + @(,@($ex,$sy))) }
  if ($vert  -and [Math]::Abs($sx-$ex) -le 30) { [void]$cands.Add(@(,@($sx,$sy)) + @(,@($sx,$ey))) }
  if ([Math]::Abs($sx-$ex) -lt 2 -or [Math]::Abs($sy-$ey) -lt 2) {
    [void]$cands.Add(@(,@($sx,$sy)) + @(,@($ex,$ey)))
  }
  # L en dos tramos
  [void]$cands.Add(@(,@($sx,$sy)) + @(,@($ex,$sy)) + @(,@($ex,$ey)))
  [void]$cands.Add(@(,@($sx,$sy)) + @(,@($sx,$ey)) + @(,@($ex,$ey)))
  # Z por carril vertical
  foreach ($lx in (@($LANEX) + @((($sx+$ex)/2.0)))) {
    [void]$cands.Add(@(,@($sx,$sy)) + @(,@($lx,$sy)) + @(,@($lx,$ey)) + @(,@($ex,$ey)))
  }
  # Z por carril horizontal
  foreach ($ly in (@($LANEY) + @((($sy+$ey)/2.0)))) {
    [void]$cands.Add(@(,@($sx,$sy)) + @(,@($sx,$ly)) + @(,@($ex,$ly)) + @(,@($ex,$ey)))
  }
  # rodeos de 4 tramos: sale por un carril y entra por otro
  foreach ($ly in $LANEY) {
    foreach ($lx in $LANEX) {
      [void]$cands.Add(@(,@($sx,$sy)) + @(,@($sx,$ly)) + @(,@($lx,$ly)) + @(,@($lx,$ey)) + @(,@($ex,$ey)))
    }
  }

  $best = $null; $bestScore = [double]::MaxValue
  foreach ($c in $cands) {
    # quitar puntos repetidos
    $clean = New-Object System.Collections.ArrayList
    foreach ($p in $c) {
      if ($clean.Count -eq 0) { [void]$clean.Add($p); continue }
      $last = $clean[$clean.Count-1]
      if ([Math]::Abs($last[0]-$p[0]) -gt 0.5 -or [Math]::Abs($last[1]-$p[1]) -gt 0.5) { [void]$clean.Add($p) }
    }
    if ($clean.Count -lt 2) { continue }
    $s = Measure-Route $clean $skip $fs $ts $labelText
    if ($s -lt $bestScore) { $bestScore = $s; $best = $clean }
  }
  return @{ pts = $best; score = $bestScore }
}

# ---------------- flechas ----------------
$script:ptsMap = @{}
$script:warn   = New-Object System.Collections.ArrayList
$ai = 0
foreach ($a in $sp.arrows) {
  $ai++
  $arrId = if ($a.id) { $a.id } else { "ar$ai" }
  if (-not $box.ContainsKey($a.from)) { throw "arrow ${arrId}: nodo origen '$($a.from)' no existe" }
  if (-not $box.ContainsKey($a.to))   { throw "arrow ${arrId}: nodo destino '$($a.to)' no existe" }
  $bf = $box[$a.from]; $bt = $box[$a.to]
  $skip = @($a.from, $a.to)
  $labelText = [string]$a.label

  # lados candidatos: los pedidos, o todas las combinaciones sensatas
  $fsList = if ($a.fromSide) { ,$a.fromSide } else { @('right','left','bottom','top') }
  $tsList = if ($a.toSide)   { ,$a.toSide   } else { @('left','right','top','bottom') }

  $best = $null; $bestScore = [double]::MaxValue; $bfs = $null; $bts = $null
  foreach ($fs2 in $fsList) {
    foreach ($ts2 in $tsList) {
      $r = Get-BestRoute $bf $bt $fs2 $ts2 $skip $labelText
      if ($r.pts -and $r.score -lt $bestScore) { $bestScore = $r.score; $best = $r.pts; $bfs = $fs2; $bts = $ts2 }
    }
  }
  if (-not $best) { throw "arrow ${arrId}: sin ruta" }
  if ($bestScore -ge 100000) { [void]$script:warn.Add("$arrId ($($a.from) -> $($a.to)) cruza una caja") }
  elseif ($bestScore -ge 20000) { [void]$script:warn.Add("$arrId ($($a.from) -> $($a.to)) etiqueta sobre una caja") }

  $ox = $best[0][0]; $oy = $best[0][1]
  $rel = @(); foreach ($p in $best) { $rel += ,@(($p[0]-$ox), ($p[1]-$oy)) }
  $xs = $rel | ForEach-Object { $_[0] }; $ys = $rel | ForEach-Object { $_[1] }
  $wA = ([double]($xs | Measure-Object -Maximum).Maximum) - ([double]($xs | Measure-Object -Minimum).Minimum)
  $hA = ([double]($ys | Measure-Object -Maximum).Maximum) - ([double]($ys | Measure-Object -Minimum).Minimum)

  $p = Get-Pal $(if ($a.kind) { $a.kind } else { 'neutral' })
  [void]$elements.Add([ordered]@{
    id = $arrId; type = 'arrow'
    x = [double]$ox; y = [double]$oy; width = $wA; height = $hA
    angle = 0; strokeColor = $p.s; backgroundColor = 'transparent'; fillStyle = 'solid'
    strokeWidth = 2; strokeStyle = $(if ($a.dashed) { 'dashed' } else { 'solid' })
    roughness = 1; opacity = 100
    groupIds = @(); frameId = $null; index = (New-Index); roundness = @{ type = 2 }
    seed = (New-Seed); version = 1; versionNonce = (New-Seed); isDeleted = $false
    boundElements = @(); updated = $script:stamp; link = $null; locked = $false
    points = "@@PTS_${arrId}@@"
    lastCommittedPoint = $null
    startBinding = $null; endBinding = $null
    startArrowhead = $null; endArrowhead = 'arrow'; elbowed = $false
  })
  $script:ptsMap["@@PTS_${arrId}@@"] = '[' + (($rel | ForEach-Object {
      '[' + ([double]$_[0]).ToString([System.Globalization.CultureInfo]::InvariantCulture) + ',' +
            ([double]$_[1]).ToString([System.Globalization.CultureInfo]::InvariantCulture) + ']'
    }) -join ',') + ']'

  if ($a.label) {
    $lid = "$($arrId)_t"
    $ltxt = [string]$a.label
    [void]$elements.Add([ordered]@{
      id = $lid; type = 'text'
      x = $ox; y = $oy; width = 80; height = 20
      angle = 0; strokeColor = $p.s; backgroundColor = 'transparent'; fillStyle = 'solid'
      strokeWidth = 2; strokeStyle = 'solid'; roughness = 1; opacity = 100
      groupIds = @(); frameId = $null; index = (New-Index); roundness = $null
      seed = (New-Seed); version = 1; versionNonce = (New-Seed); isDeleted = $false
      boundElements = $null; updated = $script:stamp; link = $null; locked = $false
      fontSize = 14; fontFamily = 6
      text = $ltxt; textAlign = 'center'; verticalAlign = 'middle'
      containerId = $arrId; originalText = $ltxt; autoResize = $true; lineHeight = 1.25
    })
    Add-Bound $arrId @{ type = 'text'; id = $lid }
  }
}

foreach ($el in $elements) { if ($boundOf.ContainsKey($el.id)) { $el.boundElements = @($boundOf[$el.id]) } }

# ---------------- fichero ----------------
$scene = [ordered]@{
  type = 'excalidraw'; version = 2
  source = 'https://github.com/zsviczian/obsidian-excalidraw-plugin'
  elements = @($elements)
  appState = [ordered]@{ gridSize = 20; gridStep = 5; gridModeEnabled = $false; viewBackgroundColor = '#ffffff' }
  files = @{}
}
$json = $scene | ConvertTo-Json -Depth 12 -Compress:$false
foreach ($k in $script:ptsMap.Keys) { $json = $json.Replace('"' + $k + '"', $script:ptsMap[$k]) }
if ($json -match '@@PTS_') { throw 'quedan tokens de puntos sin sustituir' }

$nl = "`n"
$sb = New-Object System.Text.StringBuilder
# modo raw: el bloque ## Drawing es la unica fuente de verdad. En modo "parsed" el
# plugin re-parsea ## Text Elements y con textos multilinea funde todos los bloques.
[void]$sb.Append("---$nl excalidraw-plugin: raw$nl".Replace("$nl ", $nl))
[void]$sb.Append("tags:$nl  - excalidraw$nl---$nl$nl")
[void]$sb.Append("==$([char]0x26A0) Switch to EXCALIDRAW VIEW in the MORE OPTIONS menu of this document. ==$nl$nl")
[void]$sb.Append("# Excalidraw Data$nl$nl")
if ($linkLines.Count -gt 0) {
  [void]$sb.Append("## Element Links$nl")
  foreach ($t in $linkLines) { [void]$sb.Append("$t$nl$nl") }
}
[void]$sb.Append("%%$nl## Drawing$nl")
[void]$sb.Append('```json' + $nl + $json + $nl + '```' + $nl + '%%')

$outDir = Split-Path -Parent $Out
if ($outDir -and -not (Test-Path $outDir)) { New-Item -ItemType Directory -Force -Path $outDir | Out-Null }
[System.IO.File]::WriteAllText($Out, $sb.ToString(), (New-Object System.Text.UTF8Encoding $false))

"OK -> $Out"
"   elementos: $($elements.Count)  (frames $($sp.frames.Count) / nodos $($sp.nodes.Count) / flechas $($sp.arrows.Count) / labels $($sp.labels.Count))"
if ($script:warn.Count -gt 0) { "   AVISOS DE RUTEO ($($script:warn.Count)):"; foreach ($w in $script:warn) { "     - $w" } }
else { "   ruteo limpio: ninguna flecha cruza una caja" }
