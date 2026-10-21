ECHO Execute bat file name=[%DRIVE%CopyBmpsToUsb]
SET DRIVE_ENV=%1

xcopy /e C:\BMPS  %DRIVE_ENV%\C_BMPS\ /y
xcopy /e D:\BMPS  %DRIVE_ENV%\D_BMPS\ /y

:end

echo Finished.
ECHO ON