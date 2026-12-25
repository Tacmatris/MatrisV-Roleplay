# Raeumt ox_inventory/web/images auf.
# Verschiebt nicht gebrauchte Bilder in den Nachbarordner "images_aussortiert". Es wird nichts geloescht.
#
# Aufruf:  powershell -ExecutionPolicy Bypass -File bilder_aufraeumen.ps1 -Bilder "C:\...\ox_inventory\web\images"
param([Parameter(Mandatory = $true)][string]$Bilder)
$ErrorActionPreference = 'Stop'

$Bilder = (Resolve-Path -LiteralPath $Bilder).Path.TrimEnd('\', '/')
$Ziel = Join-Path (Split-Path -Parent $Bilder) 'images_aussortiert'
New-Item -ItemType Directory -Force -Path $Ziel | Out-Null

$weg = 0; $fehlt = 0
foreach ($n in Get-Content -LiteralPath (Join-Path $PSScriptRoot 'aussortieren.txt') -Encoding UTF8) {
    if (-not $n) { continue }
    $von = Join-Path $Bilder $n
    if (Test-Path -LiteralPath $von -PathType Leaf) {
        Move-Item -LiteralPath $von -Destination (Join-Path $Ziel $n) -Force; $weg++
    } else { $fehlt++ }
}

# Gross-/Kleinschreibung an die items.lua anpassen (Clients unterscheiden das)
$neu = 0
foreach ($z in Get-Content -LiteralPath (Join-Path $PSScriptRoot 'umbenennen.txt') -Encoding UTF8) {
    if (-not $z) { continue }
    $alt, $name = $z -split '\|'
    $von = Join-Path $Bilder $alt
    if (Test-Path -LiteralPath $von -PathType Leaf) {
        $tmp = Join-Path $Bilder ($name + '.tmp')
        Move-Item -LiteralPath $von -Destination $tmp -Force
        Move-Item -LiteralPath $tmp -Destination (Join-Path $Bilder $name) -Force; $neu++
    }
}

Write-Host "$weg Bilder verschoben nach $Ziel ($fehlt waren nicht da), $neu umbenannt."
