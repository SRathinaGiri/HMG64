# IDE form round-trip test (PHASE4-DESIGN.md section 6, step I2) and the built-in
# editor's self-test (IDE.exe /edtest, section 6.7) and the design-form grid check (/gridtest).
#
# For every form in tests\ide\corpus:
#   1. IDE.exe /roundtrip corpus\X  out\X.1   (open in the designer, generate as File > Save)
#   2. IDE.exe /roundtrip out\X.1   out\X.2   (the IDE's own output must be a fixed point)
#   3. out\X.1 must equal expected\X          (reference output of the baseline IDE)
#
#   run.ps1           run the test (exit code 0 = all passed)
#   run.ps1 -Update   write the current output as the new reference (only after reviewing
#                     the differences: the reference is what keeps forms unchanged)
param([switch]$Update, [string]$Ide = "$PSScriptRoot\..\..\IDE\IDE.exe", [int]$TimeoutSec = 40)

$ErrorActionPreference = 'Stop'
$corpus   = Join-Path $PSScriptRoot 'corpus'
$expected = Join-Path $PSScriptRoot 'expected'
$out      = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\out\ide'))
New-Item -ItemType Directory -Force $out, $expected | Out-Null
$Ide = (Resolve-Path $Ide).Path

function Invoke-RoundTrip([string]$in, [string]$dst) {
   if (Test-Path $dst) { Remove-Item $dst }
   $p = Start-Process $Ide -ArgumentList "/roundtrip `"$in`" `"$dst`"" -WorkingDirectory (Split-Path $Ide) -PassThru
   if (-not $p.WaitForExit($TimeoutSec * 1000)) { $p.Kill(); return "TIMEOUT (a dialog may be open)" }
   if (-not (Test-Path $dst)) { return "no output (exit $($p.ExitCode))" }
   $text = [IO.File]::ReadAllText($dst)
   if ($text.StartsWith('ERROR:')) { return $text.Trim() }
   return $null
}

$pass = 0; $fail = 0; $t0 = Get-Date
foreach ($f in Get-ChildItem $corpus -File | Sort-Object Name) {
   $o1 = Join-Path $out ($f.Name + '.1')
   $o2 = Join-Path $out ($f.Name + '.2')
   $ref = Join-Path $expected $f.Name
   $err = Invoke-RoundTrip $f.FullName $o1
   if (-not $err) { $err = Invoke-RoundTrip $o1 $o2 }
   if (-not $err) {
      $b1 = [IO.File]::ReadAllBytes($o1); $b2 = [IO.File]::ReadAllBytes($o2)
      if ([Convert]::ToBase64String($b1) -ne [Convert]::ToBase64String($b2)) { $err = "second round trip differs (not a fixed point): fc $o1 $o2" }
   }
   if (-not $err) {
      if ($Update) { Copy-Item $o1 $ref -Force }
      elseif (-not (Test-Path $ref)) { $err = "no reference in expected\ (run with -Update after review)" }
      elseif ([Convert]::ToBase64String([IO.File]::ReadAllBytes($ref)) -ne [Convert]::ToBase64String($b1)) { $err = "differs from the reference: fc `"$ref`" `"$o1`"" }
   }
   if ($err) { $fail++; Write-Output "ide-roundtrip: FAIL $($f.Name): $err" } else { $pass++ }
}
# AddControl defaults: one control of every palette type on an empty form (IDE.exe /addall)
$oa = Join-Path $out 'addall.fmg'
$refa = Join-Path $expected 'addall.fmg'
if (Test-Path $oa) { Remove-Item $oa }
$p = Start-Process $Ide -ArgumentList "/addall `"$PSScriptRoot\addall_base.fmg`" `"$oa`"" -WorkingDirectory (Split-Path $Ide) -PassThru
$err = $null
if (-not $p.WaitForExit($TimeoutSec * 1000)) { $p.Kill(); $err = "TIMEOUT (a dialog may be open)" }
elseif (-not (Test-Path $oa)) { $err = "no output" }
elseif ([IO.File]::ReadAllText($oa).StartsWith('ERROR:')) { $err = [IO.File]::ReadAllText($oa).Trim() }
elseif ($Update) { Copy-Item $oa $refa -Force }
elseif (-not (Test-Path $refa)) { $err = "no reference in expected\ (run with -Update after review)" }
elseif ([Convert]::ToBase64String([IO.File]::ReadAllBytes($refa)) -ne [Convert]::ToBase64String([IO.File]::ReadAllBytes($oa))) { $err = "differs from the reference: fc `"$refa`" `"$oa`"" }
if ($err) { $fail++; Write-Output "ide-roundtrip: FAIL addall: $err" } else { $pass++ }

# built-in code editor (PHASE4-DESIGN.md 6.7): IDE.exe /edtest writes one PASS/FAIL line a check
$oe = Join-Path $out 'edtest.txt'
if (Test-Path $oe) { Remove-Item $oe }
$p = Start-Process $Ide -ArgumentList "/edtest `"$oe`"" -WorkingDirectory (Split-Path $Ide) -PassThru
$err = $null
if (-not $p.WaitForExit($TimeoutSec * 1000)) { $p.Kill(); $err = "TIMEOUT (a dialog may be open)" }
elseif (-not (Test-Path $oe)) { $err = "no output" }
else {
   $lines = Get-Content $oe
   $bad = @($lines | Where-Object { $_ -like 'FAIL*' })
   if ($bad.Count -gt 0 -or -not ($lines | Where-Object { $_ -like 'edtest: PASS=*' })) { $err = ($bad -join '; ') }
}
if ($err) { $fail++; Write-Output "ide-roundtrip: FAIL edtest: $err" } else { $pass++ }

# the code editor on its own (HMGEdit.exe): the same self-test, then F5's build on a file with
# an error (must report it at its line) and on a good one (must produce the exe)
$he = Join-Path (Split-Path $Ide) 'HMGEdit.exe'
if (Test-Path $he) {
   $oe = Join-Path $out 'hmgedit-edtest.txt'
   if (Test-Path $oe) { Remove-Item $oe }
   $p = Start-Process $he -ArgumentList "/edtest `"$oe`"" -WorkingDirectory (Split-Path $he) -PassThru
   $err = $null
   if (-not $p.WaitForExit($TimeoutSec * 1000)) { $p.Kill(); $err = "TIMEOUT (a dialog may be open)" }
   elseif (-not (Test-Path $oe)) { $err = "no output" }
   else {
      $lines = Get-Content $oe
      $bad = @($lines | Where-Object { $_ -like 'FAIL*' })
      if ($bad.Count -gt 0 -or -not ($lines | Where-Object { $_ -like 'edtest: PASS=*' })) { $err = ($bad -join '; ') }
   }
   if ($err) { $fail++; Write-Output "ide-roundtrip: FAIL hmgedit edtest: $err" } else { $pass++ }

   $bd = Join-Path $out 'hmgedit build'   # a space: folder names may have them (5.3)
   if (Test-Path $bd) { Remove-Item -Recurse -Force $bd }
   New-Item -ItemType Directory $bd | Out-Null
   [IO.File]::WriteAllText("$bd\good.prg", "#include `"hmg.ch`"`r`nFUNCTION Main()`r`n   ? 1`r`nRETURN NIL`r`n")
   [IO.File]::WriteAllText("$bd\bad.prg", "#include `"hmg.ch`"`r`nFUNCTION Main()`r`n   x := ( 1 +`r`nRETURN NIL`r`n")
   foreach ($c in @(@('good', '^buildtest: OK .*good\.exe'), @('bad', '^buildtest: ERRORS .*bad\.prg", 3\}\}'))) {
      $ob = Join-Path $bd "$($c[0]).txt"
      $p = Start-Process $he -ArgumentList "/buildtest `"$bd\$($c[0]).prg`" `"$ob`"" -WorkingDirectory $bd -PassThru
      $err = $null
      if (-not $p.WaitForExit(180000)) { $p.Kill(); $err = "TIMEOUT" }
      elseif (-not (Test-Path $ob)) { $err = "no output" }
      elseif ((Get-Content $ob -Raw) -notmatch $c[1]) { $err = (Get-Content $ob -Raw).Trim() }
      if ($err) { $fail++; Write-Output "ide-roundtrip: FAIL hmgedit build $($c[0]): $err" } else { $pass++ }
   }
}

# design-form grid after closing and reopening a form: IDE.exe /gridtest <in.fmg> <out.txt>
$og = Join-Path $out 'gridtest.txt'
if (Test-Path $og) { Remove-Item $og }
$p = Start-Process $Ide -ArgumentList "/gridtest `"$PSScriptRoot\addall_base.fmg`" `"$og`"" -WorkingDirectory (Split-Path $Ide) -PassThru
$err = $null
if (-not $p.WaitForExit($TimeoutSec * 1000)) { $p.Kill(); $err = "TIMEOUT (a dialog may be open)" }
elseif (-not (Test-Path $og)) { $err = "no output" }
else {
   $lines = @(Get-Content $og)
   $bad = @($lines | Where-Object { $_ -notlike 'PASS*' })
   if ($bad.Count -gt 0 -or $lines.Count -ne 2) { $err = ($lines -join '; ') }
}
if ($err) { $fail++; Write-Output "ide-roundtrip: FAIL gridtest: $err" } else { $pass++ }

# New Project, both kinds: IDE.exe /newproject <dir\sample.hbp> code|form
#   code: sample.prg is the only module (the main window in code), no .fmg
#   form: Main.Prg loads Main.Fmg
foreach ($kind in 'code', 'form') {
   $dn = Join-Path $out "new project $kind"   # a space in the folder name is fine (5.3)
   if (Test-Path $dn) { Remove-Item $dn -Recurse -Force }
   New-Item -ItemType Directory $dn | Out-Null
   $p = Start-Process $Ide -ArgumentList "/newproject `"$dn\sample.hbp`" $kind" -WorkingDirectory (Split-Path $Ide) -PassThru
   $err = $null
   if (-not $p.WaitForExit($TimeoutSec * 1000)) { $p.Kill(); $err = "TIMEOUT (a dialog may be open)" }
   elseif (-not (Test-Path "$dn\sample.hbp")) { $err = "no sample.hbp" }
   else {
      $mods  = @(Get-Content "$dn\sample.hbp" | Where-Object { $_ -match '\.prg$' })
      $fmgs  = @(Get-ChildItem $dn -Filter *.fmg)
      $files = (Get-ChildItem $dn | ForEach-Object Name) -join ' '
      if ($kind -eq 'code') {
         if ($mods.Count -ne 1 -or $mods[0] -ne 'sample.prg' -or $fmgs.Count -ne 0) { $err = "files: $files; modules: $($mods -join ' ')" }
         elseif ((Get-Content "$dn\sample.prg" -Raw) -notmatch 'DEFINE WINDOW Win_Main') { $err = "sample.prg has no main window in code" }
      } else {
         if ($mods.Count -ne 1 -or $mods[0] -ne 'Main.Prg' -or $fmgs.Count -ne 1) { $err = "files: $files; modules: $($mods -join ' ')" }
         elseif ((Get-Content "$dn\Main.Prg" -Raw) -notmatch 'Load Window Main') { $err = "Main.Prg does not load Main.fmg" }
      }
   }
   if ($err) { $fail++; Write-Output "ide-roundtrip: FAIL newproject $kind`: $err" } else { $pass++ }
}

# folder names with spaces (5.3): F5 on the project made above, with its default .hbc
# (IDE.exe /buildtest <project.hbp>), and build64.bat with a quoted full path first
$dn = Join-Path $out 'new project code'
$prg = "#include `"hmg.ch`"`r`nFUNCTION Main()`r`n   hb_MemoWrit( hb_DirBase() + `"ran.txt`", `"ok`" )`r`n   ExitProcess( 0 )`r`nRETURN NIL`r`n"
if (Test-Path "$dn\sample.hbp") { [IO.File]::WriteAllText("$dn\sample.prg", $prg) }
$p = Start-Process $Ide -ArgumentList "/buildtest `"$dn\sample.hbp`"" -WorkingDirectory (Split-Path $Ide) -PassThru
$err = $null
for ($i = 0; $i -lt $TimeoutSec * 5 -and -not (Test-Path "$dn\ran.txt"); $i++) { Start-Sleep -Milliseconds 200 }
if (-not (Test-Path "$dn\ran.txt")) { $err = "the program was not built and run" }
if (-not $p.HasExited) { $p.Kill() }
if ($err) { $fail++; Write-Output "ide-roundtrip: FAIL build in a folder with spaces: $err" } else { $pass++ }

$b64 = (Resolve-Path "$PSScriptRoot\..\..\build64.bat").Path
$db = Join-Path $out 'build64 full path'
if (Test-Path $db) { Remove-Item $db -Recurse -Force }
New-Item -ItemType Directory $db | Out-Null
[IO.File]::WriteAllText("$db\app.prg", $prg)
$p = Start-Process $b64 -ArgumentList "`"$db\app.prg`"" -WorkingDirectory $db -WindowStyle Hidden -PassThru
$err = $null
if (-not $p.WaitForExit($TimeoutSec * 1000)) { $p.Kill(); $err = "TIMEOUT" }
elseif (-not (Test-Path "$db\ran.txt")) { $err = "the program was not built and run" }
if ($err) { $fail++; Write-Output "ide-roundtrip: FAIL build64 with a quoted path: $err" } else { $pass++ }

# a space in the project's own name is still refused, with a message box
$ds = Join-Path $out 'space in name'
if (Test-Path $ds) { Remove-Item $ds -Recurse -Force }
New-Item -ItemType Directory $ds | Out-Null
$p = Start-Process $Ide -ArgumentList "/newproject `"$ds\my app.hbp`" code" -WorkingDirectory (Split-Path $Ide) -PassThru
$ended = $p.WaitForExit(6000)
if (-not $ended) { $p.Kill() }
if ($ended -or @(Get-ChildItem $ds).Count -ne 0) { $fail++; Write-Output "ide-roundtrip: FAIL 'my app.hbp' was not refused" } else { $pass++ }

# the project's option lines survive Open + Save and reach the build (5.2):
#   IDE.exe /hbptest <dir\opts.hbp> <out.txt>
$dh = Join-Path $out 'hbptest'
if (Test-Path $dh) { Remove-Item $dh -Recurse -Force }
New-Item -ItemType Directory $dh | Out-Null
[IO.File]::WriteAllText("$dh\main.prg", "FUNCTION Main()`r`nRETURN NIL`r`n")
[IO.File]::WriteAllText("$dh\util.prg", "FUNCTION Util()`r`nRETURN NIL`r`n")
[IO.File]::WriteAllText("$dh\opts.hbp", "main.prg`r`n-gc3`r`n# keep me`r`nutil.prg`r`n-lmylib`r`n")
$oh = Join-Path $dh 'build.txt'
$p = Start-Process $Ide -ArgumentList "/hbptest `"$dh\opts.hbp`" `"$oh`"" -WorkingDirectory (Split-Path $Ide) -PassThru
$err = $null
if (-not $p.WaitForExit($TimeoutSec * 1000)) { $p.Kill(); $err = "TIMEOUT (a dialog may be open)" }
elseif (-not (Test-Path $oh)) { $err = "no output" }
else {
   $saved = @(Get-Content "$dh\opts.hbp")
   $build = @(Get-Content $oh)
   foreach ($want in 'main.prg', 'util.prg', '-gc3', '# keep me', '-lmylib') {
      if ($saved -notcontains $want) { $err += "saved .hbp lost '$want'; " }
      if ($build -notcontains $want) { $err += "build lost '$want'; " }
   }
   # each line keeps its place (5.3)
   if (($saved -join ' | ') -cne 'main.prg | -gc3 | # keep me | util.prg | -lmylib') { $err += "lines moved ($($saved -join ' | '))" }
}
if ($err) { $fail++; Write-Output "ide-roundtrip: FAIL hbptest: $err" } else { $pass++ }

# the report preview (5.3): IDE.exe /previewtest <folder>. A preview program that is stopped, and
# a report that does not compile, both end the IDE's wait; until 5.3 the first waited for ever.
$sr = (Resolve-Path "$PSScriptRoot\..\..\SAMPLES\PrintSystem").Path
foreach ($case in 'ended', 'failed') {
   $dp = Join-Path $out "preview $case"
   if (Test-Path $dp) { Remove-Item $dp -Recurse -Force }
   New-Item -ItemType Directory $dp | Out-Null
   Copy-Item "$sr\test.dbf" $dp
   [IO.File]::WriteAllText("$dp\_TempTable.Txt", 'test.dbf')
   if ($case -eq 'ended') { Copy-Item "$sr\test.rmg" "$dp\_TempReport.Rmg" }
   else { [IO.File]::WriteAllText("$dp\_TempReport.Rmg", "DEFINE REPORT TEMPLATE`r`n   BEGIN NONSENSE (`r`n") }
   $p = Start-Process $Ide -ArgumentList "/previewtest `"$dp`"" -WorkingDirectory (Split-Path $Ide) -PassThru
   $err = $null
   if ($case -eq 'ended') {
      $q = $null
      for ($i = 0; $i -lt $TimeoutSec * 5 -and -not $q -and -not $p.HasExited; $i++) {
         Start-Sleep -Milliseconds 200
         $q = Get-Process _PreviewReport -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path.StartsWith($dp) } | Select-Object -First 1
      }
      if (-not $q) { $err = 'the preview program did not start' }
      else {
         Start-Sleep -Seconds 2
         if ($p.HasExited) { $err = 'the IDE did not wait for the open preview' }
         Stop-Process -Id $q.Id -Force
      }
   }
   if (-not $err) {
      if (-not $p.WaitForExit($TimeoutSec * 1000)) { $err = 'TIMEOUT: the IDE still waits' }
      elseif ((Get-Content "$dp\preview.txt" -Raw) -ne $case) { $err = "ended as '$(Get-Content "$dp\preview.txt" -Raw)'" }
   }
   if (-not $p.HasExited) { $p.Kill() }
   if ($err) { $fail++; Write-Output "ide-roundtrip: FAIL preview $($case): $err" } else { $pass++ }
}

# forms with LF-only and CR-only line endings open as the CR+LF ones (5.2): the round trip
# of the first two corpus forms, rewritten with LF and with CR, gives the same reference bytes
foreach ($f in (Get-ChildItem $corpus -File | Sort-Object Name | Select-Object -First 2)) {
   foreach ($eol in @(@('lf', "`n"), @('cr', "`r"))) {
      $src = Join-Path $out ($f.BaseName + '.' + $eol[0] + $f.Extension)
      $txt = [IO.File]::ReadAllText($f.FullName, [Text.Encoding]::GetEncoding(28591)).Replace("`r`n", "`n").Replace("`n", $eol[1])
      [IO.File]::WriteAllText($src, $txt, [Text.Encoding]::GetEncoding(28591))
      $o1 = $src + '.1'
      $err = Invoke-RoundTrip $src $o1
      $ref = Join-Path $expected $f.Name
      if (-not $err -and (Test-Path $ref) -and ([Convert]::ToBase64String([IO.File]::ReadAllBytes($ref)) -ne [Convert]::ToBase64String([IO.File]::ReadAllBytes($o1)))) {
         $err = "differs from the CR+LF reference: fc `"$ref`" `"$o1`""
      }
      if ($err) { $fail++; Write-Output "ide-roundtrip: FAIL $($eol[0])-only $($f.Name): $err" } else { $pass++ }
   }
}

# an LF-only project opens with all its lines and is saved with CR+LF (5.2)
$dl = Join-Path $out 'hbptest_lf'
if (Test-Path $dl) { Remove-Item $dl -Recurse -Force }
New-Item -ItemType Directory $dl | Out-Null
[IO.File]::WriteAllText("$dl\main.prg", "FUNCTION Main()`nRETURN NIL`n")
[IO.File]::WriteAllText("$dl\util.prg", "FUNCTION Util()`nRETURN NIL`n")
[IO.File]::WriteAllText("$dl\lf.hbp", "main.prg`nutil.prg`n-gc3`n")
$ol = Join-Path $dl 'build.txt'
$p = Start-Process $Ide -ArgumentList "/hbptest `"$dl\lf.hbp`" `"$ol`"" -WorkingDirectory (Split-Path $Ide) -PassThru
$err = $null
if (-not $p.WaitForExit($TimeoutSec * 1000)) { $p.Kill(); $err = "TIMEOUT (a dialog may be open: the project was not read)" }
elseif (-not (Test-Path $ol)) { $err = "no output" }
else {
   $raw = [IO.File]::ReadAllText("$dl\lf.hbp")
   if ($raw -ne "main.prg`r`nutil.prg`r`n-gc3`r`n") { $err = "saved as: " + ($raw -replace "`r", '\r' -replace "`n", '\n') }
}
if ($err) { $fail++; Write-Output "ide-roundtrip: FAIL LF-only .hbp: $err" } else { $pass++ }

$secs = [int]((Get-Date) - $t0).TotalSeconds
Write-Output ("ide-roundtrip: PASS={0} FAIL={1} ({2} s){3}" -f $pass, $fail, $secs, $(if ($Update) { ' - references updated' } else { '' }))
exit $(if ($fail -eq 0) { 0 } else { 1 })
