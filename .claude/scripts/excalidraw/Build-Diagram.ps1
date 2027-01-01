<#
  Ciclo completo: cierra la pestana en Obsidian -> regenera -> verifica en disco -> abre -> zoom to fit -> captura.
  Obsidian re-guarda el .excalidraw.md con la escena que tiene en memoria, asi que hay que CERRARLO antes de escribir.
#>
param(
  [Parameter(Mandatory=$true)][string]$Spec,
  [Parameter(Mandatory=$true)][string]$VaultPath,   # p.ej. "03 - Archivos/Excalidraw/Nombre.excalidraw.md"
  [string]$Shot = "shot.png",
  [switch]$NoOpen
)
$ErrorActionPreference = 'Stop'
$SC    = if ($env:CLAUDE_SCRATCH) { $env:CLAUDE_SCRATCH } else { Join-Path $env:TEMP "excalidraw-build" }
if (-not (Test-Path $SC)) { New-Item -ItemType Directory -Path $SC -Force | Out-Null }
$VAULT = "C:\Users\z3r0\Documents\PKM"
$env:Path += ";C:\Users\z3r0\AppData\Local\Programs\Obsidian"

# 1. cerrar TODA hoja excalidraw: el plugin mantiene la escena en memoria y la
#    re-guarda encima del fichero generado si queda abierta.
& obsidian eval code="var n=0; app.workspace.iterateAllLeaves(function(l){ if(l.view && l.view.getViewType && l.view.getViewType()==='excalidraw'){ l.detach(); n++; } }); 'cerradas '+n" 2>&1 | Out-Null
Start-Sleep -Seconds 2

# 2. generar
$out = Join-Path $VAULT $VaultPath
& powershell -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "New-Excalidraw.ps1") -Spec $Spec -Out $out

# 3. verificar lo que quedo EN DISCO
$raw = Get-Content -LiteralPath $out -Raw -Encoding utf8
if ($raw -match 'compressed-json') { throw "El fichero en disco esta comprimido: Obsidian lo sobrescribio. Cierra la pestana y repite." }
$m = [regex]::Match($raw, '(?s)## Drawing\s*```json\s*(.*?)\s*```')
if (-not $m.Success) { throw "No hay bloque ## Drawing json en disco" }
$j = $m.Groups[1].Value | ConvertFrom-Json
$specObj = Get-Content -LiteralPath $Spec -Raw -Encoding utf8 | ConvertFrom-Json
"disco OK: $($j.elements.Count) elementos"

# 4. abrir y encuadrar
if (-not $NoOpen) {
  & obsidian open path=$VaultPath 2>&1 | Out-Null
  Start-Sleep -Seconds 6
  & obsidian eval code="app.workspace.activeLeaf.view.excalidrawAPI.zoomToFit(); 'ok'" 2>&1 | Out-Null
  Start-Sleep -Seconds 2

  # 5. contrastar alturas: detectar cajas que Excalidraw haya tenido que agrandar
  $code = "var api=app.workspace.activeLeaf.view.excalidrawAPI; api.getSceneElements().filter(function(e){return e.type==='rectangle'||e.type==='diamond'}).map(function(e){return e.id+'='+Math.round(e.height)}).join(',')"
  $live = (& obsidian eval code=$code 2>&1) -replace '^=> ',''
  $h = @{}; foreach ($p in ($live -split ',')) { $kv = $p -split '='; if ($kv.Count -eq 2) { $h[$kv[0]] = [int]$kv[1] } }
  $grew = @()
  foreach ($n in $specObj.nodes) { if ($h.ContainsKey($n.id) -and $h[$n.id] -gt [int]$n.h) { $grew += ("{0} spec={1} real={2}" -f $n.id, $n.h, $h[$n.id]) } }
  if ($grew.Count -gt 0) { "DESBORDES ($($grew.Count)): " + ($grew -join ' | ') } else { "sin desbordes de texto" }

  # 6. captura
  & obsidian dev:cdp method=Page.captureScreenshot params='{\"format\":\"png\"}' 2>&1 | Out-File "$SC\_shot.raw" -Encoding ascii
  $o = ((Get-Content "$SC\_shot.raw" -Raw) -replace '^\s*\{\s*"data":\s*"','' -replace '"\s*\}\s*$','').Trim().TrimEnd('"')
  [System.IO.File]::WriteAllBytes("$SC\$Shot", [Convert]::FromBase64String($o))
  "captura -> $SC\$Shot"
}
