<#
.SYNOPSIS
    Instalador automatizado de Yazi Enhanced para Windows 10/11.
.DESCRIPTION
    Copia la configuracion, plugins y temas propios al directorio de Yazi,
    compila las herramientas nativas en C# (yazi-clip.exe y yazi-opener.exe)
    usando el compilador csc.exe incluido en Windows, instala dependencias
    comunitarias via `ya pkg install` y verifica binarios CLI opcionales.
#>
param(
    [string]$TargetDir = "",
    [switch]$SkipPkgInstall,
    [switch]$RegisterProtocol,
    [switch]$NoBackup
)

$ErrorActionPreference = "Stop"

$RepoRoot = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($TargetDir)) {
    if (-not [string]::IsNullOrWhiteSpace($env:YAZI_CONFIG_HOME)) {
        $TargetDir = $env:YAZI_CONFIG_HOME
    } else {
        $TargetDir = Join-Path $env:APPDATA "yazi\config"
    }
}

Write-Host "=== Instalador de Yazi Enhanced (Windows) ===" -ForegroundColor Cyan
Write-Host "Origen : $RepoRoot"
Write-Host "Destino: $TargetDir"
Write-Host ""

# 1. Respaldo preventivo si ya existe configuracion previa
if ((Test-Path -LiteralPath $TargetDir) -and (-not $NoBackup)) {
    $stamp = Get-Date -Format "yyyyMMdd_HHmmss"
    $backupDir = "$TargetDir.backup_$stamp"
    Write-Host "[1/5] Respaldando configuracion existente en: $backupDir" -ForegroundColor Yellow
    Copy-Item -LiteralPath $TargetDir -Destination $backupDir -Recurse -Force
} else {
    Write-Host "[1/5] Sin respaldo previo requerido." -ForegroundColor DarkGray
}

# 2. Copiar config, plugins y temas
Write-Host "[2/5] Copiando configuracion, plugins y temas..." -ForegroundColor Green
New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $TargetDir "plugins") -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $TargetDir "flavors") -Force | Out-Null

Copy-Item -Path (Join-Path $RepoRoot "config\*") -Destination $TargetDir -Recurse -Force
Copy-Item -Path (Join-Path $RepoRoot "plugins\*") -Destination (Join-Path $TargetDir "plugins") -Recurse -Force
Copy-Item -Path (Join-Path $RepoRoot "temas\*") -Destination (Join-Path $TargetDir "flavors") -Recurse -Force

# 3. Localizar csc.exe y compilar herramientas C#
Write-Host "[3/5] Compilando utilidades nativas (yazi-clip.exe, yazi-opener.exe)..." -ForegroundColor Green
$cscCandidates = @(
    (Join-Path $env:WINDIR "Microsoft.NET\Framework64\v4.0.30319\csc.exe"),
    (Join-Path $env:WINDIR "Microsoft.NET\Framework\v4.0.30319\csc.exe")
)
$cscExe = $cscCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $cscExe) {
    throw "No se encontro csc.exe de .NET Framework 4.x en $env:WINDIR\Microsoft.NET"
}

$clipDstDir = Join-Path $TargetDir "yazi-clip"
$openerDstDir = Join-Path $TargetDir "yazi-opener"
New-Item -ItemType Directory -Path $clipDstDir -Force | Out-Null
New-Item -ItemType Directory -Path $openerDstDir -Force | Out-Null

$clipSrc = Join-Path $RepoRoot "tools\yazi-clip\yazi-clip.cs"
$clipExe = Join-Path $clipDstDir "yazi-clip.exe"
& $cscExe /nologo /optimize+ /r:Microsoft.VisualBasic.dll /target:exe /out:$clipExe $clipSrc
if ($LASTEXITCODE -ne 0) { throw "Error al compilar yazi-clip.cs" }
Copy-Item -LiteralPath (Join-Path $RepoRoot "tools\yazi-clip\README.md") -Destination (Join-Path $clipDstDir "README.md") -Force

$openerSrc = Join-Path $RepoRoot "tools\yazi-opener\yazi-opener.cs"
$openerExe = Join-Path $openerDstDir "yazi-opener.exe"
& $cscExe /nologo /optimize+ /target:winexe /out:$openerExe $openerSrc
if ($LASTEXITCODE -ne 0) { throw "Error al compilar yazi-opener.cs" }
Copy-Item -LiteralPath (Join-Path $RepoRoot "tools\yazi-opener\register-yazi-protocol.ps1") -Destination (Join-Path $openerDstDir "register-yazi-protocol.ps1") -Force

# 4. Instalar paquetes comunitarios con `ya pkg install`
if (-not $SkipPkgInstall) {
    $yaCmd = Get-Command "ya" -ErrorAction SilentlyContinue
    if ($yaCmd) {
        Write-Host "[4/5] Instalando plugins y temas comunitarios (ya pkg install)..." -ForegroundColor Green
        $prevConfig = $env:YAZI_CONFIG_HOME
        $env:YAZI_CONFIG_HOME = $TargetDir
        try {
            & $yaCmd.Source pkg install
        } finally {
            $env:YAZI_CONFIG_HOME = $prevConfig
        }
    } else {
        Write-Host "[4/5] AVISO: 'ya' no encontrado en PATH. Ejecuta 'ya pkg install' manualmente luego de instalar Yazi." -ForegroundColor Yellow
    }
} else {
    Write-Host "[4/5] Omitido ya pkg install (-SkipPkgInstall)." -ForegroundColor DarkGray
}

# 5. Registro opcional del protocolo yazi://
if ($RegisterProtocol) {
    Write-Host "[5/5] Registrando protocolo URI yazi://..." -ForegroundColor Green
    & (Join-Path $openerDstDir "register-yazi-protocol.ps1") -ExePath $openerExe
} else {
    Write-Host "[5/5] Protocolo yazi:// no registrado (usa -RegisterProtocol si deseas habilitarlo)." -ForegroundColor DarkGray
}

# Verificacion de herramientas CLI recomendadas
Write-Host ""
Write-Host "=== Verificacion de herramientas CLI en PATH ===" -ForegroundColor Cyan
$tools = @("yazi", "ya", "fd", "rg", "rga", "fzf", "eza", "glow", "bat", "pandoc", "pdftoppm", "7z", "magick", "resvg", "duckdb", "mediainfo", "hexyl", "micro")
$missing = @()
foreach ($t in $tools) {
    $found = Get-Command $t -ErrorAction SilentlyContinue
    if ($found) {
        Write-Host ("  [OK]    {0}" -f $t) -ForegroundColor Green
    } else {
        Write-Host ("  [FALTA] {0}" -f $t) -ForegroundColor Yellow
        $missing += $t
    }
}

Write-Host ""
if ($missing.Count -gt 0) {
    Write-Host "Nota: Las herramientas marcadas como [FALTA] son opcionales pero recomendadas para ciertas vistas previas y busquedas (ver README.md)." -ForegroundColor Yellow
}
Write-Host "Instalacion completada. Abre Yazi y presiona <F1> para explorar todos los atajos." -ForegroundColor Cyan
