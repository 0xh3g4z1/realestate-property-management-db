<#
  Creates the RealEstateDB database and loads everything, by running the four SQL scripts in order.
  Usage (PowerShell, from this folder):
      .\setup_database.ps1                          # local SQL Server Express (.\SQLEXPRESS)
      .\setup_database.ps1 -Server "localhost"      # default instance, or any other server name
  Uses Windows Authentication (-E). WARNING: script 01 drops RealEstateDB first if it already exists.
#>
param([string]$Server = '.\SQLEXPRESS')
$ErrorActionPreference = 'Stop'
$sqlcmd = Get-Command sqlcmd -ErrorAction SilentlyContinue
if (-not $sqlcmd) { throw "sqlcmd was not found. Install it with:  winget install sqlcmd   (then open a new PowerShell window)" }
# The sqlcmd that winget installs (go-sqlcmd) cannot always reach a local instance named ".\NAME"
# (it waits for a shared-memory pipe that is often not there), so local names use the named pipe instead.
$target = $Server
if ($Server -match '^(\.|\(local\)|localhost|' + [regex]::Escape($env:COMPUTERNAME) + ')(\\(?<inst>[^\\]+))?$') {
    $inst = $Matches['inst']
    $target = if ($inst -and $inst -ne 'MSSQLSERVER') { "np:\\.\pipe\MSSQL`$$inst\sql\query" } else { 'np:\\.\pipe\sql\query' }
}
$scripts = '01_create_database.sql', '02_sample_data.sql', '03_reports.sql', '04_views_synonyms_security.sql'
foreach ($s in $scripts) {
    $path = Join-Path $PSScriptRoot "sql\$s"
    Write-Host "Running $s ..." -ForegroundColor Cyan
    if ($s -eq '03_reports.sql') {
        # the report queries only need to run without errors here; their output is not shown
        & $sqlcmd.Source -S $target -E -C -b -i $path -o (Join-Path $env:TEMP 'realestate_reports.txt')
    } else {
        & $sqlcmd.Source -S $target -E -C -b -i $path
    }
    if ($LASTEXITCODE -ne 0) { throw "$s failed (exit code $LASTEXITCODE). Fix the error above and run this script again." }
}
Write-Host "Done: RealEstateDB is ready on $Server." -ForegroundColor Green
