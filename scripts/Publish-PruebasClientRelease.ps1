[CmdletBinding(SupportsShouldProcess)]
param(
    # Zip armado con Preparar-ClientePruebas.ps1 (trae override.cfg).
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$ArchivePath,

    # La misma de rao/public_version del override.cfg: <versión de dev>.pruebas.<N>.
    [Parameter(Mandatory)]
    [ValidatePattern('^[0-9]+\.[0-9]+\.[0-9]+-[0-9A-Za-z.-]+\.pruebas\.[0-9]+$')]
    [string]$Version,

    [string]$Repository = 'Sazked/RAO-AutoUpdater-Pruebas',

    [switch]$Publish
)

# Publica un cliente del entorno de PRUEBAS: crea el release v<versión> en
# Sazked/RAO-AutoUpdater-Pruebas y actualiza su manifest.json. Solo le llega a
# quien tiene el launcher «Rhember AO Pruebas». Sin -Publish es una vista previa.
#
# Nunca publica en el canal de los jugadores (Sazked/RAO-AutoUpdater): se niega
# a otro repositorio, a una copia local que no sea la de pruebas, a una versión
# sin «.pruebas.N» y a un zip sin el override.cfg de pruebas.

$ErrorActionPreference = 'Stop'
$canal = 'Sazked/RAO-AutoUpdater-Pruebas'
$manifestUrl = "https://raw.githubusercontent.com/$canal/main/manifest.json"

if ($Repository -ne $canal) {
    throw "Este script publica solo en $canal (pruebas), no en '$Repository'."
}

function Require-Command([string]$Name) {
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        throw "Falta el programa '$Name'."
    }
}

$repositoryRoot = Split-Path -Parent $PSScriptRoot
$archive = Get-Item -LiteralPath $ArchivePath
if ($archive.Extension -ne '.zip') {
    throw 'ArchivePath tiene que ser un .zip.'
}

Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::OpenRead($archive.FullName)
try {
    if (-not ($zip.Entries | Where-Object { $_.FullName -eq 'rao-client.exe' -and $_.Length -gt 0 })) {
        throw "El zip tiene que traer rao-client.exe en la raíz."
    }
    $override = $zip.Entries | Where-Object { $_.FullName -eq 'override.cfg' } | Select-Object -First 1
    if ($null -eq $override) {
        throw 'El zip no trae override.cfg: sin él, el cliente entraría a producción. Armalo con Preparar-ClientePruebas.ps1.'
    }
    $reader = New-Object System.IO.StreamReader($override.Open())
    try { $texto = $reader.ReadToEnd() } finally { $reader.Dispose() }
    foreach ($esperado in @(
            'config/name="Rhember AO Pruebas"',
            "public_version=`"$Version`"",
            '23.175.40.125:7667',
            "update_manifest_url=`"$manifestUrl`"")) {
        if (-not $texto.Contains($esperado)) {
            throw "El override.cfg del zip no dice $esperado. Armalo de nuevo con Preparar-ClientePruebas.ps1 -Version $Version."
        }
    }
    if ($texto.Contains(':7666')) {
        throw 'El override.cfg del zip apunta al 7666 (producción).'
    }
}
finally {
    $zip.Dispose()
}

$tag = "v$Version"
$sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $archive.FullName).Hash.ToLowerInvariant()
$manifest = [ordered]@{
    version      = $Version
    download_url = "https://github.com/$canal/releases/download/$tag/$($archive.Name)"
    sha256       = $sha256
    executable   = 'rao-client.exe'
}
$manifestJson = $manifest | ConvertTo-Json

if (-not $Publish) {
    Write-Host 'Vista previa (no se cambió nada en GitHub):'
    Write-Output $manifestJson
    Write-Host "Repetí con -Publish para crear el release $tag y publicar manifest.json en $canal."
    exit 0
}

Require-Command gh
Require-Command git
# gh y git escriben avisos en stderr; cada llamada se valida con $LASTEXITCODE.
$ErrorActionPreference = 'Continue'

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
    if ($PSCmdlet.ShouldProcess("release $tag de $canal", 'Crear el release y subir el zip')) {
        gh release create $tag $archive.FullName --repo $canal --title "RAO Cliente (pruebas) $Version" --notes "Cliente del entorno de pruebas $Version (rama dev)."
        if ($LASTEXITCODE -ne 0) { throw "No se pudo crear el release $tag." }
    }
    $manifestPath = Join-Path $repositoryRoot 'manifest.json'
    if ($PSCmdlet.ShouldProcess($manifestPath, 'Escribir el manifest')) {
        [System.IO.File]::WriteAllText($manifestPath, "$manifestJson`n", (New-Object System.Text.UTF8Encoding($false)))
        git add -- manifest.json
        git commit -m "release: publicar cliente de pruebas $Version" -m "Manifest del cliente del entorno de pruebas $Version."
        if ($LASTEXITCODE -ne 0) { throw 'No se pudo commitear manifest.json.' }
        git push origin main
        if ($LASTEXITCODE -ne 0) { throw 'No se pudo empujar manifest.json a main.' }
    }
}
finally {
    Pop-Location
}

Write-Host "Publicado $Version en pruebas. Manifest: $manifestUrl"
