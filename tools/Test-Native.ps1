param([ValidateRange(0,45)][int]$ReviewSeconds = 0, [switch]$Scenarios, [switch]$Libraries)
$ErrorActionPreference = 'Stop'
$repoDirectory = Split-Path -Parent $PSScriptRoot
$apiDirectory = Join-Path $repoDirectory 'services/api'
$flutterDirectory = Join-Path $repoDirectory 'apps/eftr'
$pythonPath = Join-Path $apiDirectory '.venv/Scripts/python.exe'
$testDirectory = Join-Path $repoDirectory ('.local/qa/' + [guid]::NewGuid().ToString())
New-Item -ItemType Directory -Path $testDirectory -Force | Out-Null
$accountPath = Join-Path $testDirectory 'accounts.json'
$videoPath = Join-Path $testDirectory 'video-check.mp4'
$previousDataDirectory = $env:EFTR_DATA_DIR
$previousDatabaseUrl = $env:EFTR_DATABASE_URL
$apiProcess = $null
$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
$listener.Start()
$port = $listener.LocalEndpoint.Port
$listener.Stop()
try {
    $env:EFTR_DATA_DIR = Join-Path $testDirectory 'data'
    $env:EFTR_DATABASE_URL = 'sqlite:///' + (Join-Path $testDirectory 'data/eftr.db')
    Push-Location $apiDirectory
    try {
        $seedCommand = if ($Scenarios -or $Libraries) { 'seed-scenarios' } else { 'seed-demo' }
        & $pythonPath -m eftr.cli $seedCommand --output $accountPath
        if ($LASTEXITCODE -ne 0) { throw 'Bağımsız örnek kurulum başarısız.' }
    } finally { Pop-Location }
    & ffmpeg -hide_banner -loglevel error -f lavfi -i 'testsrc2=size=320x180:rate=30' -t 3 -an -c:v libx264 -pix_fmt yuv420p -movflags +faststart -y $videoPath
    if ($LASTEXITCODE -ne 0) { throw 'Teknik test videosu üretilemedi. ffmpeg kurulumunu kontrol edin.' }
    $apiProcess = Start-Process -FilePath $pythonPath -ArgumentList @('-m', 'uvicorn', 'eftr.app:create_app', '--factory', '--host', '127.0.0.1', '--port', "$port", '--no-access-log') -WorkingDirectory $apiDirectory -WindowStyle Hidden -RedirectStandardOutput (Join-Path $testDirectory 'api-out.log') -RedirectStandardError (Join-Path $testDirectory 'api-error.log') -PassThru
    $env:EFTR_DATA_DIR = $previousDataDirectory
    $env:EFTR_DATABASE_URL = $previousDatabaseUrl
    $healthy = $false
    for ($attempt = 0; $attempt -lt 30; $attempt++) {
        Start-Sleep -Milliseconds 250
        if ($apiProcess.HasExited) { throw 'Bağımsız test servisi başlatılamadı.' }
        try {
            $health = Invoke-RestMethod "http://127.0.0.1:$port/health" -TimeoutSec 1
            if ($health.service -eq 'eftr') { $healthy = $true; break }
        } catch { }
    }
    if (!$healthy) { throw 'Bağımsız test servisi yanıt vermedi.' }
    Push-Location $flutterDirectory
    try {
        if ($Libraries) {
            & flutter test integration_test/libraries_test.dart -d windows "--dart-define=API_BASE_URL=http://127.0.0.1:$port" "--dart-define=DEMO_ACCOUNTS_FILE=$accountPath" "--dart-define=REVIEW_SECONDS=$ReviewSeconds"
            if ($LASTEXITCODE -ne 0) { throw 'Hareket ve öğün kütüphanesi akışı başarısız.' }
        } elseif ($Scenarios) {
            & flutter test integration_test/scenarios_test.dart -d windows "--dart-define=API_BASE_URL=http://127.0.0.1:$port" "--dart-define=DEMO_ACCOUNTS_FILE=$accountPath"
            if ($LASTEXITCODE -ne 0) { throw 'Dört hesaplı senaryo testi başarısız.' }
        } else {
        & flutter test integration_test/workflow_test.dart -d windows "--dart-define=API_BASE_URL=http://127.0.0.1:$port" "--dart-define=DEMO_ACCOUNTS_FILE=$accountPath" "--dart-define=REVIEW_SECONDS=$ReviewSeconds"
        if ($LASTEXITCODE -ne 0) { throw 'Uzman/hasta akışı başarısız.' }
        & flutter test integration_test/media_test.dart -d windows "--dart-define=API_BASE_URL=http://127.0.0.1:$port" "--dart-define=DEMO_ACCOUNTS_FILE=$accountPath" "--dart-define=DEMO_VIDEO_FILE=$videoPath"
        if ($LASTEXITCODE -ne 0) { throw 'Video oynatım testi başarısız.' }
        }
    } finally { Pop-Location }
    Write-Host 'Seçilen native kontroller doğrulandı. Günlük geliştirme veritabanı değiştirilmedi.'
} finally {
    $env:EFTR_DATA_DIR = $previousDataDirectory
    $env:EFTR_DATABASE_URL = $previousDatabaseUrl
    if ($null -ne $apiProcess -and !$apiProcess.HasExited) { Stop-Process -Id $apiProcess.Id }
}
