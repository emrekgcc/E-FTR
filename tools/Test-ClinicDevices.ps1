param(
    [string]$PostgresBin,
    [string]$OpenSsl = 'C:/Program Files/Git/usr/bin/openssl.exe',
    [string]$Avd = 'Pixel_7',
    [int]$EmulatorPort = 5584
)
$ErrorActionPreference = 'Stop'
$repoDirectory = Split-Path -Parent $PSScriptRoot
$apiDirectory = Join-Path $repoDirectory 'services/api'
$python = Join-Path $apiDirectory '.venv/Scripts/python.exe'
$flutter = (Get-Command flutter.bat).Source
if (!$PostgresBin) {
    $PostgresBin = if (Get-Command pg_ctl.exe -ErrorAction SilentlyContinue) {
        Split-Path -Parent (Get-Command pg_ctl.exe).Source
    } else { Join-Path $repoDirectory '.local/qa/postgresql-17.11/runtime/bin' }
}
$adb = Join-Path $env:ANDROID_HOME 'platform-tools/adb.exe'
$emulator = Join-Path $env:ANDROID_HOME 'emulator/emulator.exe'
foreach ($tool in @($python, $flutter, "$PostgresBin/initdb.exe", "$PostgresBin/pg_ctl.exe", $OpenSsl, $adb, $emulator)) {
    if (!(Test-Path -LiteralPath $tool -PathType Leaf)) { throw "Test aracı bulunamadı: $tool" }
}
$device = "emulator-$EmulatorPort"
if ((& $adb devices) -match "$device\s") { throw 'Test emülatör portu kullanımda.' }

$qa = Join-Path $env:TEMP ('eftr-qa-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$desktopSource = Join-Path $env:TEMP ('eftr-w-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$mobileSource = Join-Path $env:TEMP ('eftr-a-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $qa, $desktopSource, $mobileSource | Out-Null
Write-Host "Kurmaca test kayıtları: $qa"
$dbData = Join-Path $qa 'pgdata'
$passwordFile = Join-Path $qa 'initpw'
$cert = Join-Path $qa 'tls.crt'
$key = Join-Path $qa 'tls.key'
$invite = Join-Path $qa 'clinic.json'
$apiProcess = $emulatorProcess = $desktopProcess = $mobileProcess = $null
$dbStarted = $false
$variables = @('EFTR_MODE', 'EFTR_DATABASE_URL', 'EFTR_DATA_DIR', 'EFTR_PUBLIC_URL',
    'EFTR_SMTP_HOST', 'EFTR_SMTP_PORT', 'EFTR_SMTP_FROM', 'EFTR_SMTP_USER',
    'EFTR_SMTP_PASSWORD', 'EFTR_PUSH_ENABLED', 'CI', 'FLUTTER_SUPPRESS_ANALYTICS')
$previous = @{}
foreach ($name in $variables) { $previous[$name] = [Environment]::GetEnvironmentVariable($name, 'Process') }

function Free-Port {
    $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
    $listener.Start()
    try { $listener.LocalEndpoint.Port } finally { $listener.Stop() }
}
function Start-UiTest($source, $target, $role) {
    $definition = Join-Path $qa "$role.json"
    $command = '"{0}" --no-version-check test integration_test/clinic_devices_test.dart -d {1} --dart-define-from-file="{2}" --reporter expanded' -f $flutter, $target, $definition
    Start-Process -FilePath $env:ComSpec -ArgumentList @('/d', '/s', '/c', ('"' + $command + '"')) `
        -WorkingDirectory (Join-Path $source 'apps/eftr') -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput (Join-Path $qa "$role.log") -RedirectStandardError (Join-Path $qa "$role-error.log")
}

try {
    $dbPort = Free-Port
    $password = [guid]::NewGuid().ToString('N')
    Set-Content -LiteralPath $passwordFile -NoNewline -Value $password
    & "$PostgresBin/initdb.exe" -D $dbData -U eftr_qa --auth=scram-sha-256 "--pwfile=$passwordFile" -E UTF8 --no-locale | Out-Null
    if ($LASTEXITCODE) { throw 'Kurmaca PostgreSQL kurulamadı.' }
    Remove-Item -LiteralPath $passwordFile
    & "$PostgresBin/pg_ctl.exe" -D $dbData -o "-h 127.0.0.1 -p $dbPort" -l "$qa/pg.log" -w start
    if ($LASTEXITCODE) { throw 'Kurmaca PostgreSQL başlatılamadı.' }
    $dbStarted = $true
    $port = Free-Port
    $env:EFTR_MODE = 'production'
    $env:EFTR_DATABASE_URL = "postgresql+psycopg://eftr_qa:${password}@127.0.0.1:${dbPort}/postgres"
    $env:EFTR_DATA_DIR = Join-Path $qa 'service'
    $env:EFTR_PUBLIC_URL = "https://127.0.0.1:$port"
    $env:EFTR_SMTP_HOST = '127.0.0.1'
    $env:EFTR_SMTP_FROM = 'eftr-kabul@example.com'
    $env:EFTR_SMTP_PORT = '465'
    $env:EFTR_SMTP_USER = $env:EFTR_SMTP_PASSWORD = ''
    $env:EFTR_PUSH_ENABLED = '0'
    $env:CI = 'true'
    $env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
    & $OpenSsl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -keyout $key -out $cert -days 1 -subj '/CN=E-FTR test' -addext 'subjectAltName=IP:127.0.0.1'
    if ($LASTEXITCODE) { throw 'Geçici TLS sertifikası üretilemedi.' }
    Push-Location $apiDirectory
    try {
        & $python -m eftr.cli migrate
        if ($LASTEXITCODE) { throw 'Şema kurulamadı.' }
        & $python -m eftr.cli create-clinic --specialty physiotherapy --name 'Kurmaca cihaz kabulü' --email 'eftr-kabul-cihaz@example.com' --output $invite
        if ($LASTEXITCODE) { throw 'Kurmaca klinik kurulamadı.' }
    } finally { Pop-Location }
    $apiProcess = Start-Process -FilePath $python -ArgumentList @('-m','uvicorn','eftr.app:create_app','--factory','--host','127.0.0.1','--port',"$port",'--ssl-certfile',"`"$cert`"",'--ssl-keyfile',"`"$key`"",'--no-access-log','--timeout-keep-alive','30') `
        -WorkingDirectory $apiDirectory -WindowStyle Hidden -PassThru -RedirectStandardError "$qa/api-error.log" -RedirectStandardOutput "$qa/api.log"
    for ($attempt=0; $attempt -lt 40; $attempt++) {
        if ($apiProcess.HasExited) { throw 'Kurmaca servis durdu.' }
        if ((Get-Content "$qa/api-error.log" -Raw) -match 'Uvicorn running') { break }
        Start-Sleep -Milliseconds 300
    }
    & $python "$PSScriptRoot/test_clinic_service.py" --url $env:EFTR_PUBLIC_URL --invite $invite --ca-file $cert --device-fixtures $qa
    if ($LASTEXITCODE) { throw 'Cihaz test dosyaları üretilemedi.' }

    $archive = Join-Path $qa 'source.zip'
    & git -C $repoDirectory archive --format=zip "--output=$archive" HEAD apps/eftr packages
    if ($LASTEXITCODE) { throw 'Kayıtlı uygulama kaynakları alınamadı.' }
    foreach ($source in @($desktopSource, $mobileSource)) {
        Expand-Archive -LiteralPath $archive -DestinationPath $source
        Push-Location (Join-Path $source 'apps/eftr')
        try {
            & $flutter --no-version-check pub get --enforce-lockfile
            if ($LASTEXITCODE) { throw 'Flutter bağımlılıkları kurulamadı.' }
        } finally { Pop-Location }
    }
    $avdData = Join-Path $qa 'avd'
    New-Item -ItemType Directory -Path $avdData | Out-Null
    $emulatorProcess = Start-Process -FilePath $emulator -ArgumentList @('-avd',$Avd,'-port',"$EmulatorPort",'-no-window','-no-audio','-no-snapshot','-read-only','-datadir',"`"$avdData`"",'-data',"`"$avdData/userdata.img`"",'-gpu','swiftshader_indirect') `
        -WindowStyle Hidden -PassThru -RedirectStandardError "$qa/emulator-error.log" -RedirectStandardOutput "$qa/emulator.log"
    $booted = $false
    for ($attempt=0; $attempt -lt 85; $attempt++) {
        if ($emulatorProcess.HasExited) { throw 'Android emülatörü başlatılamadı.' }
        if ((& $adb -s $device shell getprop sys.boot_completed 2>$null) -match '^1') {
            $booted = $true
            break
        }
        Start-Sleep -Seconds 3
    }
    if (!$booted) { throw 'Android emülatörü zamanında açılmadı.' }
    & $adb -s $device reverse "tcp:$port" "tcp:$port"
    if ($LASTEXITCODE) { throw 'Android test servisine bağlanamadı.' }
    $desktopProcess = Start-UiTest $desktopSource 'windows' 'expert'
    $mobileProcess = Start-UiTest $mobileSource $device 'patient'
    $deadline = (Get-Date).AddMinutes(22)
    while ((!$desktopProcess.HasExited -or !$mobileProcess.HasExited) -and (Get-Date) -lt $deadline) {
        if (($desktopProcess.HasExited -and $desktopProcess.ExitCode) -or ($mobileProcess.HasExited -and $mobileProcess.ExitCode)) { break }
        Start-Sleep -Seconds 10
    }
    if (!$desktopProcess.HasExited -or !$mobileProcess.HasExited -or $desktopProcess.ExitCode -or $mobileProcess.ExitCode) {
        throw "İki cihaz kabul testi tamamlanamadı. Test günlükleri: $qa"
    }
    Write-Host 'Windows ve Android cihazlarında katılım, onay ve iki yönlü mesaj teslimi doğrulandı.'
} finally {
    foreach ($testProcess in @($desktopProcess, $mobileProcess)) {
        if ($testProcess -and !$testProcess.HasExited) { & taskkill /PID $testProcess.Id /T /F | Out-Null }
    }
    if ($emulatorProcess -and !$emulatorProcess.HasExited) { & $adb -s $device emu kill 2>$null | Out-Null }
    if ($apiProcess -and !$apiProcess.HasExited) { Stop-Process -Id $apiProcess.Id }
    if ($dbStarted) { & "$PostgresBin/pg_ctl.exe" -D $dbData -m fast -w stop }
    foreach ($file in @($passwordFile, $key, $invite, "$qa/expert.json", "$qa/patient.json")) {
        if (Test-Path -LiteralPath $file -PathType Leaf) { Remove-Item -LiteralPath $file }
    }
    foreach ($name in $variables) { [Environment]::SetEnvironmentVariable($name, $previous[$name], 'Process') }
}
