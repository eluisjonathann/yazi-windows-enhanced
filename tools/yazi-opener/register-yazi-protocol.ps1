# Script para registrar el protocolo URI yazi:// en Windows 10/11 para el usuario actual
param(
    [string]$ExePath = ""
)

if ([string]::IsNullOrWhiteSpace($ExePath)) {
    $localCandidate = Join-Path $PSScriptRoot "yazi-opener.exe"
    $appdataCandidate = Join-Path $env:APPDATA "yazi\config\yazi-opener\yazi-opener.exe"
    if (Test-Path -LiteralPath $localCandidate) {
        $ExePath = $localCandidate
    } else {
        $ExePath = $appdataCandidate
    }
}

if (-not (Test-Path -LiteralPath $ExePath)) {
    Write-Error "No se encontro el ejecutable en: $ExePath"
    exit 1
}

$rootKey = "HKCU:\Software\Classes\yazi"
$commandKey = "$rootKey\shell\open\command"

try {
    New-Item -Path $rootKey -Force | Out-Null
    Set-ItemProperty -Path $rootKey -Name "(Default)" -Value "URL:Yazi Protocol" -Force
    Set-ItemProperty -Path $rootKey -Name "URL Protocol" -Value "" -Force

    $iconKey = "$rootKey\DefaultIcon"
    New-Item -Path $iconKey -Force | Out-Null
    Set-ItemProperty -Path $iconKey -Name "(Default)" -Value "$ExePath,0" -Force

    New-Item -Path $commandKey -Force | Out-Null
    Set-ItemProperty -Path $commandKey -Name "(Default)" -Value "`"$ExePath`" `"%1`"" -Force

    Write-Host "Protocolo yazi:// registrado exitosamente en el Registro de Windows."
    Write-Host "Comando asociado: `"$ExePath`" `"%1`""
} catch {
    Write-Error "Error al registrar el protocolo: $_"
    exit 1
}
