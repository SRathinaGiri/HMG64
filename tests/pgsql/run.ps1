# PostgreSQL test: starts a temporary server from a PostgreSQL folder (nothing is installed; it
# listens on this computer only), runs tests\pgsql\pgsql.prg, stops the server and removes its data.
# Needs SOURCE\HMGSQL\build-pgsql.ps1 to have been run, so it is not part of "hmgbuild all".
#   powershell -ExecutionPolicy Bypass -File tests\pgsql\run.ps1 -PgDir "C:\Program Files\PostgreSQL\17"
param([Parameter(Mandatory)] [string] $PgDir, [int] $Port = 54329)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot\..\..").Path
$bin  = Join-Path $PgDir 'bin'
$work = Join-Path ([IO.Path]::GetTempPath()) ('hmg5-pgtest-' + [Guid]::NewGuid().ToString('N'))
$oldPath = $env:PATH
$rc = 1; $started = $false
New-Item -ItemType Directory $work | Out-Null
try {
   $env:PATH = "$bin;$env:PATH"
   # the sample's test password, for a server that exists only while this script runs
   [IO.File]::WriteAllText("$work\pw.txt", '1234')
   $o = cmd /c "`"`"$bin\initdb.exe`" -D `"$work\data`" -U postgres -A scram-sha-256 --pwfile=`"$work\pw.txt`" -E UTF8 --no-locale 2>&1`""
   if ($LASTEXITCODE -ne 0) { throw "initdb failed:`n$($o -join "`n")" }
   $p = Start-Process "$bin\pg_ctl.exe" -ArgumentList "-D `"$work\data`" -l `"$work\server.log`" -o `"-p $Port -h 127.0.0.1`" -w start" -WindowStyle Hidden -PassThru
   if (-not $p.WaitForExit(60000)) { throw 'the server did not start in 60 s' }
   $started = $true
   Push-Location $PSScriptRoot
   try {
      cmd /c "`"`"$root\build64.bat`" /n pgsql.hbp >nul 2>&1`""
      if (Test-Path error.log) { Get-Content error.log; throw 'pgsql.prg did not build: run SOURCE\HMGSQL\build-pgsql.ps1 first' }
      & "$PSScriptRoot\pgsql.exe" $Port | Out-Host
      $rc = $LASTEXITCODE
   } finally { Pop-Location }
} catch { Write-Output "pgsql: ERROR $($_.Exception.Message)" }
finally {
   if ($started) { Start-Process "$bin\pg_ctl.exe" -ArgumentList "-D `"$work\data`" -m fast -w stop" -WindowStyle Hidden -Wait }
   $env:PATH = $oldPath
   Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
}
exit $rc
