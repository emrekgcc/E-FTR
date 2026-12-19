param(
    [string]$Domain,
    [switch]$StartServer
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$local = Join-Path $repo '.local/pc-clinic-test'
$config = Join-Path $local 'ngrok.yml'
$ngrok = Join-Path $repo '.local/tools/ngrok/ngrok.exe'
if (!(Test-Path -LiteralPath $ngrok -PathType Leaf)) { throw 'Yerel ngrok aracı bulunamadı.' }
if (!(Test-Path -LiteralPath $local)) {
    New-Item -ItemType Directory -Path $local | Out-Null
    $acl = Get-Acl -LiteralPath $local
    $acl.SetAccessRuleProtection($true, $false)
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent().User
    $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new(
        $identity, 'FullControl', 'ContainerInherit, ObjectInherit', 'None', 'Allow'))
    Set-Acl -LiteralPath $local -AclObject $acl
}
$domainFile = Join-Path $local 'ngrok-domain.txt'
if (!(Test-Path -LiteralPath $domainFile -PathType Leaf)) {
    if ($Domain -notmatch '^[a-z0-9-]+\.ngrok-free\.(dev|app|pizza)$') { throw 'Ngrok panelindeki ücretsiz geliştirme alan adı gerekli.' }
    [IO.File]::WriteAllText($domainFile, $Domain, [Text.UTF8Encoding]::new($false))
}
if (Test-Path -LiteralPath $config) { throw 'Yerel ngrok ayarı zaten var. Mevcut anahtar korunuyor.' }

$entered = Read-Host 'Ngrok panelinden kopyaladığınız Authtoken değerini yapıştırın' -AsSecureString
$pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($entered)
try {
    $token = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer).Trim()
    if ($token -match '^ngrok config add-authtoken\s+["'']?([A-Za-z0-9_-]+)["'']?$') { $token = $Matches[1] }
    if ($token -notmatch '^[A-Za-z0-9_-]{24,256}$') { throw 'Authtoken biçimi geçersiz.' }
    $content = "version: 3`nagent:`n  authtoken: $token`n  web_addr: false`n  remote_management: false`n"
    [IO.File]::WriteAllText($config, $content, [Text.UTF8Encoding]::new($false))
} finally {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer)
    $entered.Dispose()
    $token = $content = $null
}
& $ngrok config check --config $config
if ($LASTEXITCODE) { throw 'Ngrok yapılandırması doğrulanamadı.' }
Write-Host 'Ngrok kimlik bilgisi korunan yerel klasöre kaydedildi.'
if ($StartServer) {
    & "$PSScriptRoot/Start-LocalClinicTest.ps1"
}
