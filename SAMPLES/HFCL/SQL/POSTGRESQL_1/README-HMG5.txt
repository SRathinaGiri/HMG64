PostgreSQL sample for HMG5
==========================

HMG5 does not bundle PostgreSQL. To build and run this sample:

1. Have a 64-bit PostgreSQL installation (tested with 17.7) on this computer.

2. Once, from the HMG5 folder, build Harbour's PostgreSQL library for it:

      powershell -ExecutionPolicy Bypass -File SOURCE\HMGSQL\build-pgsql.ps1

   If PostgreSQL is not in C:\Program Files\PostgreSQL, add  -PgDir "D:\its\folder"

3. The program needs libpq.dll when it runs: put PostgreSQL's bin folder on the PATH
   (for example C:\Program Files\PostgreSQL\17\bin).

4. Create the database once:  createdb -U postgres hmgdemo

5. Set the server, user and password at the top of demo.prg, then run build.bat

The sample makes a table named hmg_demo if there is none, and adds, changes and deletes its
rows. In your own programs keep the password out of the source code.
