echo off
del	/F /Q C:\DISCO\6000\Cver\360\bin\*.MDB
del	/F /Q C:\DISCO\6000\Cver\360\bin\*.LDB
regedit /s C:\Disco\stdcd\LogErase\logerase.reg


ECHO\
ECHO\
ECHO\
ECHO\
ECHO\
ECHO\
ECHO\
ECHO\
ECHO\
ECHO                Log Deleted.
ECHO\
ECHO                Please restart the machine.
ECHO\
ECHO\
PAUSE > NUL

