@echo off
setlocal
set PROTOC=%~dp0protoc_install\bin\protoc.exe
set PROTO=%~dp0dcn.proto
set DART_PLUGIN=C:\Users\Administrator\AppData\Local\Pub\Cache\bin\protoc-gen-dart.bat

if not exist "%PROTOC%" (
    echo ERROR: protoc not found at %PROTOC%
    exit /b 1
)

echo Generating C++...
if not exist "%~dp0cpp" mkdir "%~dp0cpp"
%PROTOC% --cpp_out=cpp %PROTO%

echo Generating C#...
if not exist "%~dp0csharp" mkdir "%~dp0csharp"
%PROTOC% --csharp_out=csharp %PROTO%

echo Generating Python...
if not exist "%~dp0python" mkdir "%~dp0python"
%PROTOC% --python_out=python %PROTO%

echo Generating Dart...
if not exist "%~dp0dart" mkdir "%~dp0dart"
%PROTOC% --plugin=protoc-gen-dart=%DART_PLUGIN% --dart_out=dart %PROTO%

echo Done.
