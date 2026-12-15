# WASL restore drill / disaster recovery.
# Usage: powershell -File scripts\restore_db.ps1 -File backups\wasl-YYYYMMDD-HHMMSS.dump [-TargetDb vorio_restore_test]
# Default target is a scratch DB so drills never touch production data.
param(
  [Parameter(Mandatory = $true)][string]$File,
  [string]$TargetDb = "vorio_restore_test",
  [string]$DbHost = "127.0.0.1",
  [int]$Port = 5433,
  [string]$User = "vorio"
)
$ErrorActionPreference = "Stop"
$bin = "F:\PostgreSQL\16\bin"
if (-not (Test-Path $File)) { throw "backup file not found: $File" }
$exists = & "$bin\psql.exe" -h $DbHost -p $Port -U $User -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname = '$TargetDb'"
if ($exists -ne "1") {
  & "$bin\createdb.exe" -h $DbHost -p $Port -U $User $TargetDb
  if ($LASTEXITCODE -ne 0) { throw "createdb failed" }
  Write-Output "created database $TargetDb"
}
& "$bin\pg_restore.exe" -h $DbHost -p $Port -U $User -d $TargetDb --clean --if-exists $File
if ($LASTEXITCODE -ne 0) { throw "pg_restore failed with exit code $LASTEXITCODE" }
& "$bin\psql.exe" -h $DbHost -p $Port -U $User -d $TargetDb -c "SELECT (SELECT count(*) FROM users) AS users, (SELECT count(*) FROM products) AS products, (SELECT count(*) FROM orders) AS orders;"
Write-Output "restore complete into $TargetDb"
