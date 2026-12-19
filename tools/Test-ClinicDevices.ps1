param(
    [string]$PostgresBin,
    [string]$OpenSsl = 'C:/Program Files/Git/usr/bin/openssl.exe',
    [string]$Avd = 'Pixel_7',
    [int]$EmulatorPort = 5584,
    [switch]$PhonePush,
    [switch]$FilePush,
    [switch]$ExistingPilot,
    [string]$FirebaseDirectory
)
$ErrorActionPreference = 'Stop'
$repoDirectory = Split-Path -Parent $PSScriptRoot
$apiDirectory = Join-Path $repoDirectory 'services/api'
$python = Join-Path $apiDirectory '.venv/Scripts/python.exe'
$flutter = (Get-Command flutter.bat).Source
if ($FilePush -and !$PhonePush) { throw 'Dosya bildirimi için PhonePush gerekli.' }
if (!$FirebaseDirectory) { $FirebaseDirectory = Join-Path $repoDirectory '.local/firebase' }
if ($PhonePush) {
    $googleConfig = Join-Path $FirebaseDirectory 'google-services.json'
    $credentials = Join-Path $FirebaseDirectory 'secrets/notification-service-account.json'
    foreach ($file in @($googleConfig, $credentials)) {
        if (!(Test-Path -LiteralPath $file -PathType Leaf)) { throw "Gerçek FCM ayarı bulunamadı: $file" }
    }
    $firebase = Get-Content -LiteralPath $googleConfig -Raw | ConvertFrom-Json
    $firebaseApp = $firebase.client | Where-Object { $_.client_info.android_client_info.package_name -eq 'com.emrekucukgocer.eftr' } | Select-Object -First 1
    if (!$firebaseApp) { throw 'E-FTR Android Firebase uygulaması bulunamadı.' }
}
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
$apiProcess = $emulatorProcess = $desktopProcess = $mobileProcess = $pushProcess = $null
$dbStarted = $false
$variables = @('EFTR_MODE', 'EFTR_DATABASE_URL', 'EFTR_DATA_DIR', 'EFTR_PUBLIC_URL',
    'EFTR_SMTP_HOST', 'EFTR_SMTP_PORT', 'EFTR_SMTP_FROM', 'EFTR_SMTP_USER',
    'EFTR_SMTP_PASSWORD', 'EFTR_PUSH_ENABLED', 'EFTR_FCM_PROJECT', 'GOOGLE_APPLICATION_CREDENTIALS',
    'CI', 'FLUTTER_SUPPRESS_ANALYTICS')
$previous = @{}
foreach ($name in $variables) { $previous[$name] = [Environment]::GetEnvironmentVariable($name, 'Process') }

function Free-Port {
    $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
    $listener.Start()
    try { $listener.LocalEndpoint.Port } finally { $listener.Stop() }
}
function Start-UiTest($source, $target, $role) {
    $definition = Join-Path $qa "$role.json"
    $test = if ($PhonePush) { 'phone_push_test.dart' } else { 'clinic_devices_test.dart' }
    $command = '"{0}" --no-version-check test integration_test/{3} -d {1} --dart-define-from-file="{2}" --reporter expanded' -f $flutter, $target, $definition, $test
    Start-Process -FilePath $env:ComSpec -ArgumentList @('/d', '/s', '/c', ('"' + $command + '"')) `
        -WorkingDirectory (Join-Path $source 'apps/eftr') -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput (Join-Path $qa "$role.log") -RedirectStandardError (Join-Path $qa "$role-error.log")
}

try {
    $env:EFTR_MODE = 'production'
    $env:CI = 'true'
    $env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
    $caArguments = @()
    if ($ExistingPilot) {
        $pilot = Join-Path $repoDirectory '.local/pc-clinic-test'
        $running = Get-Content -LiteralPath (Join-Path $pilot 'running.json') -Raw | ConvertFrom-Json
        $auth = Get-Content -LiteralPath (Join-Path $pilot 'postgres-auth.json') -Raw | ConvertFrom-Json
        $env:EFTR_PUBLIC_URL = $running.endpoint
        $env:EFTR_DATABASE_URL = "postgresql+psycopg://eftr_pilot:$($auth.app)@127.0.0.1:$($running.databasePort)/eftr_pilot"
        $env:EFTR_DATA_DIR = Join-Path $pilot 'data'
        $ready = Invoke-RestMethod -Uri "$($running.endpoint)/ready" -UserAgent 'E-FTR-Clinic-Test/1.0' -TimeoutSec 15
        if ($ready.status -ne 'ready') { throw 'Mevcut klinik test sunucusu hazır değil.' }
    } else {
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
        $env:EFTR_DATABASE_URL = "postgresql+psycopg://eftr_qa:${password}@127.0.0.1:${dbPort}/postgres"
        $env:EFTR_DATA_DIR = Join-Path $qa 'service'
        $env:EFTR_PUBLIC_URL = "https://127.0.0.1:$port"
        $env:EFTR_SMTP_HOST = '127.0.0.1'
        $env:EFTR_SMTP_FROM = 'eftr-kabul@example.com'
        $env:EFTR_SMTP_PORT = '465'
        $env:EFTR_SMTP_USER = $env:EFTR_SMTP_PASSWORD = ''
        $env:EFTR_PUSH_ENABLED = '0'
        if ($PhonePush) {
            $env:EFTR_PUSH_ENABLED = '1'
            $env:EFTR_FCM_PROJECT = $firebase.project_info.project_id
            $env:GOOGLE_APPLICATION_CREDENTIALS = $credentials
        }
        & $OpenSsl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -keyout $key -out $cert -days 1 -subj '/CN=E-FTR test' -addext 'subjectAltName=IP:127.0.0.1'
        if ($LASTEXITCODE) { throw 'Geçici TLS sertifikası üretilemedi.' }
        $caArguments = @('--ca-file', $cert)
    }
    Push-Location $apiDirectory
    try {
        if (!$ExistingPilot) {
            & $python -m eftr.cli migrate
            if ($LASTEXITCODE) { throw 'Şema kurulamadı.' }
        }
        $email = 'eftr-kabul-cihaz-' + [guid]::NewGuid().ToString('N').Substring(0,8) + '@example.com'
        & $python -m eftr.cli create-clinic --specialty physiotherapy --name 'Kurmaca cihaz kabulü' --email $email --output $invite
        if ($LASTEXITCODE) { throw 'Kurmaca klinik kurulamadı.' }
    } finally { Pop-Location }
    if (!$ExistingPilot) {
        $apiProcess = Start-Process -FilePath $python -ArgumentList @('-m','uvicorn','eftr.app:create_app','--factory','--host','127.0.0.1','--port',"$port",'--ssl-certfile',"`"$cert`"",'--ssl-keyfile',"`"$key`"",'--no-access-log','--timeout-keep-alive','30') `
            -WorkingDirectory $apiDirectory -WindowStyle Hidden -PassThru -RedirectStandardError "$qa/api-error.log" -RedirectStandardOutput "$qa/api.log"
        for ($attempt=0; $attempt -lt 40; $attempt++) {
            if ($apiProcess.HasExited) { throw 'Kurmaca servis durdu.' }
            if ((Get-Content "$qa/api-error.log" -Raw) -match 'Uvicorn running') { break }
            Start-Sleep -Milliseconds 300
        }
    }
    & $python "$PSScriptRoot/test_clinic_service.py" --url $env:EFTR_PUBLIC_URL --invite $invite @caArguments --device-fixtures $qa
    if ($LASTEXITCODE) { throw 'Cihaz test dosyaları üretilemedi.' }
    if ($PhonePush) {
        & $python "$PSScriptRoot/test_clinic_service.py" --url $env:EFTR_PUBLIC_URL --invite $invite @caArguments --prepare-push $qa
        if ($LASTEXITCODE) { throw 'Kurmaca bildirim hastası kurulamadı.' }
        $definitions = Get-Content "$qa/patient.json" -Raw | ConvertFrom-Json -AsHashtable
        $definitions.EFTR_FCM_PROJECT = $firebase.project_info.project_id
        $definitions.EFTR_FCM_APP_ID = $firebaseApp.client_info.mobilesdk_app_id
        $definitions.EFTR_FCM_API_KEY = $firebaseApp.api_key[0].current_key
        $definitions.EFTR_FCM_SENDER_ID = $firebase.project_info.project_number
        $definitions.CLINIC_TEST_FILE_PUSH = $FilePush.IsPresent.ToString().ToLowerInvariant()
        [IO.File]::WriteAllText("$qa/patient.json", ($definitions | ConvertTo-Json -Compress), [Text.UTF8Encoding]::new($false))
        if (!$ExistingPilot) {
            $pushProcess = Start-Process -FilePath $python -ArgumentList @('-m','eftr.push_worker') `
                -WorkingDirectory $apiDirectory -WindowStyle Hidden -PassThru -RedirectStandardError "$qa/push-error.log" -RedirectStandardOutput "$qa/push.log"
        }
    }

    $archive = Join-Path $qa 'source.zip'
    & git -C $repoDirectory archive --format=zip "--output=$archive" HEAD apps/eftr packages
    if ($LASTEXITCODE) { throw 'Kayıtlı uygulama kaynakları alınamadı.' }
    $sources = if ($PhonePush) { @($mobileSource) } else { @($desktopSource, $mobileSource) }
    foreach ($source in $sources) {
        Expand-Archive -LiteralPath $archive -DestinationPath $source
        if ($PhonePush) { Copy-Item -LiteralPath $googleConfig -Destination "$source/apps/eftr/android/app/google-services.json" }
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
    if (!$ExistingPilot) {
        & $adb -s $device reverse "tcp:$port" "tcp:$port"
        if ($LASTEXITCODE) { throw 'Android test servisine bağlanamadı.' }
    }
    if (!$PhonePush) { $desktopProcess = Start-UiTest $desktopSource 'windows' 'expert' }
    $mobileProcess = Start-UiTest $mobileSource $device 'patient'
    if ($PhonePush) {
        $deadline = (Get-Date).AddMinutes(9)
        $granted = $registered = $false
        while ((Get-Date) -lt $deadline -and !$mobileProcess.HasExited -and ($ExistingPilot -or !$pushProcess.HasExited)) {
            if (!$granted -and ((& $adb -s $device shell pm path com.emrekucukgocer.eftr 2>$null) -match 'package:')) {
                & $adb -s $device shell pm grant com.emrekucukgocer.eftr android.permission.POST_NOTIFICATIONS 2>$null | Out-Null
                $granted = ($LASTEXITCODE -eq 0)
            }
            if ((Get-Content "$qa/patient.log" -Raw) -match 'QA FCM: patient registered') { $registered = $true; break }
            Start-Sleep -Seconds 4
        }
        if (!$registered) { throw "Gerçek Firebase kayıt işlemi tamamlanamadı: $qa" }
        & $adb -s $device shell input keyevent KEYCODE_HOME
        Start-Sleep -Seconds 3
        $activity = (& $adb -s $device shell dumpsys activity activities | Select-String 'topResumedActivity' | Select-Object -First 1).Line
        if ($activity -match 'com.emrekucukgocer.eftr') { throw 'Hasta uygulaması arka plana geçmedi.' }
        $pushArguments = @()
        if ($FilePush) { $pushArguments += '--file-push' }
        & $python "$PSScriptRoot/test_clinic_service.py" --url $env:EFTR_PUBLIC_URL --invite $invite @caArguments --send-push $qa @pushArguments
        if ($LASTEXITCODE) { throw 'Kurmaca uzman iletisi gönderilemedi.' }
        $deadline = (Get-Date).AddMinutes(3)
        $delivered = $false
        while ((Get-Date) -lt $deadline -and ($ExistingPilot -or !$pushProcess.HasExited)) {
            if (((& $adb -s $device shell cmd notification list 2>$null) -join "`n") -match 'com.emrekucukgocer.eftr') {
                $delivered = $true
                break
            }
            Start-Sleep -Seconds 3
        }
        if (!$delivered) { throw "Android sisteminde FCM bildirimi bulunamadı: $qa" }
        & $adb -s $device shell am start -n com.emrekucukgocer.eftr/.MainActivity | Out-Null
        $deadline = (Get-Date).AddMinutes(4)
        while (!$mobileProcess.HasExited -and (Get-Date) -lt $deadline) { Start-Sleep -Seconds 5 }
        if (!$mobileProcess.HasExited -or $mobileProcess.ExitCode) { throw "Bildirim sonrası hasta mesajı doğrulanamadı: $qa" }
        Write-Host 'Gerçek Firebase üzerinden Android arka plan bildirimi ve hasta mesajı doğrulandı.'
        return
    }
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
    foreach ($process in @($pushProcess, $apiProcess)) {
        if ($process -and !$process.HasExited) { & taskkill /PID $process.Id /T /F | Out-Null }
    }
    if ($dbStarted) { & "$PostgresBin/pg_ctl.exe" -D $dbData -m fast -w stop }
    foreach ($file in @($passwordFile, $key, $invite, "$qa/expert.json", "$qa/patient.json")) {
        if (Test-Path -LiteralPath $file -PathType Leaf) { Remove-Item -LiteralPath $file }
    }
    foreach ($name in $variables) { [Environment]::SetEnvironmentVariable($name, $previous[$name], 'Process') }
}
