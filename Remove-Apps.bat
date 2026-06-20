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
echo  --- Стан системи ---
echo    [присутнє]  [вимкнено]  [відсутнє]
echo.
call :load_apps_status
call :show_app_line OneDrive !OD_ST! !OD_VER!
call :show_app_line Skype !SK_ST! !SK_VER!
call :show_app_line Teams !TM_ST! !TM_VER!
call :show_app_line GoogleDrive !GD_ST! !GD_VER!
call :show_app_line Copilot !CP_ST! !CP_VER!
call :show_app_line Xbox !XB_ST! !XB_VER!
call :show_app_line PhoneLink !PL_ST! !PL_VER!
call :show_app_line Bing !BN_ST! !BN_VER!
call :show_app_line News !NW_ST! !NW_VER!
call :show_app_line Weather !WT_ST! !WT_VER!
call :show_app_line GetHelp !GH_ST! !GH_VER!
call :show_app_line Tips !TP_ST! !TP_VER!
call :show_app_line Clipchamp !CC_ST! !CC_VER!
call :show_app_line LinkedIn !LI_ST! !LI_VER!
call :show_app_line ToDo !TD_ST! !TD_VER!
echo.
exit /b

:show_app_line
set "APP_LABEL=%~1"
set "APP_ST=%~2"
if not "%~3"=="" (set "APP_VER=%~3") else (set "APP_VER=")
if "!APP_LABEL!"=="GoogleDrive" set "APP_LABEL=Google Drive"
if "!APP_LABEL!"=="PhoneLink" set "APP_LABEL=Phone Link"
if "!APP_LABEL!"=="News" set "APP_LABEL=Microsoft News"
if "!APP_LABEL!"=="GetHelp" set "APP_LABEL=Get Help"
if "!APP_LABEL!"=="Tips" set "APP_LABEL=Tips (Поради)"
if "!APP_LABEL!"=="ToDo" set "APP_LABEL=Microsoft To Do"
if /I "!APP_ST!"=="Present" (
    if not "!APP_VER!"=="" (
        echo    !APP_LABEL!^:  [присутнє]  v!APP_VER!
    ) else (
        echo    !APP_LABEL!^:  [присутнє]
    )
) else if /I "!APP_ST!"=="Disabled" (
    if not "!APP_VER!"=="" (
        echo    !APP_LABEL!^:  [вимкнено]  v!APP_VER!
    ) else (
        echo    !APP_LABEL!^:  [вимкнено]
    )
) else (
    echo    !APP_LABEL!^:  [відсутнє]
)
exit /b

:load_apps_status
set "OD_ST=Absent"
set "OD_VER="
set "SK_ST=Absent"
set "SK_VER="
set "TM_ST=Absent"
set "TM_VER="
set "GD_ST=Absent"
set "GD_VER="
set "CP_ST=Absent"
set "CP_VER="
set "XB_ST=Absent"
set "XB_VER="
set "PL_ST=Absent"
set "PL_VER="
set "BN_ST=Absent"
set "BN_VER="
set "NW_ST=Absent"
set "NW_VER="
set "WT_ST=Absent"
set "WT_VER="
set "GH_ST=Absent"
set "GH_VER="
set "TP_ST=Absent"
set "TP_VER="
set "CC_ST=Absent"
set "CC_VER="
set "LI_ST=Absent"
set "LI_VER="
set "TD_ST=Absent"
set "TD_VER="
for /F "usebackq tokens=1,2,3 delims=|" %%A in (`powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command GetStatus -OutputFormat Brief 2^>nul`) do (
    if /I "%%A"=="OneDrive" set "OD_ST=%%B" & set "OD_VER=%%C"
    if /I "%%A"=="Skype" set "SK_ST=%%B" & set "SK_VER=%%C"
    if /I "%%A"=="Teams" set "TM_ST=%%B" & set "TM_VER=%%C"
    if /I "%%A"=="GoogleDrive" set "GD_ST=%%B" & set "GD_VER=%%C"
    if /I "%%A"=="Copilot" set "CP_ST=%%B" & set "CP_VER=%%C"
    if /I "%%A"=="Xbox" set "XB_ST=%%B" & set "XB_VER=%%C"
    if /I "%%A"=="PhoneLink" set "PL_ST=%%B" & set "PL_VER=%%C"
    if /I "%%A"=="Bing" set "BN_ST=%%B" & set "BN_VER=%%C"
    if /I "%%A"=="News" set "NW_ST=%%B" & set "NW_VER=%%C"
    if /I "%%A"=="Weather" set "WT_ST=%%B" & set "WT_VER=%%C"
    if /I "%%A"=="GetHelp" set "GH_ST=%%B" & set "GH_VER=%%C"
    if /I "%%A"=="Tips" set "TP_ST=%%B" & set "TP_VER=%%C"
    if /I "%%A"=="Clipchamp" set "CC_ST=%%B" & set "CC_VER=%%C"
    if /I "%%A"=="LinkedIn" set "LI_ST=%%B" & set "LI_VER=%%C"
    if /I "%%A"=="ToDo" set "TD_ST=%%B" & set "TD_VER=%%C"
)
exit /b

:menu
call :header
echo  Оберіть дію:
echo.
echo    [1] Видалити OneDrive
echo    [2] Видалити Skype
echo    [3] Видалити Teams
echo    [4] Видалити Google Drive
echo    [5] Видалити Copilot / M365 Copilot ^(OfficeHub^)
echo    [6] Видалити Xbox / Game Bar ^(повністю^)
echo    [7] Видалити Phone Link ^(Смартфон^)
echo    [8] Видалити Bing
echo    [9] Видалити News ^(Microsoft Start^)
echo    [A] Видалити Weather ^(Погода^)
echo    [B] Видалити Get Help
echo    [C] Видалити Tips ^(Поради^)
echo    [D] Видалити Clipchamp
echo    [E] Видалити LinkedIn
echo    [G] Видалити To Do ^(Microsoft To Do^)
echo.
echo    [H] Детальна перевірка всіх додатків
echo    [0] Вихід
echo.
choice /C 0123456789ABCDEFGH /N /M "  Ваш вибір (0-9, A-H): "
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
call :header
echo  [H] Детальна перевірка
call :prompt_back
if errorlevel 1 goto :menu
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command GetStatus -OutputFormat Full
call :ask_menu_or_exit
goto :menu

:action_remove_onedrive
call :header
echo  [1] OneDrive
call :prompt_back
if errorlevel 1 goto :menu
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
if errorlevel 1 goto :menu
echo.
echo  [Крок 2/2] Видалення ^(може тривати кілька хвилин^)...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveOneDrive
call :ask_menu_or_exit
goto :menu

:action_remove_skype
call :header
echo  [2] Skype
call :prompt_back
if errorlevel 1 goto :menu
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
if errorlevel 1 goto :menu
echo.
echo  [Крок 2/2] Видалення...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveSkype
call :ask_menu_or_exit
goto :menu

:action_remove_teams
call :header
echo  [3] Teams
call :prompt_back
if errorlevel 1 goto :menu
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
if errorlevel 1 goto :menu
echo.
echo  [Крок 2/2] Видалення ^(може тривати кілька хвилин^)...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveTeams
call :ask_menu_or_exit
goto :menu

:action_remove_gdrive
call :header
echo  [4] Google Drive
call :prompt_back
if errorlevel 1 goto :menu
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
if errorlevel 1 goto :menu
echo.
echo  [Крок 2/2] Видалення...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveGoogleDrive
call :ask_menu_or_exit
goto :menu

:action_remove_copilot
call :header
echo  [5] Copilot
call :prompt_back
if errorlevel 1 goto :menu
echo.
echo  [Крок 1/2] Перевірка...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command CheckCopilot
set "RC=%ERRORLEVEL%"
echo.
if %RC% equ 0 (
    echo  [i] Copilot відсутній.
    call :ask_menu_or_exit
    goto :menu
)
echo  [УВАГА] Буде повністю видалено Microsoft Copilot.
echo         Також буде вимкнено Copilot у Windows ^(політики^).
call :confirm_remove
if errorlevel 1 goto :menu
echo.
echo  [Крок 2/2] Видалення ^(може тривати кілька хвилин^)...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveCopilot
call :ask_menu_or_exit
goto :menu

:action_remove_xbox
call :header
echo  [6] Xbox / Game Bar
call :prompt_back
if errorlevel 1 goto :menu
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
if errorlevel 1 goto :menu
echo.
echo  [Крок 2/2] Видалення ^(може тривати кілька хвилин^)...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveXbox
call :ask_menu_or_exit
goto :menu

:action_remove_phonelink
call :header
echo  [7] Phone Link ^(Смартфон^)
call :prompt_back
if errorlevel 1 goto :menu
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
if errorlevel 1 goto :menu
echo.
echo  [Крок 2/2] Видалення ^(може тривати кілька хвилин^)...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemovePhoneLink
call :ask_menu_or_exit
goto :menu

:action_remove_bing
call :header
echo  [8] Bing
call :prompt_back
if errorlevel 1 goto :menu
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
if errorlevel 1 goto :menu
echo.
echo  [Крок 2/2] Видалення...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveBing
call :ask_menu_or_exit
goto :menu

:action_remove_news
call :header
echo  [9] Microsoft News ^(Start^)
call :prompt_back
if errorlevel 1 goto :menu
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
if errorlevel 1 goto :menu
echo.
echo  [Крок 2/2] Видалення...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveNews
call :ask_menu_or_exit
goto :menu

:action_remove_weather
call :header
echo  [A] Weather ^(Погода^)
call :prompt_back
if errorlevel 1 goto :menu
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
if errorlevel 1 goto :menu
echo.
echo  [Крок 2/2] Видалення...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveWeather
call :ask_menu_or_exit
goto :menu

:action_remove_gethelp
call :header
echo  [B] Get Help
call :prompt_back
if errorlevel 1 goto :menu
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
if errorlevel 1 goto :menu
echo.
echo  [Крок 2/2] Видалення...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveGetHelp
call :ask_menu_or_exit
goto :menu

:action_remove_tips
call :header
echo  [C] Tips ^(Поради^)
call :prompt_back
if errorlevel 1 goto :menu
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
if errorlevel 1 goto :menu
echo.
echo  [Крок 2/2] Видалення...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveTips
call :ask_menu_or_exit
goto :menu

:action_remove_clipchamp
call :header
echo  [D] Clipchamp
call :prompt_back
if errorlevel 1 goto :menu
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
if errorlevel 1 goto :menu
echo.
echo  [Крок 2/2] Видалення...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveClipchamp
call :ask_menu_or_exit
goto :menu

:action_remove_linkedin
call :header
echo  [E] LinkedIn
call :prompt_back
if errorlevel 1 goto :menu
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
if errorlevel 1 goto :menu
echo.
echo  [Крок 2/2] Видалення...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveLinkedIn
call :ask_menu_or_exit
goto :menu

:action_remove_todo
call :header
echo  [G] Microsoft To Do
call :prompt_back
if errorlevel 1 goto :menu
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
if errorlevel 1 goto :menu
echo.
echo  [Крок 2/2] Видалення...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveToDo
call :ask_menu_or_exit
goto :menu

:exit_ok
exit /b 0
