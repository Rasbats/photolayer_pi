:: Build script for appveyor, https://www.appveyor.com
:: Builds one version linked against wxWidgets 3.2 (Win32) or 3.4 (x64)

@echo off
setlocal enabledelayedexpansion

set "SCRIPTDIR=%~dp0"
set "GIT_HOME=C:\Program Files\Git"

:: %CONFIGURATION% comes from appveyor.yml, set a default if invoked elsewise.
if "%CONFIGURATION%" == "" set "CONFIGURATION=RelWithDebInfo"

:: Put Gettext (msgfmt, msgmerge) on PATH before the win_deps scripts run,
:: so they never start the Poedit installer, which hangs on AppVeyor.
echo appveyor.bat: using portable Gettext, not Poedit
set "GETTEXT_DIR=%SCRIPTDIR%..\cache\gettext"
set "GETTEXT_URL=https://github.com/mlocati/gettext-iconv-windows/releases/download/v0.21-v1.16/gettext0.21-iconv1.16-static-64.zip"
if not exist "%SCRIPTDIR%..\cache" mkdir "%SCRIPTDIR%..\cache"
if not exist "%GETTEXT_DIR%\bin\msgmerge.exe" (
  curl -fL --retry 3 --max-time 300 -o "%GETTEXT_DIR%.zip" "%GETTEXT_URL%" || exit /b 1
  7z x -y -o"%GETTEXT_DIR%" "%GETTEXT_DIR%.zip" || exit /b 1
)
set "PATH=%GETTEXT_DIR%\bin;%PATH%"
msgfmt --version || exit /b 1
msgmerge --version || exit /b 1

:: AppVeyor's default Python is 32-bit, for which pip would have to compile
:: cryptography from source. Use the 64-bit Python for both jobs.
if exist "C:\Python312-x64\python.exe" set "PATH=C:\Python312-x64;C:\Python312-x64\Scripts;%PATH%"
python -c "import struct,sys; print(sys.executable); sys.exit(struct.calcsize('P')-8)" || (echo ERROR: 64-bit Python not found & exit /b 1)

:: Win32 and x64 need different dependencies
if /I "%PLATFORM%"=="x64" (
  call %SCRIPTDIR%..\buildwin\win_deps_x64.bat || (echo ERROR: win_deps_x64.bat failed & exit /b 1)
) else (
  call %SCRIPTDIR%..\buildwin\win_deps.bat wx32
)
if exist %SCRIPTDIR%..\cache\wx-config.bat call %SCRIPTDIR%..\cache\wx-config.bat

:: The x64 dependency script may not leave the wxWidgets variables set
if /I "%PLATFORM%"=="x64" (
  if not defined wxWidgets_ROOT_DIR set "wxWidgets_ROOT_DIR=%SCRIPTDIR%..\cache\wxWidgets-3.4.0"
  if not defined wxWidgets_LIB_DIR set "wxWidgets_LIB_DIR=!wxWidgets_ROOT_DIR!\lib\vc14x_x64_dll"
)
if not defined WXWIN set "WXWIN=!wxWidgets_ROOT_DIR!"
if not exist "!wxWidgets_LIB_DIR!\wxbase*.lib" (
  echo ERROR: no wxWidgets libraries in "!wxWidgets_LIB_DIR!"
  echo Contents of the cache folder:
  dir /s /b "%SCRIPTDIR%..\cache\wxbase*.lib"
  exit /b 1
)

echo USING wxWidgets_LIB_DIR: !wxWidgets_LIB_DIR!
echo USING wxWidgets_ROOT_DIR: !wxWidgets_ROOT_DIR!

if not defined VCINSTALLDIR (
  for /f "tokens=* USEBACKQ" %%p in (
    `"%programfiles(x86)%\Microsoft Visual Studio\Installer\vswhere" ^
    -latest -property installationPath`
  ) do call "%%p\Common7\Tools\vsDevCmd.bat"
)

if exist build (rmdir /s /q build)
mkdir build && cd build

set "GENERATOR_PLATFORM=Win32"
set "OCPN_TARGET=msvc-wx32;10;x86"
if /I "%PLATFORM%"=="x64" (
  set "GENERATOR_PLATFORM=x64"
  set "OCPN_TARGET=msvc-64;10;x86_64"
)

cmake -A %GENERATOR_PLATFORM% -G "Visual Studio 17 2022" ^
    -DCMAKE_GENERATOR_PLATFORM=%GENERATOR_PLATFORM% ^
    -DCMAKE_BUILD_TYPE=%CONFIGURATION% ^
    -DwxWidgets_LIB_DIR=!wxWidgets_LIB_DIR! ^
    -DwxWidgets_ROOT_DIR=!wxWidgets_ROOT_DIR! ^
    -DOCPN_TARGET_TUPLE="%OCPN_TARGET%" ^
    .. || exit /b 1
cmake --build . --target tarball --config %CONFIGURATION% || exit /b 1

:: Display dependencies debug info
echo import glob; import subprocess > ldd.py
echo lib = glob.glob("app/*/plugins/*.dll")[0] >> ldd.py
echo subprocess.call(['dumpbin', '/dependents', lib], shell=True) >> ldd.py
python ldd.py

echo Uploading artifact
call upload.bat || exit /b 1

echo Pushing updates to catalog
python %SCRIPTDIR%..\ci\git-push || exit /b 1
cd ..
