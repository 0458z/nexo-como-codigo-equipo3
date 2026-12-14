@echo off
rem Ensayo del simulacro (Integrante C): destruye la VM cordoba, la reconstruye solo con el codigo y mide el RTO
chcp 65001 >nul
cd /d "%~dp0..\.."
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\nexo.ps1" simulacro -Sede cordoba
