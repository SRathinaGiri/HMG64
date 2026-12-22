<#
.SYNOPSIS
  Adds PostgreSQL to HMG5: builds Harbour's hbpgsql library for your PostgreSQL client.

.DESCRIPTION
  HMG5 does not ship it, because it needs the PostgreSQL client (libpq.dll) of your own
  installation. The script
  1. gets the library's source from Harbour, at the commit HMG5's Harbour was built from,
     and checks each file's SHA-256 (or takes them from -HarbourSource, without the internet);
  2. builds it with HMG5's own compilers against your libpq;
  3. puts it into harbour64\, where a project's hbpgsql.hbc line finds it.
  Nothing else on the computer changes, and nothing of PostgreSQL is copied. Re-running is safe.

  Your programs need libpq.dll when they run: add PostgreSQL's bin folder to the PATH, or copy
  libpq.dll and the DLLs it needs next to the program.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File SOURCE\HMGSQL\build-pgsql.ps1
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File SOURCE\HMGSQL\build-pgsql.ps1 -PgDir "D:\pgsql"
#>
[CmdletBinding()]
param(
   # The PostgreSQL folder (64-bit) with bin\libpq.dll and include\libpq-fe.h.
   # Default: the newest one in "C:\Program Files\PostgreSQL".
   [string] $PgDir = '',
   # A copy of Harbour's contrib folder (with hbpgsql) to use instead of downloading.
   [string] $HarbourSource = ''
)

$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue'

# ---- PINS: the Harbour commit in TOOLCHAIN.md; change them together --------------------------
$HbCommit = '694428e1c12f726675b19324d62167fa77d68185'
$Files = [ordered] @{
   'hbpgsql/hbpgsql.h' = '170af75891445753170f02ed699f82bd5eac02457f8886189ee32338a4b87af8'
   'hbpgsql/hbpgsql.hbc' = 'fb63b1c266a4bd140d23f166ced7b4980551226439a9374496583176836a3824'
   'hbpgsql/hbpgsql.hbp' = 'dc5d3b27a4f179172844c6f53bd1453fa7c4bc9f70e65e2776cef8d4bcf78cd9'
   'hbpgsql/hbpgsql.hbx' = '3f7c501ae11b1e6ea5cf5f24f2263e6eca2971e452c6330d7e94594096c3de2b'
   'hbpgsql/postgres.c' = '9a56e1100e4a12bc4fe33c0647689cb5be0c44178a858a5bab609802b45b1f34'
   'hbpgsql/postgres.ch' = 'b7e4efecc251d16aa8197f931bd1710ab384485beaf4db3a7ae95f7ee6df928a'
   'hbpgsql/rddcopy.c' = 'e3750b902543ac6fdb443c460ad928ee4e5d9476466a30d5a96a27107d14423f'
   'hbpgsql/tpostgre.prg' = '60fcadcd28383c7f63f5cb0aa176d788d3fe95ec94eb8e635b9d6f669fc8b62d'
}
# ----------------------------------------------------------------------------------------------

function Step ($msg) { Write-Host "==> $msg" -ForegroundColor Cyan }
function Fail ($msg) { Write-Host "ERROR: $msg" -ForegroundColor Red; exit 1 }

$HmgDir = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path))
$HbDir  = Join-Path $HmgDir 'harbour64'
$HbMk2  = Join-Path $HbDir 'bin\hbmk2.exe'
if (-not (Test-Path $HbMk2)) { Fail "$HbMk2 not found. This script belongs in HMG5's SOURCE\HMGSQL folder." }

if (-not $PgDir) {
   $PgDir = Get-ChildItem (Join-Path $env:ProgramFiles 'PostgreSQL') -Directory -ErrorAction SilentlyContinue |
      Where-Object { $_.Name -match '^\d+$' -and (Test-Path (Join-Path $_.FullName 'include\libpq-fe.h')) } |
      Sort-Object { [int] $_.Name } -Descending | Select-Object -First 1 -ExpandProperty FullName
   if (-not $PgDir) { Fail 'No PostgreSQL found in "C:\Program Files\PostgreSQL". Give its folder with -PgDir.' }
}
$PgDir = [IO.Path]::GetFullPath($PgDir)
$Dll = Join-Path $PgDir 'bin\libpq.dll'
$Inc = Join-Path $PgDir 'include'
foreach ($f in $Dll, (Join-Path $Inc 'libpq-fe.h')) { if (-not (Test-Path $f)) { Fail "$f not found: -PgDir must be a PostgreSQL folder with its bin and include folders." } }
# a 32-bit DLL would only fail later, at link time, with an unclear message
$b = [IO.File]::ReadAllBytes($Dll)
if ([BitConverter]::ToUInt16($b, [BitConverter]::ToInt32($b, 0x3C) + 4) -ne 0x8664) { Fail "$Dll is not 64-bit. HMG5 needs the 64-bit PostgreSQL client." }
Step "PostgreSQL client: $PgDir ($((Get-Item $Dll).VersionInfo.ProductVersion))"

$Work = Join-Path ([IO.Path]::GetTempPath()) ('hmg5-pgsql-' + [Guid]::NewGuid().ToString('N'))
$OldPath = $env:PATH
try {
   # ---- 1. source ----
   if ($HarbourSource) { Step "Harbour source: $HarbourSource" } else { Step "Downloading $($Files.Count) source files from github.com/harbour/core" }
   [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
   foreach ($f in $Files.Keys) {
      $to = Join-Path $Work $f
      New-Item -ItemType Directory -Force (Split-Path -Parent $to) | Out-Null
      if ($HarbourSource) { Copy-Item (Join-Path $HarbourSource $f) $to }
      else { Invoke-WebRequest -UseBasicParsing -Uri "https://raw.githubusercontent.com/harbour/core/$HbCommit/contrib/$f" -OutFile $to }
      if ((Get-FileHash -Algorithm SHA256 $to).Hash -ne $Files[$f]) { Fail "$f is not the file of Harbour commit $HbCommit (SHA-256 differs). Nothing was installed." }
   }

   # ---- 2. build ----
   $env:PATH = (Join-Path $HbDir 'bin') + ';' + (Join-Path $HmgDir 'mingw64\bin') + ';' + $env:PATH
   $env:HB_WITH_PGSQL = $Inc
   $env:HB_COMPILER = 'mingw64'
   $env:HB_PLATFORM = 'win'
   function Hbmk ($dir, $arguments) {
      # cmd /c: under PowerShell 5.1 a native tool's stderr would stop the script
      Push-Location (Join-Path $Work $dir)
      try { $o = cmd /c "`"`"$HbMk2`" $arguments 2>&1`"" ; $rc = $LASTEXITCODE } finally { Pop-Location }
      if ($rc -ne 0) { Write-Host ($o -join "`n"); Fail "Building $dir failed. Nothing was installed." }
   }
   Step 'Building hbpgsql'
   Hbmk 'hbpgsql' '-q hbpgsql.hbp'
   # liblibpq.a: hbmk2 makes this import library from your libpq; hbpgsql.hbc links it as "libpq"
   $Libs = 'hbpgsql\libhbpgsql.a', 'hbpgsql\liblibpq.a'
   foreach ($l in $Libs) { if (-not (Test-Path (Join-Path $Work $l))) { Fail "$l was not built. Nothing was installed." } }

   # ---- 3. install ----
   Step "Installing into $HbDir"
   foreach ($l in $Libs) { Copy-Item (Join-Path $Work $l) (Join-Path $HbDir 'lib\win\mingw64') -Force }
   $To = Join-Path $HbDir 'contrib\hbpgsql'
   New-Item -ItemType Directory -Force $To | Out-Null
   Copy-Item (Join-Path $Work 'hbpgsql\*') $To -Include *.hbc, *.hbx, *.ch -Force
} finally {
   $env:PATH = $OldPath
   if (Test-Path $Work) { Remove-Item $Work -Recurse -Force }
}
Write-Host "PostgreSQL is ready: add the line hbpgsql.hbc to your .hbp." -ForegroundColor Green
Write-Host "Programs need libpq.dll when they run: $(Join-Path $PgDir 'bin') on the PATH, or its DLLs next to the program."
Write-Host "Sample: SAMPLES\HFCL\SQL\POSTGRESQL_1"
