# Starts EduConnect on this PC: the API (data in MySQL, viewable in Navicat) and the website.
#   powershell -ExecutionPolicy Bypass -File .\start.ps1          # normal start
#   powershell -ExecutionPolicy Bypass -File .\start.ps1 -Demo    # also show the demo accounts on the login page
#   powershell -ExecutionPolicy Bypass -File .\start.ps1 -Setup   # change the MySQL login / database
# Phones and other computers on the same Wi-Fi use this PC's address (shown below).
param([switch]$Demo, [switch]$Setup)

$root = $PSScriptRoot
$api = Join-Path $root 'api'
$web = Join-Path $root 'web'
$envFile = Join-Path $api '.env'

function Read-EnvFile {
    $values = @{}
    if (Test-Path $envFile) {
        foreach ($line in Get-Content $envFile) {
            if ($line -match '^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$') { $values[$Matches[1]] = $Matches[2].Trim('"', "'") }
        }
    }
    return $values
}

# First run: ask for the MySQL login and keep it in api\.env (not in git).
$cfg = Read-EnvFile
if ($Setup -or -not $cfg.ContainsKey('DATABASE_URL')) {
    Write-Host 'MySQL setup (the database you open in Navicat)'
    $user = Read-Host 'MySQL user [root]'; if (-not $user) { $user = 'root' }
    $secure = Read-Host "Password for $user" -AsSecureString
    $pw = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
    $db = Read-Host 'Database name [school_management]'; if (-not $db) { $db = 'school_management' }
    $key = if ($cfg.ContainsKey('EDU_SERVICE_KEY')) { $cfg['EDU_SERVICE_KEY'] } else { -join ((48..57) + (97..122) | Get-Random -Count 40 | ForEach-Object { [char]$_ }) }
    $url = "mysql://$([Uri]::EscapeDataString($user)):$([Uri]::EscapeDataString($pw))@127.0.0.1:3306/$db"
    Set-Content -Path $envFile -Encoding utf8 -Value @(
        '# EduConnect API settings (this PC only; not in git)',
        "DATABASE_URL=$url",
        "EDU_SERVICE_KEY=$key",
        'EDU_TZ=Asia/Phnom_Penh'
    )
    $cfg = Read-EnvFile
}

if (-not (Test-Path (Join-Path $api '.venv'))) {
    Write-Host 'Setting up the Python API (first run)...'
    python -m venv (Join-Path $api '.venv')
    & (Join-Path $api '.venv\Scripts\pip.exe') install -r (Join-Path $api 'requirements-dev.txt')
}

# Listen on every network card so phones on the Wi-Fi can reach the API (port 8000) and the website (port 5080).
Start-Process powershell -ArgumentList '-NoExit', '-Command', "Set-Location '$api'; .\.venv\Scripts\python -m uvicorn app.main:create_app --factory --host 0.0.0.0 --port 8000"

$showDemo = if ($Demo) { 'true' } else { 'false' }
$key = $cfg['EDU_SERVICE_KEY']
Start-Process powershell -ArgumentList '-NoExit', '-Command', "Set-Location '$web'; `$env:Api__ServiceKeys__local='$key'; `$env:Auth__ShowDemoAccounts='$showDemo'; dotnet run --urls http://0.0.0.0:5080"

$ips = Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254*' } | ForEach-Object IPAddress
Write-Host ''
Write-Host 'Website on this PC:  http://localhost:5080'
foreach ($ip in $ips) {
    Write-Host "On the Wi-Fi:        website http://${ip}:5080   phone app server http://${ip}:8000"
}
Write-Host 'API docs:            http://localhost:8000/docs'
if (-not (Get-NetFirewallRule -DisplayName 'EduConnect' -ErrorAction SilentlyContinue)) {
    Write-Host ''
    Write-Host 'Phones and other PCs are blocked by Windows Firewall until you allow EduConnect once.' -ForegroundColor Yellow
    Write-Host 'In PowerShell as Administrator run:' -ForegroundColor Yellow
    Write-Host "  New-NetFirewallRule -DisplayName 'EduConnect' -Direction Inbound -Protocol TCP -LocalPort 8000,5080 -Action Allow -Profile Private"
}

# Let a phone plugged in with USB debugging reach the API too (developer builds: "This PC (USB)").
$adb = Join-Path $env:LOCALAPPDATA 'Android\Sdk\platform-tools\adb.exe'
if (Test-Path $adb) { & $adb reverse tcp:8000 tcp:8000 2>$null | Out-Null }

Start-Sleep -Seconds 8
Start-Process 'http://localhost:5080'
