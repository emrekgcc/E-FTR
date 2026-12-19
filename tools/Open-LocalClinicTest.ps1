$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
& "$PSScriptRoot/Start-LocalClinicTest.ps1"
$local = Join-Path $repo '.local/pc-clinic-test'
$running = Get-Content -LiteralPath (Join-Path $local 'running.json') -Raw | ConvertFrom-Json
$endpoint = [uri]$running.endpoint
$packageDirectory = Join-Path $local "packages/$($endpoint.Host)"
$pointer = Join-Path $packageDirectory 'Windows-current.txt'
$windowsDirectory = 'Windows'
if (Test-Path -LiteralPath $pointer -PathType Leaf) {
    $windowsDirectory = (Get-Content -LiteralPath $pointer -Raw).Trim()
    if ($windowsDirectory -notmatch '^Windows-[a-f0-9]{12}$') { throw 'Windows test paketi sürüm kaydı geçersiz.' }
}
$exe = Join-Path $packageDirectory "$windowsDirectory/eftr.exe"
if (!(Test-Path -LiteralPath $exe -PathType Leaf)) {
    throw "Windows test paketi bulunamadı. Önce Build-LocalClinicTest.ps1 -Platform Windows çalıştırın."
}
Start-Process -FilePath $exe -WorkingDirectory (Split-Path -Parent $exe)
