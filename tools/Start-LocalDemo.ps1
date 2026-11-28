$ErrorActionPreference = 'Stop'
$repoDirectory = Split-Path -Parent $PSScriptRoot
$pythonPath = Join-Path $repoDirectory 'services/api/.venv/Scripts/python.exe'
& $pythonPath (Join-Path $PSScriptRoot 'start_local_demo.py')
exit $LASTEXITCODE
