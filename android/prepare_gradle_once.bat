@echo off
setlocal
cd /d "%~dp0"

set "WRAPPER_JAR=%~dp0gradle\wrapper\gradle-wrapper.jar"
if exist "%WRAPPER_JAR%" goto run_gradle

echo.
echo [prepare] Missing gradle\wrapper\gradle-wrapper.jar (your Flutter cache may be incomplete).
echo [prepare] Downloading official Gradle 8.11.1 wrapper JAR from GitHub...
echo.

powershell.exe -NoProfile -ExecutionPolicy Bypass -Command ^
  "[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; " ^
  "$u='https://raw.githubusercontent.com/gradle/gradle/v8.11.1/gradle/wrapper/gradle-wrapper.jar'; " ^
  "$o=[System.IO.Path]::Combine('%CD%','gradle','wrapper','gradle-wrapper.jar'); " ^
  "Invoke-WebRequest -Uri $u -OutFile $o -UseBasicParsing"

if not exist "%WRAPPER_JAR%" (
  echo.
  echo ERROR: Still no gradle-wrapper.jar. Download manually from:
  echo   https://github.com/gradle/gradle/raw/v8.11.1/gradle/wrapper/gradle-wrapper.jar
  echo Save as: %WRAPPER_JAR%
  echo.
  echo Or repair Flutter: delete "Flutter SDK\bin\cache\artifacts\gradle_wrapper"
  echo then run: flutter precache
  exit /b 1
)

echo [prepare] gradle-wrapper.jar OK.
echo.

:run_gradle
echo Close other Android Studio / Gradle runs if you had "exclusive access" lock errors.
echo.
pause

set "JAVA_TOOL_OPTIONS="
call gradlew.bat --version --no-daemon
set "EXIT=%ERRORLEVEL%"
echo.
if "%EXIT%"=="0" (
  echo Done. You can Run in Android Studio or: flutter run
) else (
  echo Failed. Try deleting android\.gradle-user-home\wrapper\dists then run this script again.
)
pause
exit /b %EXIT%
