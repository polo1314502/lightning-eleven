# 用 Aseprite 從 portrait.png 裁出 64x64 圓形 head.png，並覆寫 <id>.aseprite。
# 手改過的圓頭會被蓋掉。見 assets/characters/REFERENCE.md。
param(
    [Parameter(Mandatory = $true)]
    [string]$CharacterDir
)

$ErrorActionPreference = "Stop"
$PSNativeCommandUseErrorActionPreference = $false

$Aseprite = "C:\Program Files (x86)\Steam\steamapps\common\Aseprite\Aseprite.exe"
$Script = Join-Path $PSScriptRoot "aseprite\make_head.lua"
if (-not (Test-Path $Aseprite)) {
    throw "Aseprite not found: $Aseprite"
}

$CharacterDir = (Resolve-Path $CharacterDir).Path
if (-not (Test-Path (Join-Path $CharacterDir "portrait.png"))) {
    throw "missing portrait.png"
}

function To-Slash([string]$Path) {
    return ($Path -replace "\\", "/")
}

& $Aseprite -b --script-param "char=$(To-Slash $CharacterDir)" --script $Script
if ($null -ne $LASTEXITCODE -and $LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}
$headPath = Join-Path $CharacterDir "head.png"
$ready = $false
for ($try = 0; $try -lt 20; $try++) {
    if (Test-Path $headPath) {
        $ready = $true
        break
    }
    Start-Sleep -Milliseconds 100
}
if (-not $ready) {
    throw "head.png was not written"
}
