/*
 * PostgreSQL (HMG5 5.3): Harbour's hbpgsql built by SOURCE\HMGSQL\build-pgsql.ps1, and HMG's own
 * bridge (hmgpgsql). tests\pgsql\run.ps1 starts a temporary server and passes its port.
 */
#include "hmg.ch"

STATIC s_nPass := 0, s_nFail := 0

FUNCTION Main( cPort )
   LOCAL nPort := Val( cPort ), o, q, r, a, dbo, cName := "O'Brien " + Chr( 195 ) + Chr( 169 )

   SET DATE ANSI
   SET CENTURY ON
   ErrorBlock( {| e | OutStd( "pgsql: RUNTIME ERROR " + e:subsystem + "/" + hb_ntos( e:subCode ) + " " + e:description + " " + ;
                              hb_CStr( e:operation ) + " in " + ProcName( 2 ) + "(" + hb_ntos( ProcLine( 2 ) ) + ")" + hb_eol() ), ExitProcess( 2 ) } )

   // --- hbpgsql -----------------------------------------------------------------------------
   o := TPQServer():New( "127.0.0.1", "postgres", "postgres", "wrong", nPort )
   Check( "a wrong password is refused", o:NetErr() .AND. "password" $ o:ErrorMsg() )
   o := TPQServer():New( "127.0.0.1", "postgres", "postgres", "1234", nPort )
   Check( "connects (" + hb_CStr( o:ErrorMsg() ) + ")", ! o:NetErr() )
   o:Query( "SET client_encoding = 'UTF8'" )
   Check( "no table yet", ! o:TableExists( "t1" ) )
   q := o:Query( "CREATE TABLE t1 ( code integer PRIMARY KEY, name varchar(40), salary numeric(12,2), d date, ok boolean )" )
   Check( "creates a table (" + hb_CStr( q:ErrorMsg() ) + ")", ! q:NetErr() .AND. o:TableExists( "t1" ) )
   q := o:Query( "INSERT INTO t1 VALUES ( 1, '" + StrTran( cName, "'", "''" ) + "', 1234567.89, '2026-04-01', true ), ( 2, 'Two', -0.05, NULL, false )" )
   Check( "inserts rows", ! q:NetErr() )
   q := o:Query( "INSERT INTO t1 VALUES ( 1, 'again', 0, NULL, true )" )
   Check( "an error is reported in words", q:NetErr() .AND. "duplicate key" $ q:ErrorMsg() )
   q := o:Query( "SELECT * FROM t1 ORDER BY code" )
   Check( "reads two rows", q:Lastrec() == 2 .AND. q:FCount() == 5 )
   Check( "text, with a quote and UTF-8", AllTrim( q:FieldGet( 2 ) ) == cName )
   Check( "a numeric is exact to the paisa", Str( q:FieldGet( 3 ), 14, 2 ) == "    1234567.89" )
   Check( "a date", DToS( q:FieldGet( 4 ) ) == "20260401" )
   Check( "a boolean", q:FieldGet( 5 ) )
   r := q:GetRow( 1 )
   r:FieldPut( 2, "Changed" )
   Check( "a row is updated", q:Update( r ) )
   q := o:Query( "SELECT name FROM t1 WHERE code = 1" )
   Check( "the update is on the server", AllTrim( q:FieldGet( 1 ) ) == "Changed" )
   o:StartTransaction()
   o:Query( "DELETE FROM t1" )
   o:Rollback()
   q := o:Query( "SELECT count(*) FROM t1" )
   Check( "a rolled back delete changes nothing", q:FieldGet( 1 ) == 2 )

   // --- HMG's bridge: connect2db, sql, miscsql, c2sql, closedb ---------------------------
   dbo := connect2db( "127.0.0.1", "postgres", "1234", "postgres", nPort )
   Check( "bridge: connects", dbo != NIL )
   Check( "bridge: miscsql", miscsql( dbo, "INSERT INTO t1 VALUES ( 3, " + C2SQL( "D'Souza" ) + ", 10.50, " + C2SQL( SToD( "20260331" ) ) + ", true )" ) )
   a := sql( dbo, "SELECT code, name, salary, d, ok FROM t1 WHERE code = 3" )
   Check( "bridge: sql gives typed values (" + hb_ValToExp( a ) + ")", Len( a ) == 1 .AND. a[ 1 ][ 1 ] == 3 .AND. ;
          a[ 1 ][ 2 ] == "D'Souza" .AND. a[ 1 ][ 3 ] == 10.5 .AND. DToS( a[ 1 ][ 4 ] ) == "20260331" .AND. a[ 1 ][ 5 ] == .T. )
   dbo := closedb( dbo )
   hb_gcAll( .T. )
   hb_idleSleep( 0.3 )
   q := o:Query( "SELECT count(*) FROM pg_stat_activity WHERE backend_type = 'client backend'" )
   Check( "bridge: closedb closes the connection (" + hb_ntos( q:FieldGet( 1 ) ) + " open)", q:FieldGet( 1 ) == 1 )
   o:Query( "DROP TABLE t1" )
   o:Destroy()

   OutStd( "pgsql: PASS=" + hb_ntos( s_nPass ) + " FAIL=" + hb_ntos( s_nFail ) + hb_eol() )
   ExitProcess( iif( s_nFail == 0, 0, 1 ) )
RETURN NIL

STATIC PROCEDURE Check( cName, lOk )
   IF HB_ISLOGICAL( lOk ) .AND. lOk
      s_nPass++
   ELSE
      s_nFail++
      OutStd( "pgsql: FAIL " + cName + hb_eol() )
   ENDIF
RETURN
