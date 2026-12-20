@echo off
node "%~dp0project.mjs" board
if errorlevel 1 pause
