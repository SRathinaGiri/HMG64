/*
 HMG PostgreSQL Demo
 (c) 2010 Roberto Lopez
 HMG5 5.3: rewritten for Harbour's hbpgsql classes. The first version used an RDD (pgrdd)
 that Harbour does not have any more. See README-HMG5.txt.
*/

#include "hmg.ch"

#define DB_HOST      "127.0.0.1"
#define DB_PORT      5432
#define DB_NAME      "hmgdemo"
#define DB_USER      "postgres"
#define DB_PASSWORD  "1234"

STATIC oServer

FUNCTION Main

   SET DATE FORMAT "dd-mm-yyyy"

   oServer := TPQServer():New( DB_HOST, DB_NAME, DB_USER, DB_PASSWORD, DB_PORT )

   IF oServer:NetErr()
      MsgStop( "Cannot connect to PostgreSQL:" + CRLF + CRLF + oServer:ErrorMsg(), "PostgreSQL Demo" )
      RETURN NIL
   ENDIF

   IF ! CreateTable()
      RETURN NIL
   ENDIF

   DEFINE WINDOW Form_1 ;
      AT 0,0 ;
      WIDTH 700 ;
      HEIGHT 460 ;
      TITLE "PostgreSQL Demo" ;
      MAIN

      @ 10,10 GRID Grid_1 ;
         WIDTH 660 ;
         HEIGHT 350 ;
         HEADERS { "Code", "Name", "Salary", "Creation" } ;
         WIDTHS { 80, 280, 130, 130 } ;
         JUSTIFY { GRID_JTFY_RIGHT, GRID_JTFY_LEFT, GRID_JTFY_RIGHT, GRID_JTFY_LEFT } ;
         ON DBLCLICK ChangeRow()

      @ 375,10  BUTTON Button_1 CAPTION "Add"    ACTION AddRow()
      @ 375,120 BUTTON Button_2 CAPTION "Change" ACTION ChangeRow()
      @ 375,230 BUTTON Button_3 CAPTION "Delete" ACTION DeleteRow()

   END WINDOW

   LoadGrid()

   CENTER WINDOW Form_1
   ACTIVATE WINDOW Form_1

   oServer:Destroy()

RETURN NIL

// a command that returns no rows; shows PostgreSQL's own message when it fails
FUNCTION RunSql( cSql )
   LOCAL oQuery := oServer:Query( cSql )
   LOCAL lOk := ! oQuery:NetErr()
   IF ! lOk
      MsgStop( oQuery:ErrorMsg(), "PostgreSQL Demo" )
   ENDIF
   oQuery:Destroy()
RETURN lOk

// a text value for a command: quotes in it cannot end the text early (SQL injection)
FUNCTION SqlText( cText )
RETURN "'" + StrTran( cText, "'", "''" ) + "'"

FUNCTION CreateTable()
   LOCAL i
   IF oServer:TableExists( "hmg_demo" )
      RETURN .T.
   ENDIF
   IF ! RunSql( "CREATE TABLE hmg_demo ( code serial PRIMARY KEY, name varchar(40) NOT NULL, " + ;
                "salary numeric(12,2) NOT NULL, creation date NOT NULL DEFAULT current_date )" )
      RETURN .F.
   ENDIF
   FOR i := 1 TO 10
      IF ! RunSql( "INSERT INTO hmg_demo ( name, salary ) VALUES ( " + SqlText( "Name " + hb_ntos( i ) ) + ", " + hb_ntos( i * 1000 ) + " )" )
         RETURN .F.
      ENDIF
   NEXT
RETURN .T.

PROCEDURE LoadGrid()
   LOCAL oQuery := oServer:Query( "SELECT code, name, salary, creation FROM hmg_demo ORDER BY code" )
   Form_1.Grid_1.DeleteAllItems
   IF oQuery:NetErr()
      MsgStop( oQuery:ErrorMsg(), "PostgreSQL Demo" )
   ELSE
      DO WHILE ! oQuery:Eof()
         Form_1.Grid_1.AddItem( { hb_ntos( oQuery:FieldGet( 1 ) ), AllTrim( oQuery:FieldGet( 2 ) ), ;
                                  AllTrim( Str( oQuery:FieldGet( 3 ), 14, 2 ) ), DToC( oQuery:FieldGet( 4 ) ) } )
         oQuery:Skip()
      ENDDO
   ENDIF
   oQuery:Destroy()
RETURN

PROCEDURE AddRow()
   LOCAL cName := AllTrim( InputBox( "Name:", "Add" ) )
   IF ! Empty( cName ) .AND. RunSql( "INSERT INTO hmg_demo ( name, salary ) VALUES ( " + SqlText( cName ) + ", 0 )" )
      LoadGrid()
   ENDIF
RETURN

PROCEDURE ChangeRow()
   LOCAL nRow := Form_1.Grid_1.Value, aRow, cSalary
   IF nRow == 0
      RETURN
   ENDIF
   aRow := Form_1.Grid_1.Item( nRow )
   cSalary := AllTrim( InputBox( "Salary of " + aRow[ 2 ] + ":", "Change", aRow[ 3 ] ) )
   IF ! Empty( cSalary ) .AND. RunSql( "UPDATE hmg_demo SET salary = " + SqlText( cSalary ) + " WHERE code = " + aRow[ 1 ] )
      LoadGrid()
      Form_1.Grid_1.Value := nRow
   ENDIF
RETURN

PROCEDURE DeleteRow()
   LOCAL nRow := Form_1.Grid_1.Value, aRow
   IF nRow == 0
      RETURN
   ENDIF
   aRow := Form_1.Grid_1.Item( nRow )
   IF MsgYesNo( "Delete " + aRow[ 2 ] + "?", "PostgreSQL Demo" ) .AND. RunSql( "DELETE FROM hmg_demo WHERE code = " + aRow[ 1 ] )
      LoadGrid()
   ENDIF
RETURN
