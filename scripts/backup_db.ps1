# WASL production backup: pg_dump (custom format) with retention.
# Usage: powershell -File scripts\backup_db.ps1 [-OutDir F:\market-app\backups] [-Keep 14]
param(
  [string]$OutDir = "F:\market-app\backups",
  [int]$Keep = 14,
  [string]$DbHost = "127.0.0.1",
  [int]$Port = 5433,
  [string]$User = "vorio",
  [string]$Database = "vorio"
)
$ErrorActionPreference = "Stop"
$pgDump = "F:\PostgreSQL\16\bin\pg_dump.exe"
if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Force -Path $OutDir | Out-Null }
$stamp = Get-Date -Format "yyyyMMdd-HHmmss"
$file = Join-Path $OutDir "wasl-$stamp.dump"
& $pgDump -h $DbHost -p $Port -U $User -d $Database -Fc -f $file
if ($LASTEXITCODE -ne 0) { throw "pg_dump failed with exit code $LASTEXITCODE" }
$size = (Get-Item $file).Length
Get-ChildItem $OutDir -Filter "wasl-*.dump" | Sort-Object LastWriteTime -Descending | Select-Object -Skip $Keep | Remove-Item -Force
Write-Output "backup written: $file ($size bytes)"
