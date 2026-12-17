@echo off
cd /d "%~dp0"
quarto render --to docx
if errorlevel 1 pause
