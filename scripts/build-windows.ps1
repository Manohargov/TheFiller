$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)
if ($env:OS -ne 'Windows_NT') { throw 'Run this build on Windows.' }
function Checked { param([scriptblock]$Command); & $Command; if ($LASTEXITCODE -ne 0) { throw "Build command failed: $Command" } }
$env:PLAYWRIGHT_BROWSERS_PATH = '0'
# Single source of truth for the version; the installer definition must agree,
# otherwise a release would ship installers under the wrong name.
$version = (Get-Content package.json -Raw | ConvertFrom-Json).version
if (-not $version) { throw 'package.json has no version field.' }
$issMatch = Select-String -Path scripts/windows-installer.iss -Pattern '^AppVersion=(.+)$' | Select-Object -First 1
if (-not $issMatch) { throw 'scripts/windows-installer.iss has no AppVersion line.' }
$issVersion = $issMatch.Matches[0].Groups[1].Value
if ($issVersion -ne $version) {
    throw "scripts/windows-installer.iss AppVersion=$issVersion does not match package.json version $version."
}
Checked { python -m pip install -r app/requirements.txt pyinstaller pillow }
Checked { python -m playwright install chromium firefox webkit }
Checked { python -m PyInstaller --noconfirm --clean --onedir --windowed --name TheFiller --icon app/webui/app-icon.png --add-data 'app/webui;webui' --add-data 'config/profile.example.json;.' --add-data 'native/fill.js;native' --collect-all playwright app/main.py }
# Sign the app executable before it is packed into the installer, so both the
# installer and the binary it ships carry a signature. Skipped unless the
# code-signing secrets are configured.
if ($env:WINDOWS_CERTIFICATE) {
    try {
        & "$PSScriptRoot\ci\windows-sign.ps1" -Files @("$PWD\dist\TheFiller\*.exe")
    } catch {
        throw "Signing the app executable failed: $_"
    }
}
$compiler = (Get-Command ISCC.exe -ErrorAction SilentlyContinue).Source
if (-not $compiler) { $compiler = "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe" }
if (-not (Test-Path $compiler)) { throw 'Install Inno Setup 6 to produce the Windows setup EXE.' }
Checked { & $compiler scripts/windows-installer.iss }
Write-Host "Built The Filler $version for Windows."
