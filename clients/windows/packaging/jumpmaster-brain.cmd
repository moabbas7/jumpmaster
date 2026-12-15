@echo off
rem Start the bundled Jumpmaster brain on ws://127.0.0.1:8765 (loopback only).
rem Then, in another terminal: jumpmaster-windows --text "..." [--private APP]
"%~dp0brain\python\python.exe" -B -m jumpmaster.cli serve %*
