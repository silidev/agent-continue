@echo off
rem Continue shim (c) - runs pending local script action(s) queued by an AI coding agent.
pwsh -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\c.ps1" %*
