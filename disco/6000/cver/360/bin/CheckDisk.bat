ECHO OFF
REM ---------------------------------------------------------
REM [HDDチェック用batファイル]
REM 
REM メンテナンス画面の「ハードディスク」から呼び出される
REM ---------------------------------------------------------
CLS
ECHO\
ECHO\
ECHO Check Disk.  DRIVE=[%1] TYPE=[%2] OS=[%3]

IF %2==NORMAL GOTO CHECK_NORMAL
IF %2==DETAIL GOTO CHECK_DETAIL
GOTO ERROR

:CHECK_NORMAL
ECHO Y | CHKDSK %1 /F
GOTO END

:CHECK_DETAIL
ECHO Y | CHKDSK %1 /F /R
GOTO END

:ERROR
ECHO Parameter is wrong.
GOTO END

:END
ECHO\
ECHO\
ECHO\
IF %1==C: (GOTO END_REBOOT) ELSE (GOTO END_NORMAL)

:END_REBOOT
ECHO Reboot System and Start check disk.
PAUSE > NUL
EXIT

:END_NORMAL
ECHO End check disk. Close this command window.
PAUSE > NUL
EXIT
