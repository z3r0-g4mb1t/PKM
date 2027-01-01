param(
  [Parameter(Mandatory=$true)][int]$X,
  [Parameter(Mandatory=$true)][int]$Y,
  [Parameter(Mandatory=$true)][int]$W,
  [Parameter(Mandatory=$true)][int]$H,
  [string]$Shot = "zoom.png",
  [double]$Margin = 0.04
)
$ErrorActionPreference = "Stop"
$env:Path += ";C:\Users\z3r0\AppData\Local\Programs\Obsidian"
$SC = if ($env:CLAUDE_SCRATCH) { $env:CLAUDE_SCRATCH } else { Join-Path $env:TEMP "excalidraw-build" }
if (-not (Test-Path $SC)) { New-Item -ItemType Directory -Path $SC -Force | Out-Null }

# zoomToFit sobre los elementos del rect. Es ANIMADO: hay que esperar a que asiente.
$x1 = $X + $W; $y1 = $Y + $H
$js = "var a=app.workspace.activeLeaf.view.excalidrawAPI;" +
      "var e=a.getSceneElements().filter(function(n){return n.type!=='frame' && n.x>=$X-20 && n.x<$x1 && n.y>=$Y-20 && n.y<$y1});" +
      "if(!e.length) 'SIN ELEMENTOS EN EL RECT'; else { a.zoomToFit(e,10,$Margin); 'elementos='+e.length }"
& obsidian eval code=$js 2>&1
Start-Sleep -Milliseconds 2500
& obsidian eval code="var s=app.workspace.activeLeaf.view.excalidrawAPI.getAppState(); 'zoom final='+s.zoom.value.toFixed(3)" 2>&1

& obsidian dev:cdp method=Page.captureScreenshot params='{\"format\":\"png\"}' 2>&1 | Out-File "$SC\_z.raw" -Encoding ascii
$o = ((Get-Content "$SC\_z.raw" -Raw) -replace '^\s*\{\s*"data":\s*"','' -replace '"\s*\}\s*$','').Trim().TrimEnd('"')
[System.IO.File]::WriteAllBytes("$SC\$Shot", [Convert]::FromBase64String($o))
"-> $SC\$Shot"
