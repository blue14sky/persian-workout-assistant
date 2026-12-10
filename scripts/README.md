# Fito local launcher (Windows, no Docker)

Place this `scripts` folder inside an existing checkout of `blue14sky/persian-workout-assistant`, or in any working directory where you want it to clone the repository.

Double-click `scripts/run-workout.bat`. Requirements: Git for Windows and Python 3.10+ installed. The launcher fetches the latest `main`, creates a separate `.fito-local` Python environment and SQLite database in the **parent of scripts**, runs Django, and opens http://127.0.0.1:8765/profile/.

It does not overwrite local Git modifications, does not require Docker, and does not connect to production PostgreSQL. Logs are written to `.fito-local/launcher.log`. Local Python environment and database persist across launches. The scripts are designed for Windows PowerShell 5.1 and have not yet been executed on the user's machine.
