@echo off
cd /d "%~dp0"
if "%~1"=="" (
  echo Usage: watch_report.bat report.qmd
  pause
  exit /b 1
)
quarto preview "%~1" --to docx --no-serve
