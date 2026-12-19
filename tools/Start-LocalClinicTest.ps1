param(
    [switch]$Stop,
    [ValidateSet('Ngrok', 'Cloudflare', 'LocalhostRun')][string]$TunnelProvider = 'Ngrok'
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$local = Join-Path $repo '.local/pc-clinic-test'
$postgres = Join-Path $repo '.local/qa/postgresql-17.11/runtime/bin'
$python = Join-Path $repo 'services/api/.venv/Scripts/python.exe'
$apiDirectory = Join-Path $repo 'services/api'
$tunnel = Join-Path $repo '.local/tools/cloudflared/cloudflared.exe'
$ngrok = Join-Path $repo '.local/tools/ngrok/ngrok.exe'
$ngrokConfig = Join-Path $local 'ngrok.yml'
$ngrokDomainFile = Join-Path $local 'ngrok-domain.txt'
$firebase = Join-Path $repo '.local/firebase'
$credential = Join-Path $firebase 'secrets/notification-service-account.json'
$stateFile = Join-Path $local 'running.json'
$dbData = Join-Path $local 'pgdata'

function Get-RecordedProcess($record) {
    $process = Get-Process -Id $record.id -ErrorAction SilentlyContinue
    if ($process -and $process.StartTime -and
        ($process.StartTime.ToUniversalTime().Ticks -eq ([DateTimeOffset]$record.started).UtcDateTime.Ticks)) {
        return $process
    }
}
function Stop-RecordedProcess($record) {
    $process = Get-RecordedProcess $record
    if ($process) { & taskkill /PID $process.Id /T /F | Out-Null }
}

if ($Stop) {
    if (!(Test-Path -LiteralPath $stateFile)) { Write-Host 'Kayıtlı test sunucusu çalışmıyor.'; return }
    $running = Get-Content -LiteralPath $stateFile -Raw | ConvertFrom-Json
    foreach ($record in @($running.tunnel, $running.api, $running.push)) {
        if ($record) { Stop-RecordedProcess $record }
    }
    & "$postgres/pg_ctl.exe" -D $dbData -m fast -w stop
    if ($LASTEXITCODE) {
        & "$postgres/pg_ctl.exe" -D $dbData status | Out-Null
        if (!$LASTEXITCODE) { throw 'Test PostgreSQL durdurulamadı.' }
    }
    Remove-Item -LiteralPath $stateFile
    Write-Host 'Test sunucusu durduruldu. Yerel kurmaca kayıtlar korundu.'
    return
}

$tunnelTool = switch ($TunnelProvider) {
    Ngrok { $ngrok }
    Cloudflare { $tunnel }
    LocalhostRun { (Get-Command ssh.exe).Source }
}
if ($TunnelProvider -eq 'Ngrok') {
    foreach ($file in @($ngrokConfig, $ngrokDomainFile)) {
        if (!(Test-Path -LiteralPath $file -PathType Leaf)) { throw "Ücretsiz ngrok ayarı bulunamadı: $file" }
    }
    $ngrokDomain = (Get-Content -LiteralPath $ngrokDomainFile -Raw).Trim()
    if ($ngrokDomain -notmatch '^[a-z0-9-]+\.ngrok-free\.(dev|app|pizza)$') { throw 'Ücretsiz ngrok geliştirme alan adı geçersiz.' }
}
foreach ($file in @($python, "$postgres/initdb.exe", "$postgres/pg_ctl.exe", $tunnelTool, $credential)) {
    if (!(Test-Path -LiteralPath $file -PathType Leaf)) { throw "Yerel araç veya ayar bulunamadı: $file" }
}
if (Test-Path -LiteralPath $stateFile) {
    $running = Get-Content -LiteralPath $stateFile -Raw | ConvertFrom-Json
    try {
        $ready = Invoke-RestMethod -Uri "$($running.endpoint)/ready" -UserAgent 'E-FTR-Clinic-Test/1.0' -TimeoutSec 15
        if ($ready.status -eq 'ready' -and (Get-RecordedProcess $running.tunnel) -and
            (Get-RecordedProcess $running.api) -and (Get-RecordedProcess $running.push)) {
            Write-Host "Test sunucusu açık: $($running.endpoint)"
            return
        }
    } catch { }
    & $PSCommandPath -Stop
    if (Test-Path -LiteralPath $stateFile) { throw 'Önceki test sunucusu kapatılamadı.' }
}
if (!(Test-Path -LiteralPath $local)) {
    New-Item -ItemType Directory -Path $local | Out-Null
    $acl = Get-Acl -LiteralPath $local
    $acl.SetAccessRuleProtection($true, $false)
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent().User
    $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new(
        $identity, 'FullControl', 'ContainerInherit, ObjectInherit', 'None', 'Allow'))
    Set-Acl -LiteralPath $local -AclObject $acl
}

function Free-Port {
    $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
    $listener.Start()
    try { $listener.LocalEndpoint.Port } finally { $listener.Stop() }
}
function Record-Process($process) {
    @{ id = $process.Id; started = $process.StartTime.ToUniversalTime().ToString('o') }
}
function Write-Json($path, $value) {
    [IO.File]::WriteAllText($path, ($value | ConvertTo-Json -Depth 6), [Text.UTF8Encoding]::new($false))
}
function Start-Tunnel($port) {
    if ($TunnelProvider -eq 'Ngrok') {
        $configArgument = '"' + $ngrokConfig + '"'
        $arguments = @('http',"http://127.0.0.1:$port",'--url',"https://$ngrokDomain",
            '--config',$configArgument,'--inspect=false','--log','stdout','--log-format','json')
    } elseif ($TunnelProvider -eq 'Cloudflare') {
        $arguments = @('tunnel','--url',"http://127.0.0.1:$port",'--no-autoupdate','--protocol','http2')
    } else {
        $known = Join-Path $local 'localhost-run-known-hosts'
        $hostKeys = & ssh-keyscan.exe -T 12 -t ed25519 localhost.run 2>$null
        if (!$hostKeys) { throw 'localhost.run sunucu anahtarı alınamadı.' }
        [IO.File]::WriteAllLines($known, [string[]]$hostKeys, [Text.UTF8Encoding]::new($false))
        $fingerprint = & ssh-keygen.exe -lf $known -E sha256
        if ($LASTEXITCODE -or !$fingerprint -or ($fingerprint | Where-Object { $_ -notmatch 'SHA256:pG6qrBxubYfWa1Zadu/V0NUgjEDiBds/7e2xzte/QNM' })) {
            throw 'localhost.run resmi SSH anahtar parmak izi eşleşmedi.'
        }
        $knownArgument = '"' + "UserKnownHostsFile=$known" + '"'
        $arguments = @('-T','-o',$knownArgument,'-o','StrictHostKeyChecking=yes',
            '-o','HostKeyAlgorithms=ssh-ed25519','-o','BatchMode=yes','-o','ServerAliveInterval=30',
            '-o','ExitOnForwardFailure=yes','-R',"80:127.0.0.1:$port",'nokey@localhost.run','--','--inject-http-proxy-headers')
    }
    Start-Process -FilePath $tunnelTool -ArgumentList $arguments -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput "$local/tunnel-output.log" -RedirectStandardError "$local/tunnel.log"
}
function Wait-Ready($endpoint, $process, $tunnelProcess) {
    $deadline = (Get-Date).AddMinutes(5)
    while ((Get-Date) -lt $deadline) {
        if ($process.HasExited) { throw 'E-FTR test API süreci durdu.' }
        if ($tunnelProcess.HasExited) { throw 'Ücretsiz HTTPS tüneli durdu.' }
        try {
            if ((Invoke-RestMethod -Uri "$endpoint/ready" -UserAgent 'E-FTR-Clinic-Test/1.0' -TimeoutSec 5).status -eq 'ready') { return }
        } catch { }
        Start-Sleep -Seconds 4
    }
    throw 'Dış HTTPS hazır denetimi tamamlanamadı.'
}
$authFile = Join-Path $local 'postgres-auth.json'
if (!(Test-Path -LiteralPath $authFile)) {
    Write-Json $authFile @{ admin = [guid]::NewGuid().ToString('N'); app = [guid]::NewGuid().ToString('N') }
}
$auth = Get-Content -LiteralPath $authFile -Raw | ConvertFrom-Json
if ($auth.admin -notmatch '^[a-f0-9]{32}$' -or $auth.app -notmatch '^[a-f0-9]{32}$') { throw 'Yerel PostgreSQL ayarı geçersiz.' }
$dbPort = Free-Port
$apiPort = Free-Port
$pwFile = Join-Path $local 'initpw'
$cloudProcess = $apiProcess = $pushProcess = $null
$started = $false
$ready = $false
$variables = @('PGPASSWORD','PYTHONPATH','EFTR_TEST_DB_PORT','EFTR_TEST_DB_APP_PASSWORD','EFTR_MODE','EFTR_DATABASE_URL','EFTR_DATA_DIR','EFTR_TEST_MAIL_DIR',
    'EFTR_PUBLIC_URL','EFTR_PUSH_ENABLED','EFTR_FCM_PROJECT','GOOGLE_APPLICATION_CREDENTIALS')
$previous = @{}
foreach ($name in $variables) { $previous[$name] = [Environment]::GetEnvironmentVariable($name, 'Process') }

try {
    if (!(Test-Path -LiteralPath (Join-Path $dbData 'PG_VERSION'))) {
        [IO.File]::WriteAllText($pwFile, $auth.admin)
        & "$postgres/initdb.exe" -D $dbData -U eftr_admin --auth=scram-sha-256 "--pwfile=$pwFile" -E UTF8 --no-locale | Out-Null
        if ($LASTEXITCODE) { throw 'Yerel PostgreSQL kurulamadı.' }
        Remove-Item -LiteralPath $pwFile
    }
    & "$postgres/pg_ctl.exe" -D $dbData -o "-h 127.0.0.1 -p $dbPort" -l "$local/postgresql.log" -w start
    if ($LASTEXITCODE) { throw 'Yerel PostgreSQL başlatılamadı.' }
    $started = $true
    $env:PGPASSWORD = $auth.admin
    $env:PYTHONPATH = $apiDirectory
    $env:EFTR_TEST_DB_PORT = "$dbPort"
    $env:EFTR_TEST_DB_APP_PASSWORD = $auth.app
    & $python "$PSScriptRoot/pc_clinic_test.py"
    if ($LASTEXITCODE) { throw 'Uygulama veritabanı veya rolü kurulamadı.' }
    Remove-Item Env:PGPASSWORD
    Remove-Item Env:EFTR_TEST_DB_APP_PASSWORD
    Remove-Item Env:EFTR_TEST_DB_PORT
    $cloudProcess = Start-Tunnel $apiPort
    $endpoint = if ($TunnelProvider -eq 'Ngrok') { "https://$ngrokDomain" } else { $null }
    if (!$endpoint) {
        $endpointPattern = if ($TunnelProvider -eq 'Cloudflare') {
            'https://[a-z0-9-]+\.trycloudflare\.com'
        } else { 'https://(?:[a-z0-9-]+\.)+lhr\.life' }
        for ($attempt=0; $attempt -lt 45; $attempt++) {
            if ($cloudProcess.HasExited) { throw 'Ücretsiz HTTPS tüneli durdu.' }
            $log = (Get-Content -LiteralPath "$local/tunnel.log","$local/tunnel-output.log" -Raw) -join "`n"
            if ($log -match $endpointPattern) { $endpoint = $Matches[0]; break }
            Start-Sleep -Seconds 2
        }
    }
    if (!$endpoint) { throw 'Geçici HTTPS adresi alınamadı.' }

    $env:EFTR_MODE = 'production'
    $env:EFTR_DATABASE_URL = "postgresql+psycopg://eftr_pilot:$($auth.app)@127.0.0.1:${dbPort}/eftr_pilot"
    $env:EFTR_DATA_DIR = Join-Path $local 'data'
    $env:EFTR_TEST_MAIL_DIR = Join-Path $local 'test-mail'
    $env:EFTR_PUBLIC_URL = $endpoint
    $env:EFTR_PUSH_ENABLED = '1'
    $env:EFTR_FCM_PROJECT = (Get-Content -LiteralPath (Join-Path $firebase 'google-services.json') -Raw | ConvertFrom-Json).project_info.project_id
    $env:GOOGLE_APPLICATION_CREDENTIALS = $credential
    Push-Location $apiDirectory
    try {
        & $python -m eftr.cli migrate
        if ($LASTEXITCODE) { throw 'E-FTR şeması kurulamadı.' }
        $invite = Join-Path $local 'test-clinic-invitation.json'
        if (!(Test-Path -LiteralPath $invite)) {
            $email = 'eftr-kabul-' + [guid]::NewGuid().ToString('N').Substring(0,8) + '@example.com'
            & $python -m eftr.cli create-clinic --specialty physiotherapy --name 'Kurmaca FTR test klinigi' --email $email --output $invite
            if ($LASTEXITCODE) { throw 'Kurmaca klinik daveti oluşturulamadı.' }
        }
    } finally { Pop-Location }
    $apiProcess = Start-Process -FilePath $python -ArgumentList @('-m','uvicorn','pc_clinic_test:create_test_app','--factory','--app-dir',"`"$PSScriptRoot`"",'--host','127.0.0.1','--port',"$apiPort",'--proxy-headers','--forwarded-allow-ips','127.0.0.1','--no-access-log','--timeout-keep-alive','30') `
        -WorkingDirectory $apiDirectory -WindowStyle Hidden -PassThru -RedirectStandardOutput "$local/api-output.log" -RedirectStandardError "$local/api.log"
    $pushProcess = Start-Process -FilePath $python -ArgumentList @('-m','eftr.push_worker') `
        -WorkingDirectory $apiDirectory -WindowStyle Hidden -PassThru -RedirectStandardOutput "$local/push-output.log" -RedirectStandardError "$local/push.log"
    Wait-Ready $endpoint $apiProcess $cloudProcess
    if ($pushProcess.HasExited) { throw 'Bildirim teslim süreci çalışmıyor.' }
    Write-Json $stateFile @{ endpoint = $endpoint; provider = $TunnelProvider; databasePort = $dbPort;
        tunnel = (Record-Process $cloudProcess); api = (Record-Process $apiProcess); push = (Record-Process $pushProcess) }
    $ready = $true
    Write-Host "Kurmaca E-FTR test sunucusu hazır: $endpoint"
    Write-Host "Yalnız example.com hesaplarını kullanın. Klinik daveti: $invite"
    if ($TunnelProvider -ne 'Ngrok') { Write-Host 'Geçici adres sunucu kapatıldığında değişebilir.' }
} finally {
    if (Test-Path -LiteralPath $pwFile) { Remove-Item -LiteralPath $pwFile }
    if (!$ready) {
        foreach ($process in @($cloudProcess, $apiProcess, $pushProcess)) {
            if ($process -and !$process.HasExited) { & taskkill /PID $process.Id /T /F | Out-Null }
        }
        if ($started) { & "$postgres/pg_ctl.exe" -D $dbData -m fast -w stop }
    }
    foreach ($name in $variables) { [Environment]::SetEnvironmentVariable($name, $previous[$name], 'Process') }
}
