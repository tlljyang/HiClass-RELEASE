@echo off
echo === Building Timetable Server (IOCP + PostgreSQL + Qt6) ===

set QTDIR=E:\qt\6.11.1\mingw_64
set CMAKE=E:\qt\Tools\CMake_64\bin\cmake.exe
set NINJA=E:\qt\Tools\Ninja\ninja.exe
set MINGW=E:\qt\Tools\mingw1310_64\bin
set MSYS=D:\gcc\ucrt64
set PG_INC=%MSYS%\include
set PG_LIB=%MSYS%\lib
set OUTDIR=..\..\..\Apps\Server\QTServer

set PATH=%MINGW%;%QTDIR%\bin;E:\qt\Tools\CMake_64\bin;E:\qt\Tools\Ninja;%PATH%

if not exist "%OUTDIR%" mkdir "%OUTDIR%"
cd /d "%OUTDIR%"

echo Running CMake...
"%CMAKE%" "%~dp0." -G "Ninja" -DCMAKE_BUILD_TYPE=Release -DCMAKE_C_COMPILER=%MINGW%\gcc.exe -DCMAKE_CXX_COMPILER=%MINGW%\g++.exe -DCMAKE_PREFIX_PATH="%QTDIR%;%MSYS%" -DCMAKE_INCLUDE_PATH="%PG_INC%" -DCMAKE_LIBRARY_PATH="%PG_LIB%"

if %ERRORLEVEL% neq 0 (
    echo.
    echo === CMake configure failed! ===
    pause
    exit /b 1
)

echo.
echo Building...
"%CMAKE%" --build .

if %ERRORLEVEL% equ 0 (
    echo.
    echo === Build successful! ===
    echo Executable: %OUTDIR%\Server.exe
    echo.
    echo Deploying Qt DLLs...
    "%QTDIR%\bin\windeployqt.exe" Server.exe
    copy /Y "%MSYS%\bin\libpq.dll" . >nul
    copy /Y "%MSYS%\bin\libssl-3-x64.dll" . >nul
    copy /Y "%MSYS%\bin\libcrypto-3-x64.dll" . >nul
    echo.
    echo === Deploy complete ===
) else (
    echo.
    echo === Build failed! ===
)

pause
