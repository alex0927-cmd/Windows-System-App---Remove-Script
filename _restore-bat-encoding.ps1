# Restore Remove-Apps.bat from git and patch Copilot section in CP1251 only.
$repo = 'C:\Office\Windows-System-App---Remove-Script'
$path = Join-Path $repo 'Remove-Apps.bat'
$enc1251 = [System.Text.Encoding]::GetEncoding(1251)

git -C $repo checkout HEAD -- Remove-Apps.bat | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'git checkout failed' }

$text = [System.IO.File]::ReadAllText($path, $enc1251)
if ($text -notmatch 'Видалення') {
    throw 'Restored file does not contain expected CP1251 Ukrainian text'
}

$startMatch = [regex]::Match($text, '(?m)^:action_remove_copilot\r?$')
$endMatch = [regex]::Match($text, '(?m)^:action_remove_xbox\r?$')
if (-not $startMatch.Success -or -not $endMatch.Success -or $endMatch.Index -le $startMatch.Index) {
    throw 'Copilot section boundaries not found'
}

$newSection = @'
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
if errorlevel 1 goto :menu

:action_remove_copilot_run
echo.
echo  [Крок 2/2] Видалення ^(може тривати кілька хвилин^)...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\Remove-Apps.ps1" -Command RemoveCopilot
call :ask_menu_or_exit
goto :menu

'@

$updated = $text.Substring(0, $startMatch.Index) + $newSection + $text.Substring($endMatch.Index)
[System.IO.File]::WriteAllText($path, $updated, $enc1251)

$verify = [System.IO.File]::ReadAllText($path, $enc1251)
$checks = @('Видалення хмарних додатків', 'Крок 1/2', 'Примусово вимкнути Copilot')
foreach ($c in $checks) {
    if ($verify -notmatch [regex]::Escape($c)) {
        throw "Verification failed: missing '$c'"
    }
}

Write-Host 'OK: Remove-Apps.bat restored and patched in CP1251'
