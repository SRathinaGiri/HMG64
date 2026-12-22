/*
 * Unit test for the IDE's file saving (HMG5 5.3, IDE ide_save.prg).
 * Every refusal is made for real in a temporary folder: a read-only file, a missing folder,
 * a file held open by another handle, a folder in place of the file.
 */
#include "hmg.ch"
#include "fileio.ch"

STATIC s_nPass := 0, s_nFail := 0

FUNCTION Main()
   LOCAL cDir, cFile, cWhy, cBytes, hHold, lOk

   ErrorBlock( {| e | OutStd( "idesave: RUNTIME ERROR " + e:subsystem + "/" + hb_ntos( e:subCode ) + " " + ;
                              e:description + " in " + ProcName( 2 ) + "(" + hb_ntos( ProcLine( 2 ) ) + ")" + hb_eol() ), ;
                      ExitProcess( 2 ) } )

   cDir := hb_DirSepAdd( hb_DirTemp() ) + "hmg5_idesave_" + hb_ntos( hb_RandomInt( 100000, 999999 ) ) + hb_ps()
   hb_DirBuild( cDir )

   // --- saved -------------------------------------------------------------------------------
   cFile := cDir + "Main.fmg"
   cBytes := "DEFINE WINDOW TEMPLATE" + EOL() + "  ? " + Chr( 0xC3 ) + Chr( 0xA9 ) + Chr( 0 ) + Chr( 255 ) + EOL() + "END WINDOW" + EOL()
   Check( "a new file is saved", IDE_SaveText( cFile, cBytes, @cWhy ) .AND. Empty( cWhy ) )
   Check( "the bytes are written unchanged (UTF-8, NUL, 0xFF, CR LF)", hb_MemoRead( cFile ) == cBytes )
   Check( "a shorter text replaces a longer file", IDE_SaveText( cFile, "x", @cWhy ) .AND. hb_MemoRead( cFile ) == "x" )
   Check( "an empty text gives an empty file", IDE_SaveText( cFile, "", @cWhy ) .AND. hb_vfExists( cFile ) .AND. hb_BLen( hb_MemoRead( cFile ) ) == 0 )
   Check( "a name with spaces is saved", IDE_SaveText( cDir + "My Form.fmg", "ok", @cWhy ) .AND. hb_MemoRead( cDir + "My Form.fmg" ) == "ok" )

   // --- read-only file: refused, the file is unchanged -----------------------------------
   cFile := cDir + "ReadOnly.fmg"
   hb_MemoWrit( cFile, "old" )
   hb_vfAttrSet( cFile, HB_FA_READONLY )
   lOk := IDE_SaveText( cFile, "new", @cWhy )
   Check( "a read-only file is refused (" + cWhy + ")", ! lOk .AND. "read-only" $ cWhy )
   Check( "the read-only file keeps its text", hb_MemoRead( cFile ) == "old" )
   hb_vfAttrSet( cFile, HB_FA_NORMAL )

   // --- missing folder ----------------------------------------------------------------------
   lOk := IDE_SaveText( cDir + "NoSuchFolder" + hb_ps() + "Main.fmg", "x", @cWhy )
   Check( "a missing folder is refused (" + cWhy + ")", ! lOk .AND. "does not exist" $ cWhy .AND. "NoSuchFolder" $ cWhy )

   // --- file open in another program (held with deny-write) -----------------------------
   cFile := cDir + "Open.prg"
   hb_MemoWrit( cFile, "kept" )
   hHold := hb_vfOpen( cFile, FO_READ + FO_EXCLUSIVE )
   Check( "the test holds the file open", hHold != NIL )
   lOk := IDE_SaveText( cFile, "new", @cWhy )
   Check( "a file open elsewhere is refused (" + cWhy + ")", ! lOk .AND. "Another program" $ cWhy )
   hb_vfClose( hHold )
   Check( "the file held open keeps its text", hb_MemoRead( cFile ) == "kept" )
   Check( "saved once the other program lets go", IDE_SaveText( cFile, "new", @cWhy ) .AND. hb_MemoRead( cFile ) == "new" )

   // --- a folder where the file should be ------------------------------------------------
   hb_DirBuild( cDir + "Form.fmg" )
   lOk := IDE_SaveText( cDir + "Form.fmg", "x", @cWhy )
   Check( "a folder of that name is refused (" + cWhy + ")", ! lOk .AND. "refused" $ cWhy )

   // --- bad arguments and the words for other codes ---------------------------------------
   Check( "no file name", ! IDE_SaveText( "", "x", @cWhy ) .AND. "No file name" $ cWhy )
   Check( "NIL text saves an empty file", IDE_SaveText( cDir + "nil.txt", NIL, @cWhy ) .AND. hb_vfExists( cDir + "nil.txt" ) )
   Check( "disk full in words", IDE_SaveWhy( 112, "x" ) == "The disk is full." )
   Check( "an unknown code is named", IDE_SaveWhy( 9999, "x" ) == "Windows error 9999." )

   hb_vfAttrSet( cDir + "ReadOnly.fmg", HB_FA_NORMAL )
   AEval( hb_vfDirectory( cDir + "*.*" ), {| a | FErase( cDir + a[ 1 ] ) } )
   hb_DirDelete( cDir + "Form.fmg" )
   hb_DirDelete( cDir )

   OutStd( "idesave: PASS=" + hb_ntos( s_nPass ) + " FAIL=" + hb_ntos( s_nFail ) + hb_eol() )
   ExitProcess( iif( s_nFail == 0, 0, 1 ) )
RETURN NIL

STATIC FUNCTION EOL()
RETURN Chr( 13 ) + Chr( 10 )

STATIC PROCEDURE Check( cName, lOk )
   IF lOk
      s_nPass++
   ELSE
      s_nFail++
      OutStd( "idesave: FAIL " + cName + hb_eol() )
   ENDIF
RETURN
