
@echo off
rem 
rem   AXPR_UTY.bat  軸パラメータ画面用バッチ
rem 
set COPYCMD=/Y
set ENV_DATA=%2
set HOKAN_DIR=%3

if  "%ENV_DATA%" == ""	set  ENV_DATA=C:\DISCO\6000\CVER\360\DATA\
if "%HOKAN_DIR%" == ""	set HOKAN_DIR=D:\Vmbackup\AxisPara\

if "%1" == "TAIHI" goto taihi
if "%1" == "REN"   goto ren
if "%1" == "TIME"  time < %0 & goto :eof
goto :eof

:taihi
rem 
rem  J_MAIN から 軸パラメータ設定画面(J_AXISPARAM)に入る前に 呼ばれる。
rem 
rem  現在の全軸の現在のパラメータ値を保存しておく。
rem  といっても、DATA\AXIS_PARA.dat を コピーするだけなので、
rem  このバッチを呼ぶ前に %%0 AxisParaRW READ (全軸) して現在の値を取得し、
rem  DmWrite AXIS_PARA DAT して、AXIS_PARA.DAT に保存しておいてください。
rem 
xcopy %ENV_DATA%AXIS_PARA.DAT %HOKAN_DIR%
goto :eof


:ren
rem 
rem  軸パラメータ設定画面(J_AXISPARAM)から抜ける時に 呼ばれる。
rem (実際は抜けるときの確認画面 J_AXISPARAMEND から呼ばれる)
rem 
rem  軸パラメータが変更されていたら、J_AXISPARAMに入ったときのデータと
rem  変更後のデータを保存する。
rem 
rem  保存されたデータは過去20回分だけ残す。
rem 
set datestr=%date:/=%
set datestr=%datestr:~8,4%%datestr:~4,4%
set timestr=%time%
if not "%timestr%" == "" goto filechk
	for /F  "tokens=2,3,4* delims=/ " %%a in ('date /t') do  set datestr=%%c%%a%%b
	for /F  "tokens=5,* delims= " %%a in ('%0 TIME') do  set timestr=%%a
rem ↑この2行は NT 対策。
rem   XP なら %date% や %time% で 日付・時刻を取得できますが、
rem   NTでは取得できないので、date /t の出力を拾います。
rem   さらに、time /t コマンドの出力は 時:分 しかとれないので、
rem   time コマンドを実行して、秒を取得します。が、[ENTER]を押さないと
rem   先に進まないので、[ENTER]をリダイレクトしないといけないのですが、
rem   for の実行コマンドへリダイレクトする方法が思いつかなかったので
rem   本バッチを使って time コマンドの出力を得ています。
rem   
rem   date /t の出力例
rem   Mon 12/15/2014
rem   ~~~ ~~ ~~ ~~~~
rem       a  b  c
rem
rem   time の出力例
rem   The current time is: 16:11:15:.01
rem   ~~~ ~~~~~~~ ~~~~ ~~~ ~~~~~~~~~~~~
rem                        a

:filechk
set timestr=%timestr::=%
set timestr=%timestr:~0,6%
rem
rem  NTのFCは ERRORLEVELを返してくれないので、find をかまします。
rem  第2世代PCには find.exe が無いので、エラーにならないようにします。
rem
for /f %%a in ("FIND.EXE") do set FINDCMD=%%~$PATH:a
if "%FINDCMD%"=="" (
	fc %ENV_DATA%AXIS_PARA.DAT %HOKAN_DIR%AXIS_PARA.DAT > NUL
) else (
	fc %ENV_DATA%AXIS_PARA.DAT %HOKAN_DIR%AXIS_PARA.DAT | find "no differences" > NUL
)
if not "%ERRORLEVEL%" == "1" goto :eof
	for /f "skip=19" %%a in ('dir /b /o-d /a-d %HOKAN_DIR%AXIS_PARA_*_before.dat') do del %HOKAN_DIR%%%a
	for /f "skip=19" %%a in ('dir /b /o-d /a-d %HOKAN_DIR%AXIS_PARA_*_after.dat' ) do del %HOKAN_DIR%%%a

	copy %HOKAN_DIR%AXIS_PARA.DAT  %HOKAN_DIR%AXIS_PARA_%datestr%_%timestr%_before.dat
	copy  %ENV_DATA%AXIS_PARA.DAT  %HOKAN_DIR%AXIS_PARA_%datestr%_%timestr%_after.dat
