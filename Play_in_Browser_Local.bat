@echo off
cd /d "%~dp0\web_build"
echo Starting local web server at http://localhost:8060 ...
start "" http://localhost:8060
python -m http.server 8060
