@echo off
setlocal EnableExtensions DisableDelayedExpansion
if not exist "%~dp0Orbit.jar" (
    echo Place Orbit.cmd and Orbit.jar in the same folder.
    pause
    exit /b 1
)
set "ORBIT_JAVA="
if defined JAVA_HOME if exist "%JAVA_HOME%\bin\javaw.exe" set "ORBIT_JAVA=%JAVA_HOME%\bin\javaw.exe"
if not defined ORBIT_JAVA for %%J in (javaw.exe) do set "ORBIT_JAVA=%%~$PATH:J"
if not defined ORBIT_JAVA (
    echo This JAR requires Java 17 or newer. The Orbit-Windows ZIP includes its own runtime.
    pause
    exit /b 1
)
start "" "%ORBIT_JAVA%" -Dfile.encoding=UTF-8 -jar "%~dp0Orbit.jar"
exit /b %errorlevel%
