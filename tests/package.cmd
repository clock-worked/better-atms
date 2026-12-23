@echo off
rem Usage: package.cmd <path to VISE source> <output folder> <folder with "packages">
setlocal
call "C:\Program Files\Microsoft Visual Studio\18\Community\VC\Auxiliary\Build\vcvars64.bat" >nul || exit /b 1
cd /d "%~f2" || exit /b 1
cl /nologo /std:c++20 /MT /EHsc /utf-8 /DNOMINMAX /I"%~f1\core\include" /I"%~f1\sdk\include" "%~dp0package.cpp" /Fo:package.obj /Fe:package.exe || exit /b 1
.\package.exe "%~f3"
exit /b %errorlevel%
