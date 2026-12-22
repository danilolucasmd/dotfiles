@echo off
rem Alt+hjkl: hand the chord to nvim when it owns the pane, else move panes.
setlocal
if "%1"=="left" set key=h
if "%1"=="down" set key=j
if "%1"=="up" set key=k
if "%1"=="right" set key=l
if not defined key exit /b 2
"%HERDR_BIN_PATH%" pane get %HERDR_ACTIVE_PANE_ID% | findstr /r /c:"terminal_title.:.nvim: " >nul
if errorlevel 1 (
  "%HERDR_BIN_PATH%" pane focus --direction %1 --pane %HERDR_ACTIVE_PANE_ID%
) else (
  "%HERDR_BIN_PATH%" pane send-keys %HERDR_ACTIVE_PANE_ID% alt+%key%
)
