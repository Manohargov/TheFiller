<#
.SYNOPSIS
  Signs Windows binaries with signtool.

.DESCRIPTION
  Reads a base64 encoded .pfx from WINDOWS_CERTIFICATE and its password from
  WINDOWS_CERTIFICATE_PASSWORD, then signs every file matching the given glob
  patterns with a SHA-256 signature and a public timestamp. Used by the release
  workflow (installer) and by build-windows.ps1 (app executable) whenever the
  signing secrets are configured.

.EXAMPLE
  ./scripts/ci/windows-sign.ps1 -Files 'releases/windows/*.exe'
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string[]]$Files
)

$ErrorActionPreference = 'Stop'

if (-not $env:WINDOWS_CERTIFICATE) { throw 'WINDOWS_CERTIFICATE (base64 .pfx) is not set.' }
if (-not $env:WINDOWS_CERTIFICATE_PASSWORD) { throw 'WINDOWS_CERTIFICATE_PASSWORD is not set.' }

$workDir = if ($env:RUNNER_TEMP) { $env:RUNNER_TEMP } else { [IO.Path]::GetTempPath() }
$certPath = Join-Path $workDir 'the-filler-codesign.pfx'
[IO.File]::WriteAllBytes($certPath, [Convert]::FromBase64String($env:WINDOWS_CERTIFICATE))

$signtool = Get-ChildItem -Path "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\signtool.exe" -ErrorAction SilentlyContinue |
    Sort-Object FullName -Descending |
    Select-Object -First 1
if (-not $signtool) { throw 'signtool.exe not found - install the Windows 10/11 SDK.' }

$signed = 0
try {
    foreach ($pattern in $Files) {
        $targets = @(Get-ChildItem -Path $pattern -File -ErrorAction SilentlyContinue)
        if ($targets.Count -eq 0) {
            Write-Warning "No files matched '$pattern'."
            continue
        }
        foreach ($target in $targets) {
            & $signtool.FullName sign /f $certPath /p $env:WINDOWS_CERTIFICATE_PASSWORD `
                /fd SHA256 /tr http://timestamp.digicert.com /td SHA256 `
                /d 'The Filler' $target.FullName
            if ($LASTEXITCODE -ne 0) { throw "signtool sign failed for $($target.FullName)" }

            & $signtool.FullName verify /pa $target.FullName
            if ($LASTEXITCODE -ne 0) { throw "signature verification failed for $($target.FullName)" }

            Write-Host "Signed $($target.Name)"
            $signed++
        }
    }
}
finally {
    Remove-Item -Path $certPath -Force -ErrorAction SilentlyContinue
}

if ($signed -eq 0) { throw 'No files were signed.' }
Write-Host "Signed $signed file(s)."
