# HMG 5.3 plan

Started 2026/12/22 on `phase4`, after the HMG5 forum thread (viewtopic.php?t=7798) and a
review of danielmaximiliano's IDE changes (github.com/danielmaximiliano/HMG5, 5.2.3/5.2.4).

Done one item at a time, as in 5.2: each item ends with its own tests passing, the whole
suite passing (`hmgbuild all`, `hmgbuild idetest`) and a changelog line. The user tries each
item before the next starts.

Rules, as in 5.0-5.2: programs and projects that worked keep working unchanged, 64-bit,
UNICODE and ANSI library modes both build, no new DLLs to ship.

| # | Item | Kind | Status |
|---|------|------|--------|
| 1 | IDE: say so when a file cannot be saved | IDE fix | done, to be tried |
| 2 | IDE: projects in folders whose names have spaces | IDE | done, to be tried |
| 3 | PostgreSQL: `hbpgsql` for HMG5, optional | library | done, to be tried |
| 4 | IDE: the .hbp's option and comment lines keep their place | IDE fix | done, to be tried |
| 5 | Editor: UTF-16 big-endian and BOM-less UTF-16 files | IDE fix | done, to be tried |
| 6 | IDE: report preview no longer waits for ever | IDE fix | done, to be tried |
| 7 | IDE: the build's compiler warnings (`_IDE_GRIDTESTOUT`) | IDE | done |
| 8 | HTTP: a limit for the whole call, and cut-off answers detected | library fix | done, to be tried |

Not planned, by decision (2026/12/22): forms in subfolders of the project folder, and several
projects in one folder. HMG keeps one project in one folder, so every form in the folder
belongs to that project; a form in a subfolder still works with LOAD WINDOW in code.

## 1. Say so when a file cannot be saved

`SaveString()` ignored the result of `hb_MemoWrit()`: a form saved into a read-only file, a
folder without write permission or a file held open by another program was lost without a
word, and the designer cleared its "modified" flag anyway.

- `IDE_SaveText( cFile, cText, @cWhy )` (IDE `ide_save.prg`, no windows) writes the file and,
  when Windows refuses, says why in words the user can act on: read-only, folder missing,
  no permission, open in another program, disk full, invalid name.
- `SaveString()` shows that in a message box and returns .F.
- The designer keeps the form "modified"; New Form / Module / Include / Report and the
  event code snippet stop instead of listing and opening a file that is not there; the build
  stops instead of building from the old .hbp; SaveProject shows one message, not three.
- Tests: `tests\unit\idesave` (17 checks, each refusal made for real).

## 2. Folders with spaces

`NewProject` refused any path with a space, and the IDE's build command did not quote the
project path. Spaces are now allowed in the folder names; project, module and form names stay
without spaces (no change to how hbmk2 reads the .hbp).

- IDE: New Project checks only the file name; the build command and the file given to an
  external editor are quoted.
- build64.bat: a quoted full path may be the first parameter; the built program is started as
  `.\name.exe`, also where Windows is set not to search the current folder.
- HMG itself still belongs in a folder without spaces (C:\HMG5): build64.bat does not quote
  its own folder.
- Tests: `tests\ide`: New Project, F5 (`IDE.exe /buildtest`), HMGEdit's build and build64 in
  folders with spaces; a space in the project's own name is still refused.

## 3. PostgreSQL

`SAMPLES\HFCL\SQL\POSTGRESQL_1` needs `hbpgsql`, which HMG5 does not ship. The client DLL stays
the user's (no new DLLs shipped with HMG).

- `SOURCE\HMGSQL\build-pgsql.ps1` builds it against the user's own 64-bit libpq and puts it into
  `harbour64\`. The source comes from Harbour at the pinned commit, each file checked by SHA-256
  (`-HarbourSource` takes a local copy instead). Tested with PostgreSQL 17.7 only.
- HMG's bridge `hmgpgsql` called `PQConnect`, `PQclear` and `PQClose`, which Harbour no longer
  has, so no program could link it. Corrected; `dbo := closedb( dbo )` closes the connection.
- The sample is new: its RDD (`pgrdd`) is gone from Harbour.
- Not included: `sddpg`, the driver for Harbour's SQL RDD.
- Tests: `tests\pgsql\run.ps1 -PgDir <folder>` (18 checks, on a temporary server). Not part of
  `hmgbuild all`, since it needs PostgreSQL.

## 4-6. From danielmaximiliano's review

- 4: SaveProject wrote the option and comment lines after the modules. `IDE_HbpMerge()` now
  keeps each line where it was: a removed module loses its own line only, a new one goes after
  the last module, and the main module is always the first .prg. Tests: `tests\unit\buildlog`,
  `tests\ide` (hbptest). Empty lines are still dropped, as before.
- 5: the editor refused UTF-16 BE and BOM-less UTF-16 files ("not a text file"). It now opens
  them and saves them back byte for byte in the same encoding. Without a BOM, two thirds of the
  characters must be ASCII and none a control character, so binary files are still refused.
  Tests: `IDE.exe /edtest`.
- 6: the IDE waited for ever when the preview program could not start or was stopped. The plan
  said "stop after 60 s", but the IDE waits until the preview is *closed*, so that would have cut
  off anyone reading a report. The 60 s are now for the preview to open (the IDE then asks
  whether to keep waiting); once it is open the IDE waits while the preview program runs.
  Tests: `tests\unit\buildlog`, `tests\ide` (`IDE.exe /previewtest`).

## 7. Compiler warnings

`_IDE_GridTestOut` is declared as a MEMVAR where it is created; the IDE's Harbour code compiles
without warnings.

## 8. HTTP: whole-call limit, cut-off answers

From danielmaximiliano's forum post of 2026/12/22; both confirmed in 5.2.2 with a local server.

- `aResult[ 5 ]` is .T. only when the whole answer came (the same position as in Workspace).
- WinHTTP reports a normal end when the server closes before `Content-Length` bytes came, so the
  bytes are counted too: error 12030 "read, 7 of 100 bytes". Not for HEAD, 204, 304 or gzip.
- `nTimeoutMs`, when given, limits the whole call. The request runs asynchronously inside the
  function, so the limit also covers name lookup, redirects and sending. Not given: as before.
- Tests: `tests\unit\http`, 15 new checks, all failing on 5.2.2.
