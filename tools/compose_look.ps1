# 頭身合成已停用。立繪已恢復成原本每人一張的圖。
# 再跑這支會把 portrait.png 蓋壞。圓頭請用 tools/make_head.ps1。
$ErrorActionPreference = "Stop"
throw "頭身合成已停用。立繪已恢復成原本每人一張的圖，不要再覆寫 portrait.png。"
$PSNativeCommandUseErrorActionPreference = $false

$Root = Split-Path $PSScriptRoot -Parent
$Aseprite = "C:\Program Files (x86)\Steam\steamapps\common\Aseprite\Aseprite.exe"
$Lua = Join-Path $PSScriptRoot "aseprite\make_head.lua"
if (-not (Test-Path $Aseprite)) {
    throw "Aseprite not found: $Aseprite"
}

function To-Slash([string]$Path) {
    return ($Path -replace "\\", "/")
}

python (Join-Path $PSScriptRoot "look_compose.py") --write
if ($null -ne $LASTEXITCODE -and $LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

$Chars = Join-Path $Root "assets\characters"
& $Aseprite -b --script-param "root=$(To-Slash $Chars)" --script $Lua
if ($null -ne $LASTEXITCODE -and $LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}
