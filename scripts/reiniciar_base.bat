@echo off
cd /d "%~dp0\.."
echo Se eliminara el volumen de MySQL y se cargaran nuevamente todos los scripts.
docker compose down -v
docker compose up --build
