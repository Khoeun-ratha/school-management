# Starts the EduConnect website.
#   powershell -ExecutionPolicy Bypass -File .\start.ps1                  # website using the online server (Vercel), like the phone app
#   powershell -ExecutionPolicy Bypass -File .\start.ps1 -Server local    # developers: also start the API on this PC (test data, demo accounts shown)
# Server addresses are in web\appsettings.json (Api:Servers) and mobile\lib\config.dart.
param([ValidateSet('local', 'online')][string]$Server = 'online')

$root = $PSScriptRoot
$api = Join-Path $root 'api'
$web = Join-Path $root 'web'

if ($Server -eq 'local') {
    if (-not (Test-Path (Join-Path $api '.venv'))) {
        Write-Host 'Setting up the Python API (first run)...'
        python -m venv (Join-Path $api '.venv')
        & (Join-Path $api '.venv\Scripts\pip.exe') install -r (Join-Path $api 'requirements-dev.txt')
    }
    Start-Process powershell -ArgumentList '-NoExit', '-Command', "Set-Location '$api'; .\.venv\Scripts\python -m uvicorn app.main:create_app --factory --host 127.0.0.1 --port 8000"

    # Let a phone connected with adb reach the local API at 127.0.0.1:8000.
    $adb = Join-Path $env:LOCALAPPDATA 'Android\Sdk\platform-tools\adb.exe'
    if (Test-Path $adb) {
        & $adb reverse tcp:8000 tcp:8000 2>$null
        if ($LASTEXITCODE -eq 0) { Write-Host 'Phone: connected (adb reverse tcp:8000)' } else { Write-Host 'Phone: not connected (run: adb reverse tcp:8000 tcp:8000)' }
    }
    Write-Host 'API:  http://127.0.0.1:8000/docs'
}
else {
    Write-Host 'API:  online server from web\appsettings.json (Api:Servers:online)'
}

$demo = if ($Server -eq 'local') { 'true' } else { 'false' }
Start-Process powershell -ArgumentList '-NoExit', '-Command', "Set-Location '$web'; `$env:Api__Server='$Server'; `$env:Auth__ShowDemoAccounts='$demo'; dotnet run --urls http://localhost:5080"
Write-Host 'Web:  http://localhost:5080  (opening in a few seconds)'
Start-Sleep -Seconds 8
Start-Process 'http://localhost:5080'
