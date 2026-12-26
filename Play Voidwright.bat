@echo off
rem Puts Voidwright.exe together from the pieces in "game" the first time, then starts it.
rem GitHub does not take files over 100 MB, so the game comes in pieces.
cd /d "%~dp0"
if exist Voidwright.exe goto play
if not exist game\Voidwright.part4 (
	echo Unpack the whole zip into a folder first, then start this file from there.
	pause
	exit /b 1
)
echo Preparing the game. This happens only once.
copy /b game\Voidwright.part0+game\Voidwright.part1+game\Voidwright.part2+game\Voidwright.part3+game\Voidwright.part4 Voidwright.tmp >nul
if errorlevel 1 goto failed
for %%f in (Voidwright.tmp) do if not "%%~zf"=="366135688" goto failed
ren Voidwright.tmp Voidwright.exe
if not exist Voidwright.exe goto failed
rd /s /q game
:play
start "" Voidwright.exe
exit /b 0
:failed
if exist Voidwright.tmp del Voidwright.tmp
echo The game could not be put together. Check that there is 400 MB of free space, then unpack the zip again.
pause
exit /b 1
