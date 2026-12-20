@echo off
node "%~dp0project.mjs" map
if errorlevel 1 pause
