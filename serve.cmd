@echo off
setlocal
cd /d "%~dp0"

rem The sourcemap watcher below starts this same script with this argument, in the background.
if "%~1"==":sourcemap_watch" goto sourcemap_watch

rem Clean full build, so every start begins from fresh output.
if exist dist rmdir /s /q dist
if exist .larvae\build-cache.json del /q .larvae\build-cache.json

call larvae process
if errorlevel 1 (
    echo [serve] larvae process failed. Fix the error above and run again.
    pause
    exit /b 1
)

rem Write sourcemap.json for the Luau language server now, then keep it up to date in the background of this window: the watcher rewrites it on every save. It maps the source in src, not the Larvae build, because the editor works on the source files.
rojo sourcemap default.project.json -o sourcemap.json >nul
if errorlevel 1 echo [serve] Could not write sourcemap.json. The editor keeps the old one.
start "" /b cmd /c ""%~f0" :sourcemap_watch"

rem The Larvae watcher rewrites dist as the source changes. Let it finish its first pass before Rojo reads dist.
start "" /b larvae process --watch
%SystemRoot%\System32\ping.exe -n 3 127.0.0.1 >nul

rem Rojo can crash when many files change at once, so a crash starts it again. Ctrl-C (exit code -1073741510) and a normal exit stop it. Studio reconnects through the Rojo plugin. A run that keeps crashing stops after 10 restarts.
set /a restarts=0

:run_rojo
rojo serve serve.project.json
set result=%errorlevel%

if %result% equ 0 goto stopped
if %result% equ -1073741510 goto stopped

set /a restarts+=1

if %restarts% gtr 10 (
    echo [serve] Rojo crashed more than 10 times, so it is not started again.
    goto stopped
)

echo [serve] Rojo stopped with exit code %result%. Starting it again in 2 seconds ^(restart %restarts% of 10^).
%SystemRoot%\System32\ping.exe -n 3 127.0.0.1 >nul
goto run_rojo

:stopped
rem The watchers share this window, so closing the window (or Ctrl-C) stops them too. Stay open so a Rojo error stays readable.
echo [serve] Rojo stopped. Close this window to stop the Larvae and sourcemap watchers.
pause
exit /b 0

rem Runs in the background (see the top of this file). A crash starts the watcher again, up to 10 times. Its normal output is hidden, and its errors still show.
:sourcemap_watch
set /a map_restarts=0

:run_sourcemap
rojo sourcemap default.project.json -o sourcemap.json --watch >nul
set map_result=%errorlevel%

if %map_result% equ 0 exit /b 0
if %map_result% equ -1073741510 exit /b 0

set /a map_restarts+=1

if %map_restarts% gtr 10 (
    echo [serve] The sourcemap watcher crashed more than 10 times, so it is not started again. Run sourcemap.cmd by hand.
    exit /b 1
)

echo [serve] The sourcemap watcher stopped with exit code %map_result%. Starting it again in 2 seconds ^(restart %map_restarts% of 10^).
%SystemRoot%\System32\ping.exe -n 3 127.0.0.1 >nul
goto run_sourcemap
