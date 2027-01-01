@echo off
setlocal
cd /d "%~dp0"
bin\win32\viewer.exe ./src/project.ngp -P -S ./ -CC .\bin\runtime -ignore_esc -ignore_missing -CC ./src/ -ignore_esc -log_level !S -log_file ./engine_log.txt
pause
