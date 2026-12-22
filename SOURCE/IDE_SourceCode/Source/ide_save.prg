/*
 * HMG5 IDE 5.3 - writing the IDE's files, and saying so when Windows refuses.
 *
 * Pure functions (no windows), so tests\unit\idesave checks them directly.
 *
 * Until 5.3 SaveString() called hb_MemoWrit() and ignored its result: a form saved into a
 * read-only file, a folder without write permission or a file held open by another program
 * was lost without a word, and the designer still cleared its "modified" flag.
 *
 *   IDE_SaveText( cFile, cText [, @cWhy] ) -> lSaved
 *       writes cText (bytes, unchanged) into cFile; when it cannot, cWhy says why in words a
 *       user can act on (read-only, folder missing, open in another program, disk full ...)
 *   IDE_SaveWhy( nError, cFile ) -> cWhy     the same words for a Windows / FError() code
 *
 * SaveString() (IDE_SourceCode.prg) shows cWhy in a message box and returns lSaved, so the
 * callers that create a file stop instead of opening a file that is not there.
 */

#include "fileio.ch"

FUNCTION IDE_SaveText( cFile, cText, cWhy )
   LOCAL hFile, nWritten, nErr

   cWhy := ""
   IF ! HB_ISCHAR( cFile ) .OR. Empty( cFile )
      cWhy := "No file name was given."
      RETURN .F.
   ENDIF
   IF ! HB_ISCHAR( cText )
      cText := ""
   ENDIF

   // Checked before opening: Windows reports a read-only file as "access denied", the same
   // code as a folder without permission, and the two need different advice.
   IF hb_vfExists( cFile ) .AND. IsReadOnly( cFile )
      cWhy := "The file is read-only. Clear its Read-only attribute (Properties in Explorer) " + ;
              "or save the project in another folder."
      RETURN .F.
   ENDIF

   hFile := hb_vfOpen( cFile, FO_CREAT + FO_TRUNC + FO_WRITE + FO_DENYWRITE )
   IF hFile == NIL
      cWhy := IDE_SaveWhy( FError(), cFile )
      RETURN .F.
   ENDIF

   nWritten := hb_vfWrite( hFile, cText )
   nErr := FError()
   hb_vfClose( hFile )

   IF nWritten != hb_BLen( cText )
      // the file is now shorter than the text: say so, the user must save again elsewhere
      cWhy := IDE_SaveWhy( iif( nErr == 0, 112, nErr ), cFile ) + ;
              " Only part of the file was written: save again once this is fixed."
      RETURN .F.
   ENDIF
RETURN .T.

/* FError() after hb_vfOpen() gives the Windows error code (winerror.h) */
FUNCTION IDE_SaveWhy( nError, cFile )
   LOCAL cDir := hb_FNameDir( iif( HB_ISCHAR( cFile ), cFile, "" ) )

   SWITCH nError
   CASE 2      // ERROR_FILE_NOT_FOUND
   CASE 3      // ERROR_PATH_NOT_FOUND
      RETURN "The folder " + iif( Empty( cDir ), "", cDir + " " ) + "does not exist."
   CASE 5      // ERROR_ACCESS_DENIED
      RETURN "Windows refused to write the file: you may have no permission to write in this " + ;
             "folder (for example under C:\Program Files), or the name is a folder's."
   CASE 32     // ERROR_SHARING_VIOLATION
   CASE 33     // ERROR_LOCK_VIOLATION
      RETURN "Another program has the file open. Close it there and save again."
   CASE 39     // ERROR_HANDLE_DISK_FULL
   CASE 112    // ERROR_DISK_FULL
      RETURN "The disk is full."
   CASE 19     // ERROR_WRITE_PROTECT
      RETURN "The disk is write-protected."
   CASE 123    // ERROR_INVALID_NAME
      RETURN "The file name is not valid in Windows."
   ENDSWITCH
RETURN "Windows error " + hb_ntos( nError ) + "."

STATIC FUNCTION IsReadOnly( cFile )
   LOCAL nAttr := 0
RETURN hb_vfAttrGet( cFile, @nAttr ) .AND. hb_bitAnd( nAttr, HB_FA_READONLY ) != 0
