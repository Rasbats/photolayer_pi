:: Download OpenCPN prebuilt dependencies
::
@echo on
setlocal enabledelayedexpansion

set "CACHE_DIR=%~dp0..\cache"
if not exist "%CACHE_DIR%" mkdir "%CACHE_DIR%"

:: Install Poedit if required
msgmerge --version >nul 2>&1
if errorlevel 1 (
  choco install poedit -y --no-progress
  if errorlevel 1 exit /b 1
  set "PATH=%PATH%;C:\Program Files\Poedit\GettextTools\bin"
)

:: Install git if required.
git --version >nul 2>&1
if errorlevel 1 (
  choco install git -y --no-progress
  if errorlevel 1 exit /b 1
)

makensis /VERSION >nul 2>&1
if errorlevel 1 (
  echo Installing nsis tools using choco
  choco install nsis -y --no-progress
  if errorlevel 1 exit /b 1
  set "PATH=%PATH%;C:\Program Files (x86)\NSIS;C:\Program Files\NSIS"
)
makensis /VERSION >nul 2>&1
if errorlevel 1 exit /b 1

:: Python packages used by upload.bat and ci/git-push
python -m pip install -q --no-warn-script-location cloudsmith-cli cryptography
if errorlevel 1 exit /b 1

:: curl.exe is supplied by supported Windows build hosts.
curl.exe --version >nul 2>&1
if errorlevel 1 exit /b 1

:: If needed, download wxWidgets binary build.

echo The cache directory is: %CACHE_DIR%

set "GITHUB_DL=https://github.com/wxWidgets/wxWidgets/releases/download/v3.4.0"
set "WXWIN=%CACHE_DIR%\wxWidgets-3.4.0"
set "WX_DEPS_MISSING="
for %%F in (include\wx\wx.h lib\vc14x_x64_dll\mswu\wx\setup.h lib\vc14x_x64_dll\wxmsw34u_core.lib lib\vc14x_x64_dll\wxmsw34u_core_vc14x_x64.dll) do (
  if not exist "%WXWIN%\%%F" set "WX_DEPS_MISSING=1"
)
if defined WX_DEPS_MISSING (
  for %%A in (wxMSW-3.4.0_vc14x_x64_Dev.7z wxWidgets-3.4.0-headers.7z wxMSW-3.4.0_vc14x_x64_ReleaseDLL.7z) do (
    curl.exe -fL --retry 3 --retry-delay 2 "%GITHUB_DL%/%%A" -o "%CACHE_DIR%\%%A"
    if errorlevel 1 exit /b 1
    7z x -y "-o%WXWIN%" "%CACHE_DIR%\%%A"
    if errorlevel 1 exit /b 1
  )
)
for %%F in (include\wx\wx.h lib\vc14x_x64_dll\mswu\wx\setup.h lib\vc14x_x64_dll\wxmsw34u_core.lib lib\vc14x_x64_dll\wxmsw34u_core_vc14x_x64.dll) do (
  if not exist "%WXWIN%\%%F" (
    echo Missing wxWidgets dependency: %WXWIN%\%%F
    exit /b 1
  )
)

:: Create cache\wx-config.bat, paths to downloaded wxWidgets.
echo set "wxWidgets_ROOT_DIR=%WXWIN%" > "%CACHE_DIR%\wx-config.bat"
echo set "wxWidgets_LIB_DIR=%WXWIN%\lib\vc14x_x64_dll" >> "%CACHE_DIR%\wx-config.bat"

:: Verify
@echo on
type "%CACHE_DIR%\wx-config.bat"

echo Leaving win_deps_x64.bat
