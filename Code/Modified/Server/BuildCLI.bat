@echo off
echo === Building Timetable Server CLI (IOCP + PostgreSQL) ===

where g++ >nul 2>nul
if %ERRORLEVEL% neq 0 (
    echo ERROR: g++ not found. Please install MinGW-w64.
    pause
    exit /b 1
)

set PG_INC=E:\msys\ucrt64\include
set PG_LIB=E:\msys\ucrt64\lib
set OUTDIR=..\..\..\Apps\Server

if not exist "%OUTDIR%" mkdir "%OUTDIR%"

echo Compiling CLI Server...
g++ -std=c++17 -O2 -I"%PG_INC%" -o "%OUTDIR%\Server_CLI.exe" "%~dp0main_cli.cpp" "%~dp0Database.cpp" "%~dp0UserManager.cpp" "%~dp0ClientHandler.cpp" "%~dp0Server.cpp" -L"%PG_LIB%" -lpq -lws2_32 -lmswsock

if %ERRORLEVEL% equ 0 (
    echo.
    echo === Build successful! ===
    echo Executable: %OUTDIR%\Server_CLI.exe
    echo Run: Server_CLI.exe [port] [thread_count]
) else (
    echo.
    echo === Build failed! ===
)

pause
