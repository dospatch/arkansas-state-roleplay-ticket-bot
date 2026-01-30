Scheduled Task setup (Windows)

1) Ensure `.env` contains your `TICKET_BOT_TOKEN` and other IDs.
2) Ensure you have a Python environment in `.venv` or set `-PythonExe` explicitly when registering the task.

Register task (run as Administrator):
  PowerShell -ExecutionPolicy Bypass -File .\scripts\create_schtask.ps1 -TaskName TicketBot

Start immediately:
  Start-ScheduledTask -TaskName TicketBot

View logs:
  logs\bot.log

To update code and restart the task (non-admin):
  .\scripts\update_service.ps1 -ServiceName TicketBot

Notes:
- The scheduled task runs the wrapper `run_bot.ps1` which auto-restarts the bot on failure.
- The task is registered to run as SYSTEM with highest privileges so it will run at startup whether user is logged on or not.
- If you prefer to run under a specific user account, register using that user and provide credentials to `Register-ScheduledTask`.
