$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
& "$PSScriptRoot/Start-LocalClinicTest.ps1"
$local = Join-Path $repo '.local/pc-clinic-test'
$running = Get-Content -LiteralPath (Join-Path $local 'running.json') -Raw | ConvertFrom-Json
$endpoint = [uri]$running.endpoint
$exe = Join-Path $local "packages/$($endpoint.Host)/Windows/eftr.exe"
if (!(Test-Path -LiteralPath $exe -PathType Leaf)) {
    throw "Windows test paketi bulunamadı. Önce Build-LocalClinicTest.ps1 -Platform Windows çalıştırın."
}
Start-Process -FilePath $exe -WorkingDirectory (Split-Path -Parent $exe)
