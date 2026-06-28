@echo off
chcp 1251 >nul 2>&1
setlocal EnableDelayedExpansion

net session >nul 2>&1
if %errorLevel% neq 0 (
    echo.
    echo  [УВАГА] Потрібні права адміністратора. Підтвердіть UAC...
    echo.
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    echo.
    echo  Відкрито окреме вікно з правами адміністратора.
    timeout /t 3 >nul
    exit /b
)

set "SCRIPT_DIR=%~dp0"
if "%SCRIPT_DIR:~-1%"=="\" set "SCRIPT_DIR=%SCRIPT_DIR:~0,-1%"
cd /d "%SCRIPT_DIR%"

:main_loop
set "START_TIME=%TIME%"
goto :menu

:header
cls
echo.
echo  ============================================================
echo    Видалення хмарних додатків
echo  ============================================================
echo.
echo  Папка:  %SCRIPT_DIR%
echo  Час:    %DATE% %START_TIME%
echo.
echo  --- Додатки ---
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command GetStatus -OutputFormat Table 2^>nul
echo.
exit /b


:action_banner
cls
echo.
echo  ============================================================
echo    Видалення хмарних додатків
echo  ============================================================
echo.
exit /b

:menu
call :header
echo.
choice /C 0123456789ABCDEFGH /N /M "  Ваш вибір: "
if errorlevel 18 goto :action_check_all
if errorlevel 17 goto :action_remove_todo
if errorlevel 16 goto :menu
if errorlevel 15 goto :action_remove_linkedin
if errorlevel 14 goto :action_remove_clipchamp
if errorlevel 13 goto :action_remove_tips
if errorlevel 12 goto :action_remove_gethelp
if errorlevel 11 goto :action_remove_weather
if errorlevel 10 goto :action_remove_news
if errorlevel 9 goto :action_remove_bing
if errorlevel 8 goto :action_remove_phonelink
if errorlevel 7 goto :action_remove_xbox
if errorlevel 6 goto :action_remove_copilot
if errorlevel 5 goto :action_remove_gdrive
if errorlevel 4 goto :action_remove_teams
if errorlevel 3 goto :action_remove_skype
if errorlevel 2 goto :action_remove_onedrive
if errorlevel 1 goto :exit_ok
goto :menu

:ask_menu_or_exit
echo.
choice /C 01 /N /M "  [1] Головне меню  [0] Вихід: "
if errorlevel 2 goto :menu
exit /b 0

:prompt_back
echo.
echo    [1] Продовжити
echo    [0] Назад до головного меню
echo.
choice /C 01 /N /M "  Ваш вибір: "
if errorlevel 2 goto :menu
exit /b 0

:confirm_remove
choice /C YN0 /N /M "  Y=видалити  N=скасувати  0=меню: "
if errorlevel 3 goto :menu
if errorlevel 2 goto :menu
exit /b 0

:action_check_all
call :action_banner
echo  [H] Детальна перевірка
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command GetStatus -OutputFormat Full
call :ask_menu_or_exit
goto :menu

:action_remove_onedrive
call :action_banner
echo  [1] OneDrive
echo.
echo  [Крок 1/2] Перевірка...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command CheckOneDrive
set "RC=%ERRORLEVEL%"
echo.
if %RC% equ 0 (
    echo  [i] OneDrive відсутній.
    call :ask_menu_or_exit
    goto :menu
)
echo  [УВАГА] Буде видалено Microsoft OneDrive.
call :confirm_remove
echo.
echo  [Крок 2/2] Видалення ^(може тривати кілька хвилин^)...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveOneDrive
call :ask_menu_or_exit
goto :menu

:action_remove_skype
call :action_banner
echo  [2] Skype
echo.
echo  [Крок 1/2] Перевірка...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command CheckSkype
set "RC=%ERRORLEVEL%"
echo.
if %RC% equ 0 (
    echo  [i] Skype відсутній.
    call :ask_menu_or_exit
    goto :menu
)
echo  [УВАГА] Буде видалено Skype.
echo         Skype for Business ^(Office^) може потребувати Office ODT.
call :confirm_remove
echo.
echo  [Крок 2/2] Видалення...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveSkype
call :ask_menu_or_exit
goto :menu

:action_remove_teams
call :action_banner
echo  [3] Teams
echo.
echo  [Крок 1/2] Перевірка...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command CheckTeams
set "RC=%ERRORLEVEL%"
echo.
if %RC% equ 0 (
    echo  [i] Teams відсутній.
    call :ask_menu_or_exit
    goto :menu
)
echo  [УВАГА] Буде видалено Microsoft Teams.
call :confirm_remove
echo.
echo  [Крок 2/2] Видалення ^(може тривати кілька хвилин^)...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveTeams
call :ask_menu_or_exit
goto :menu

:action_remove_gdrive
call :action_banner
echo  [4] Google Drive
echo.
echo  [Крок 1/2] Перевірка...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command CheckGoogleDrive
set "RC=%ERRORLEVEL%"
echo.
if %RC% equ 0 (
    echo  [i] Google Drive відсутній.
    call :ask_menu_or_exit
    goto :menu
)
echo  [УВАГА] Буде видалено Google Drive.
call :confirm_remove
echo.
echo  [Крок 2/2] Видалення...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveGoogleDrive
call :ask_menu_or_exit
goto :menu

:action_remove_copilot
call :action_banner
echo  [5] Copilot
echo.
echo  [Крок 1/2] Перевірка...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command CheckCopilot
set "RC=%ERRORLEVEL%"
echo.
if %RC% equ 0 (
    echo  [i] Copilot як окремий додаток не знайдено.
    echo      Якщо Copilot ще видно в Пуск або на панелі задач —
    choice /C YN /N /M "  Примусово вимкнути Copilot (політики)? "
    if errorlevel 2 (
        call :ask_menu_or_exit
        goto :menu
    )
    goto :action_remove_copilot_run
)
echo  [УВАГА] Буде повністю видалено Microsoft Copilot.
echo         Також буде вимкнено Copilot у Windows ^(політики^).
call :confirm_remove

:action_remove_copilot_run
echo.
echo  [Крок 2/2] Видалення ^(може тривати кілька хвилин^)...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveCopilot
call :ask_menu_or_exit
goto :menu

:action_remove_xbox
call :action_banner
echo  [6] Xbox / Game Bar
echo.
echo  [Крок 1/2] Перевірка...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command CheckXbox
set "RC=%ERRORLEVEL%"
echo.
if %RC% equ 0 (
    echo  [i] Xbox відсутній.
    call :ask_menu_or_exit
    goto :menu
)
echo  [УВАГА] Буде повністю видалено Xbox / Game Bar.
echo         Appx, компоненти Windows, папки Xbox.
echo         Win+G ^(Game Bar^) більше не працюватиме.
call :confirm_remove
echo.
echo  [Крок 2/2] Видалення ^(може тривати кілька хвилин^)...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveXbox
call :ask_menu_or_exit
goto :menu

:action_remove_phonelink
call :action_banner
echo  [7] Phone Link ^(Смартфон^)
echo.
echo  [Крок 1/2] Перевірка...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command CheckPhoneLink
set "RC=%ERRORLEVEL%"
echo.
if %RC% equ 0 (
    echo  [i] Phone Link відсутній.
    call :ask_menu_or_exit
    goto :menu
)
echo  [УВАГА] Буде повністю видалено Phone Link ^(Смартфон^).
echo         Microsoft.YourPhone, CrossDevice, папки синхронізації.
call :confirm_remove
echo.
echo  [Крок 2/2] Видалення ^(може тривати кілька хвилин^)...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemovePhoneLink
call :ask_menu_or_exit
goto :menu

:action_remove_bing
call :action_banner
echo  [8] Bing
echo.
echo  [Крок 1/2] Перевірка...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command CheckBing
set "RC=%ERRORLEVEL%"
echo.
if %RC% equ 0 (
    echo  [i] Bing відсутній.
    call :ask_menu_or_exit
    goto :menu
)
echo  [УВАГА] Буде видалено Bing ^(Microsoft.BingSearch^).
call :confirm_remove
echo.
echo  [Крок 2/2] Видалення...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveBing
call :ask_menu_or_exit
goto :menu

:action_remove_news
call :action_banner
echo  [9] Microsoft News ^(Start^)
echo.
echo  [Крок 1/2] Перевірка...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command CheckNews
set "RC=%ERRORLEVEL%"
echo.
if %RC% equ 0 (
    echo  [i] Microsoft News відсутній.
    call :ask_menu_or_exit
    goto :menu
)
echo  [УВАГА] Буде видалено Microsoft News / Start ^(Microsoft.BingNews^).
call :confirm_remove
echo.
echo  [Крок 2/2] Видалення...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveNews
call :ask_menu_or_exit
goto :menu

:action_remove_weather
call :action_banner
echo  [A] Weather ^(Погода^)
echo.
echo  [Крок 1/2] Перевірка...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command CheckWeather
set "RC=%ERRORLEVEL%"
echo.
if %RC% equ 0 (
    echo  [i] Weather відсутній.
    call :ask_menu_or_exit
    goto :menu
)
echo  [УВАГА] Буде видалено Weather ^(Microsoft.BingWeather^).
call :confirm_remove
echo.
echo  [Крок 2/2] Видалення...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveWeather
call :ask_menu_or_exit
goto :menu

:action_remove_gethelp
call :action_banner
echo  [B] Get Help
echo.
echo  [Крок 1/2] Перевірка...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command CheckGetHelp
set "RC=%ERRORLEVEL%"
echo.
if %RC% equ 0 (
    echo  [i] Get Help відсутній.
    call :ask_menu_or_exit
    goto :menu
)
echo  [УВАГА] Буде видалено Get Help ^(Microsoft.GetHelp^).
call :confirm_remove
echo.
echo  [Крок 2/2] Видалення...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveGetHelp
call :ask_menu_or_exit
goto :menu

:action_remove_tips
call :action_banner
echo  [C] Tips ^(Поради^)
echo.
echo  [Крок 1/2] Перевірка...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command CheckTips
set "RC=%ERRORLEVEL%"
echo.
if %RC% equ 0 (
    echo  [i] Tips відсутній.
    call :ask_menu_or_exit
    goto :menu
)
echo  [УВАГА] Буде видалено Tips ^(Microsoft.Getstarted / GetTips^).
call :confirm_remove
echo.
echo  [Крок 2/2] Видалення...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveTips
call :ask_menu_or_exit
goto :menu

:action_remove_clipchamp
call :action_banner
echo  [D] Clipchamp
echo.
echo  [Крок 1/2] Перевірка...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command CheckClipchamp
set "RC=%ERRORLEVEL%"
echo.
if %RC% equ 0 (
    echo  [i] Clipchamp відсутній.
    call :ask_menu_or_exit
    goto :menu
)
echo  [УВАГА] Буде видалено Clipchamp ^(Clipchamp.Clipchamp^).
call :confirm_remove
echo.
echo  [Крок 2/2] Видалення...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveClipchamp
call :ask_menu_or_exit
goto :menu

:action_remove_linkedin
call :action_banner
echo  [E] LinkedIn
echo.
echo  [Крок 1/2] Перевірка...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command CheckLinkedIn
set "RC=%ERRORLEVEL%"
echo.
if %RC% equ 0 (
    echo  [i] LinkedIn відсутній.
    call :ask_menu_or_exit
    goto :menu
)
echo  [УВАГА] Буде видалено LinkedIn ^(LinkedIn.LinkedIn^).
call :confirm_remove
echo.
echo  [Крок 2/2] Видалення...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveLinkedIn
call :ask_menu_or_exit
goto :menu

:action_remove_todo
call :action_banner
echo  [G] Microsoft To Do
echo.
echo  [Крок 1/2] Перевірка...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command CheckToDo
set "RC=%ERRORLEVEL%"
echo.
if %RC% equ 0 (
    echo  [i] Microsoft To Do відсутній.
    call :ask_menu_or_exit
    goto :menu
)
echo  [УВАГА] Буде видалено Microsoft To Do ^(Microsoft.Todos^).
call :confirm_remove
echo.
echo  [Крок 2/2] Видалення...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveToDo
call :ask_menu_or_exit
goto :menu

:exit_ok
exit /b 0
