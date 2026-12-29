@echo off
rem Usage: build.cmd <path to VISE source> <output folder>
setlocal
set "SRC=%~dp0"
set "VISE=%~f1"
set "OUT=%~f2"
call "C:\Program Files\Microsoft Visual Studio\18\Community\VC\Auxiliary\Build\vcvars64.bat" >nul || exit /b 1
if not exist "%OUT%\plugins" mkdir "%OUT%\plugins"
cd /d "%OUT%" || exit /b 1
set "FLAGS=/nologo /std:c++20 /O2 /MT /EHsc /W4 /WX /permissive- /utf-8 /DNOMINMAX /I"%VISE%\sdk\include""
cl %FLAGS% /LD "%SRC%src\atm_mod.cpp" /Fo:plugin.obj /Fe:plugins\atm-mod.asi /link /IMPLIB:plugin.lib || exit /b 1
cl %FLAGS% "%SRC%tests\test.cpp" /Fe:test.exe || exit /b 1
.\test.exe || exit /b 1
.\test.exe takeover || exit /b 1
.\test.exe takeover blind || exit /b 1
.\test.exe takeover half
exit /b %errorlevel%
