@echo off
chcp 65001 >nul
cd /d "%~dp0"

echo AI Companion Bridge
echo.

where py >nul 2>&1
if %errorLevel% equ 0 (
    py bridge\lm_bridge.py
    goto :done
)

where python >nul 2>&1
if %errorLevel% equ 0 (
    python bridge\lm_bridge.py
    goto :done
)

echo Python 3 не найден.
echo Установите с https://www.python.org/downloads/
echo При установке отметьте "Add Python to PATH".
pause
exit /b 1

:done
pause
