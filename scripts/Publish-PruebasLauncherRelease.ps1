[CmdletBinding(SupportsShouldProcess)]
param(
    # RAO-Launcher-Pruebas.exe compilado con -tags pruebas.
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$LauncherPath,

    # Debe coincidir con launcher.Version del código del launcher.
    [Parameter(Mandatory)]
    [ValidatePattern('^[0-9]+\.[0-9]+\.[0-9]+$')]
    [string]$Version,

    [string]$Repository = 'Sazked/RAO-AutoUpdater-Pruebas',

    [switch]$Publish
)

# Publica el launcher «Rhember AO Pruebas»: crea el release launcher-v<versión>
# en Sazked/RAO-AutoUpdater-Pruebas y actualiza su launcher-manifest.json. Los
# launchers de pruebas instalados se reemplazan solos. Sin -Publish es una
# vista previa. Se niega a publicar un launcher de producción o en otro canal.

$ErrorActionPreference = 'Stop'
$canal = 'Sazked/RAO-AutoUpdater-Pruebas'
$assetName = 'RAO-Launcher-Pruebas.exe'

if ($Repository -ne $canal) {
    throw "Este script publica solo en $canal (pruebas), no en '$Repository'."
}

function Require-Command([string]$Name) {
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        throw "Falta el programa '$Name'."
    }
}

$repositoryRoot = Split-Path -Parent $PSScriptRoot
$launcher = Get-Item -LiteralPath $LauncherPath
if ($launcher.Extension -ne '.exe') {
    throw 'LauncherPath tiene que ser el .exe del launcher.'
}
$variante = (& $launcher.FullName --variante | Out-String).Trim()
if ($variante -ne 'pruebas') {
    throw "Ese exe es el launcher de '$variante', no el de pruebas. Compilalo con pruebas\Compilar-LauncherPruebas.ps1 del repo RAO-Launcher (sale en build\RAO-Launcher-Pruebas\RAO-Launcher-Pruebas.exe)."
}
$reported = (& $launcher.FullName --version | Out-String).Trim()
if ($reported -ne $Version) {
    throw "El exe dice versión '$reported', no '$Version'."
}

$tag = "launcher-v$Version"
$sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $launcher.FullName).Hash.ToLowerInvariant()
$manifest = [ordered]@{
    version      = $Version
    download_url = "https://github.com/$canal/releases/download/$tag/$assetName"
    sha256       = $sha256
    executable   = $assetName
}
$manifestJson = $manifest | ConvertTo-Json

if (-not $Publish) {
    Write-Host 'Vista previa (no se cambió nada en GitHub):'
    Write-Output $manifestJson
    Write-Host "Repetí con -Publish para crear el release $tag y publicar launcher-manifest.json en $canal."
    exit 0
}

Require-Command gh
Require-Command git
$ErrorActionPreference = 'Continue'

$staging = Join-Path ([System.IO.Path]::GetTempPath()) ('rao-launcher-pruebas-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $staging | Out-Null
Push-Location $repositoryRoot
try {
    $origen = (git remote get-url origin | Out-String).Trim()
    if ($origen -notmatch 'Sazked/RAO-AutoUpdater-Pruebas(\.git)?$') {
        throw "Esta copia no es la de $canal (origin = $origen). No se publicó nada."
    }
    gh release view $tag --repo $canal *> $null
    if ($LASTEXITCODE -eq 0) {
        throw "El release $tag ya existe: no se pisa."
    }
    $asset = Join-Path $staging $assetName
    Copy-Item -LiteralPath $launcher.FullName -Destination $asset
    if ($PSCmdlet.ShouldProcess("release $tag de $canal", 'Crear el release y subir el launcher')) {
        gh release create $tag $asset --repo $canal --title "Launcher de pruebas $Version" --notes "Launcher «Rhember AO Pruebas» $Version (se actualiza solo)." --latest=false
        if ($LASTEXITCODE -ne 0) { throw "No se pudo crear el release $tag." }
    }
    $manifestPath = Join-Path $repositoryRoot 'launcher-manifest.json'
    if ($PSCmdlet.ShouldProcess($manifestPath, 'Escribir el manifest del launcher')) {
        [System.IO.File]::WriteAllText($manifestPath, "$manifestJson`n", (New-Object System.Text.UTF8Encoding($false)))
        git add -- launcher-manifest.json
        git commit -m "release: publicar launcher de pruebas $Version" -m "Manifest del launcher del entorno de pruebas $Version."
        if ($LASTEXITCODE -ne 0) { throw 'No se pudo commitear launcher-manifest.json.' }
        git push origin main
        if ($LASTEXITCODE -ne 0) { throw 'No se pudo empujar launcher-manifest.json a main.' }
    }
}
finally {
    Pop-Location
    Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "Publicado el launcher de pruebas $Version. Manifest: https://raw.githubusercontent.com/$canal/main/launcher-manifest.json"
