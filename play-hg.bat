@echo off
setlocal
cd /d "%~dp0"
if not defined HARFANG_ROOT set "HARFANG_ROOT=C:\works\dev\harfang"
if not defined HARFANG_LUA if exist "build\runtime\lua.exe" set "HARFANG_LUA=%CD%\build\runtime\lua.exe"
if not defined HARFANG_LUA if exist "%HARFANG_ROOT%\install\lua_bullet\lua.exe" set "HARFANG_LUA=%HARFANG_ROOT%\install\lua_bullet\lua.exe"
if not defined HARFANG_LUA set "HARFANG_LUA=%HARFANG_ROOT%\install\lua_bullet\hg_lua\lua.exe"
if not exist "build\assets_compiled\levels\level_23.scn.aaa" (
    python tools\hg\build.py
    if errorlevel 1 exit /b 1
)
"%HARFANG_LUA%" src/main.lua %*
exit /b %errorlevel%
