@echo off
rem Configura o ambiente do projeto depois do git clone (Windows).
rem Uso: configurar.bat [--verificar] [--testar] [--compilar] [--sem-flutter] [--mqtt-servidor ENDERECO]
cd /d "%~dp0"

where py >nul 2>nul
if %errorlevel%==0 (
  py -3 configurar.py %*
  goto :fim
)
where python >nul 2>nul
if %errorlevel%==0 (
  python configurar.py %*
  goto :fim
)

echo Python 3.8 ou mais novo nao encontrado.
echo Instale em https://www.python.org/downloads/ (marque "Add python.exe to PATH")
echo e o Git em https://git-scm.com/downloads, depois rode configurar.bat de novo.
exit /b 1

:fim
exit /b %errorlevel%
