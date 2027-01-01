@echo off
cd /d "%~dp0"
if not defined HARFANG_ROOT set "HARFANG_ROOT=C:\works\dev\harfang"
"%HARFANG_ROOT%\install\lua_bullet\lua.exe" game/main.lua %*
exit /b %errorlevel%
