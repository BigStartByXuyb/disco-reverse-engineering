ECHO OFF
IF NOT EXIST %1\DISCO GOTO ERR
ATTRIB -R %1\Disco\6000\CVer\360\Sdf\*.*
XCOPY /D /S /I .\SDF\*.SDF %1\Disco\6000\CVer\360\Sdf
XCOPY /D /S /I .\SDF\*.SDS %1\Disco\6000\CVer\360\Sdf
XCOPY /D /S /I .\SDF\*.SDM %1\Disco\6000\CVer\360\Sdf
ATTRIB -R %1\Disco\6000\CVer\360\Sdf\*.*
GOTO END
:ERR
ECHO éÛÇØë§ÇÃPCÇ™Ç›Ç¬Ç©ÇÁÇ»Ç¢ÅB
:END
