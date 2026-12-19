param(
    [Parameter(Mandatory)][ValidateSet('Android','Windows')][string]$Platform,
    [string]$SourceDirectory
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$local = Join-Path $repo '.local/pc-clinic-test'
$running = Get-Content -LiteralPath (Join-Path $local 'running.json') -Raw | ConvertFrom-Json
$endpoint = [uri]$running.endpoint
if ($endpoint.Scheme -ne 'https' -or $endpoint.AbsolutePath -ne '/' -or $endpoint.Query -or $endpoint.Fragment) {
    throw 'Geçerli kök HTTPS test adresi gerekli.'
}
$packageDirectory = Join-Path $local "packages/$($endpoint.Host)"
$release = if ($Platform -eq 'Windows') {
    Join-Path $packageDirectory ('Windows-' + [guid]::NewGuid().ToString('N').Substring(0,12))
} else {
    Join-Path $packageDirectory 'Android'
}
New-Item -ItemType Directory -Path $release -Force | Out-Null

if (!$SourceDirectory) {
    $checkout = Join-Path $env:TEMP ('eftr-pilot-' + [guid]::NewGuid().ToString('N').Substring(0,8))
    New-Item -ItemType Directory -Path $checkout | Out-Null
    $archive = Join-Path $checkout 'source.zip'
    & git -C $repo archive --format=zip "--output=$archive" HEAD apps/eftr packages
    if ($LASTEXITCODE) { throw 'Sürüm kaynakları alınamadı.' }
    Expand-Archive -LiteralPath $archive -DestinationPath $checkout
    $SourceDirectory = Join-Path $checkout 'apps/eftr'
}
if (!(Test-Path -LiteralPath (Join-Path $SourceDirectory 'pubspec.yaml') -PathType Leaf)) {
    throw 'Flutter derleme kaynağı bulunamadı.'
}

$definitions = @{ FTR_CLINIC_RELEASE = 'true'; API_BASE_URL = $endpoint.GetLeftPart([UriPartial]::Authority) }
$keyProperties = $googleDestination = $null
if ($Platform -eq 'Android') {
    $firebase = Join-Path $repo '.local/firebase/google-services.json'
    $config = Get-Content -LiteralPath $firebase -Raw | ConvertFrom-Json
    $app = $config.client | Where-Object { $_.client_info.android_client_info.package_name -eq 'com.emrekucukgocer.eftr' } | Select-Object -First 1
    if (!$app) { throw 'E-FTR Android bildirimi için Firebase kaydı bulunamadı.' }
    $definitions.EFTR_FCM_PROJECT = $config.project_info.project_id
    $definitions.EFTR_FCM_APP_ID = $app.client_info.mobilesdk_app_id
    $definitions.EFTR_FCM_API_KEY = $app.api_key[0].current_key
    $definitions.EFTR_FCM_SENDER_ID = $config.project_info.project_number
    $signingDirectory = Join-Path $local 'signing'
    New-Item -ItemType Directory -Path $signingDirectory -Force | Out-Null
    $settingsFile = Join-Path $signingDirectory 'test-signing.json'
    $store = Join-Path $signingDirectory 'eftr-local-test.p12'
    if (!(Test-Path -LiteralPath $store) -and !(Test-Path -LiteralPath $settingsFile)) {
        $env:EFTR_LOCAL_TEST_SIGN_PASSWORD = [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')
        try {
            & keytool.exe -genkeypair -alias eftr-local-test -keyalg EC -groupname secp256r1 -validity 730 -keystore $store -storetype PKCS12 -storepass:env EFTR_LOCAL_TEST_SIGN_PASSWORD -keypass:env EFTR_LOCAL_TEST_SIGN_PASSWORD -dname 'CN=E-FTR Local Synthetic Test'
            if ($LASTEXITCODE) { throw 'Yerel Android test anahtarı oluşturulamadı.' }
            $settings = @{ alias = 'eftr-local-test'; password = $env:EFTR_LOCAL_TEST_SIGN_PASSWORD }
            [IO.File]::WriteAllText($settingsFile, ($settings | ConvertTo-Json -Compress), [Text.UTF8Encoding]::new($false))
        } finally { Remove-Item Env:EFTR_LOCAL_TEST_SIGN_PASSWORD -ErrorAction SilentlyContinue }
    }
    $signing = Get-Content -LiteralPath $settingsFile -Raw | ConvertFrom-Json
    if (!(Test-Path -LiteralPath $store -PathType Leaf)) { throw 'Yerel Android test imza anahtarı bulunamadı.' }
    $keyProperties = Join-Path $SourceDirectory 'android/key.properties'
    $googleDestination = Join-Path $SourceDirectory 'android/app/google-services.json'
    foreach ($file in @($keyProperties, $googleDestination)) {
        if (Test-Path -LiteralPath $file) { throw "Mevcut derleme ayarı korunuyor: $file" }
    }
}
$defineFile = Join-Path $local ("build-$Platform-" + [guid]::NewGuid().ToString('N') + '.json')
[IO.File]::WriteAllText($defineFile, ($definitions | ConvertTo-Json -Compress), [Text.UTF8Encoding]::new($false))
$env:CI = 'true'
$env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
try {
    if ($Platform -eq 'Android') {
        Copy-Item -LiteralPath $firebase -Destination $googleDestination
        [IO.File]::WriteAllLines($keyProperties, [string[]]@(
            "storeFile=$($store.Replace('\','/'))", "keyAlias=$($signing.alias)",
            "storePassword=$($signing.password)", "keyPassword=$($signing.password)"
        ))
    }
    Push-Location $SourceDirectory
    try {
        & flutter --no-version-check pub get --enforce-lockfile
        if ($LASTEXITCODE) { throw 'Flutter bağımlılıkları doğrulanamadı.' }
        if ($Platform -eq 'Windows') {
            & flutter --no-version-check build windows --release "--dart-define-from-file=$defineFile"
            if ($LASTEXITCODE) { throw 'Windows test paketi derlenemedi.' }
            Copy-Item 'build/windows/x64/runner/Release/*' $release -Recurse -Force
            if (!(Test-Path -LiteralPath (Join-Path $release 'eftr.exe'))) { throw 'Windows çalıştırılabilir dosyası bulunamadı.' }
            $pointer = Join-Path $packageDirectory 'Windows-current.txt'
            $temporaryPointer = Join-Path $packageDirectory ((Split-Path -Leaf $release) + '.txt')
            $previousPointer = "$temporaryPointer.previous"
            try {
                [IO.File]::WriteAllText($temporaryPointer, (Split-Path -Leaf $release), [Text.UTF8Encoding]::new($false))
                if (Test-Path -LiteralPath $pointer -PathType Leaf) {
                    [IO.File]::Replace($temporaryPointer, $pointer, $previousPointer)
                } else {
                    [IO.File]::Move($temporaryPointer, $pointer)
                }
            } finally {
                if (Test-Path -LiteralPath $temporaryPointer -PathType Leaf) { Remove-Item -LiteralPath $temporaryPointer }
                if (Test-Path -LiteralPath $previousPointer -PathType Leaf) { Remove-Item -LiteralPath $previousPointer }
            }
        } else {
            & flutter --no-version-check build apk --release --split-per-abi --target-platform android-arm64,android-x64 "--dart-define-from-file=$defineFile"
            if ($LASTEXITCODE) { throw 'Android test paketi derlenemedi.' }
            $signer = Join-Path $env:ANDROID_HOME 'build-tools/36.0.0/apksigner.bat'
            foreach ($name in @('app-arm64-v8a-release.apk','app-x86_64-release.apk')) {
                $file = Join-Path 'build/app/outputs/flutter-apk' $name
                & $signer verify $file
                if ($LASTEXITCODE) { throw "APK imzası doğrulanamadı: $name" }
                Copy-Item -LiteralPath $file -Destination (Join-Path $release $name) -Force
            }
        }
    } finally { Pop-Location }
    Write-Host "$Platform test paketi hazır: $release"
} finally {
    foreach ($file in @($defineFile, $keyProperties, $googleDestination)) {
        if ($file -and (Test-Path -LiteralPath $file -PathType Leaf)) { Remove-Item -LiteralPath $file }
    }
}
