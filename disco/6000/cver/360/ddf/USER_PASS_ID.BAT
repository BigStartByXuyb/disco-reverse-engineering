rem ﾘｽﾄｱ用ﾊﾞｯﾁﾌｧｲﾙ
set FD_BAT_DRV=%1
set FD_BAT_DRV_COM=%2

:start
echo off
cls
echo\
echo\
echo\
echo\
echo\
echo\
echo                Now restore password data...
echo\
echo\
echo\


echo %FD_BAT_DRV_COM%


rem まずHDD内のﾃﾞｰﾀをset
DM 1 S "$ENV_DATA USER_PASS_ID DAT"

rem 次にバックアップ済みのＦＤ内のﾃﾞｰﾀをset
rem DATAディレクトリの存在だけをチェックします。
if not exist %FD_BAT_DRV%DATA goto Data2
if not exist %FD_BAT_DRV%DATA\PASS_ID.DAT goto Data2
ConvertUserLoginData.exe %FD_BAT_DRV%DATA\PASS_ID.DAT
goto Write

:Data2
if not exist %FD_BAT_DRV_COM%DATA goto Error
if not exist %FD_BAT_DRV_COM%DATA\USER_PASS_ID.DAT goto Error
DM 1 S "%FD_BAT_DRV_COM%DATA\USER_PASS_ID.DAT"

:Write
rem 最後に書き込み
DM 1 W "$ENV_DATA USER_PASS_ID DAT $ENV_DDF USER_PASS_ID DDF"

DM 0 S "$ENV_DATA USER_PASS_ID DAT"

rem CLS
ECHO\
ECHO\
ECHO\
ECHO\
ECHO\
ECHO\
ECHO\
ECHO\
ECHO\
ECHO                Restore password data completed.
ECHO\
ECHO                Click the Close button of the window.
ECHO\
ECHO\
PAUSE > NUL
goto end

:Error
ECHO\
ECHO\
ECHO\
ECHO\
ECHO\
ECHO\
ECHO\
ECHO\
ECHO\
ECHO            !!!  ERROR "DATA" directory is not found !!!
ECHO\
ECHO                Click the Close button of the window.
ECHO\
ECHO\
PAUSE > NUL
:end


