# Видалення OneDrive, Skype, Teams, Google Drive, Copilot, Xbox, Phone Link, Bing, News, Weather, Get Help, Tips, Clipchamp, LinkedIn, To Do

param(
    [ValidateSet('GetStatus', 'CheckOneDrive', 'CheckSkype', 'CheckTeams', 'CheckGoogleDrive', 'CheckCopilot', 'CheckXbox', 'CheckPhoneLink', 'CheckBing', 'CheckNews', 'CheckWeather', 'CheckGetHelp', 'CheckTips', 'CheckClipchamp', 'CheckLinkedIn', 'CheckToDo', 'RemoveOneDrive', 'RemoveSkype', 'RemoveTeams', 'RemoveGoogleDrive', 'RemoveCopilot', 'RemoveXbox', 'RemovePhoneLink', 'RemoveBing', 'RemoveNews', 'RemoveWeather', 'RemoveGetHelp', 'RemoveTips', 'RemoveClipchamp', 'RemoveLinkedIn', 'RemoveToDo')]
    [string]$Command = 'GetStatus',

    [ValidateSet('Brief', 'Full', 'Table')]
    [string]$OutputFormat = 'Full'
)

function Initialize-UkrainianConsole {
    cmd /c "chcp 1251 >nul 2>&1"
    $enc = [System.Text.Encoding]::GetEncoding(1251)
    [Console]::OutputEncoding = $enc
    [Console]::InputEncoding = $enc
    $global:OutputEncoding = $enc
}

function Write-StatusLine {
    param([string]$Symbol, [string]$Text, [string]$Color = 'White')
    Write-Host "  [$Symbol] " -NoNewline -ForegroundColor $Color
    Write-Host $Text
}

function Write-ProgressLine {
    param([string]$Message, [TimeSpan]$Elapsed, [string]$Suffix = '')
    $line = "  [>] $Message  ($($Elapsed.ToString('mm\:ss')))$Suffix"
    Write-Host ("`r{0,-90}" -f $line) -NoNewline
}

function Wait-ProcessWithProgress {
    param([System.Diagnostics.Process]$Process, [string]$Message)
    if (-not $Process) { return -1 }

    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $frames = @('|', '/', '-', '\')
    $i = 0
    while (-not $Process.HasExited) {
        Write-ProgressLine -Message "$Message $($frames[$i % 4])" -Elapsed $sw.Elapsed
        $i++
        Start-Sleep -Milliseconds 400
    }
    Write-Host ""
    return $Process.ExitCode
}

function Get-UninstallEntries {
    param([string]$Pattern)

    $keys = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )

    $seen = @{}
    $items = @()
    foreach ($keyPath in $keys) {
        $entries = Get-ItemProperty $keyPath -ErrorAction SilentlyContinue | Where-Object {
            $_.DisplayName -and $_.DisplayName -match $Pattern
        }
        foreach ($entry in $entries) {
            $id = [string]$entry.DisplayName
            if ($seen.ContainsKey($id)) { continue }
            $seen[$id] = $true
            $items += [PSCustomObject]@{
                Name                 = [string]$entry.DisplayName
                Version              = [string]$entry.DisplayVersion
                UninstallString      = [string]$entry.UninstallString
                QuietUninstallString = [string]$entry.QuietUninstallString
                Path                 = [string]$entry.InstallLocation
            }
        }
    }
    return @($items | Sort-Object Name)
}

function Split-UninstallCommand {
    param([string]$Command)

    $cmd = $Command.Trim()
    if (-not $cmd) { return $null }

    if ($cmd -match '^"([^"]+)"\s*(.*)$') {
        return [PSCustomObject]@{
            Exe  = $Matches[1]
            Args = $Matches[2].Trim()
        }
    }

    $exeIndex = $cmd.LastIndexOf('.exe', [StringComparison]::OrdinalIgnoreCase)
    if ($exeIndex -ge 0) {
        $exeEnd = $exeIndex + 4
        return [PSCustomObject]@{
            Exe  = $cmd.Substring(0, $exeEnd).Trim('" ')
            Args = $cmd.Substring($exeEnd).Trim()
        }
    }

    return [PSCustomObject]@{ Exe = $null; Args = $cmd }
}

function Invoke-UninstallEntry {
    param($Item)

    $cmd = if ($Item.QuietUninstallString) { $Item.QuietUninstallString.Trim() }
           elseif ($Item.UninstallString) { $Item.UninstallString.Trim() }
           else { return $false }

    Write-Host "  [i] Запуск: $($Item.Name)" -ForegroundColor Cyan
    if ($cmd) { Write-Host "      $cmd" -ForegroundColor DarkGray }

    if ($cmd -match '(?i)msiexec') {
        $args = $cmd -replace '(?i)^(\s*"?)?msiexec\.exe(")?\s*', ''
        $proc = Start-Process -FilePath 'msiexec.exe' -ArgumentList $args -PassThru -NoNewWindow
        $code = Wait-ProcessWithProgress -Process $proc -Message $Item.Name
        return ($code -eq 0 -or $code -eq 3010)
    }

    $parts = Split-UninstallCommand -Command $cmd
    if (-not $parts.Exe) {
        $proc = Start-Process -FilePath 'cmd.exe' -ArgumentList @('/c', $cmd) -PassThru -NoNewWindow -Wait
        return ($proc.ExitCode -eq 0)
    }

    if (-not (Test-Path -LiteralPath $parts.Exe)) {
        Write-Host "  [!] Файл не знайдено: $($parts.Exe)" -ForegroundColor Yellow
        return $false
    }

    $proc = Start-Process -FilePath $parts.Exe -ArgumentList $parts.Args -PassThru -NoNewWindow
    $code = Wait-ProcessWithProgress -Process $proc -Message $Item.Name
    return ($code -eq 0 -or $code -eq 3010)
}

function Wait-RemovalSettle {
    param([scriptblock]$TestRemaining, [int]$MaxSeconds = 90)

    Write-Host ""
    Write-Host "  [i] Очікування завершення..." -ForegroundColor Cyan
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt $MaxSeconds) {
        if (-not (& $TestRemaining)) {
            Write-Host ""
            return $true
        }
        Write-ProgressLine -Message 'Перевірка результату' -Elapsed $sw.Elapsed
        Start-Sleep -Seconds 2
    }
    Write-Host ""
    return $false
}

# --- Статус: Present (Присутнє) / Disabled (Вимкнено) / Absent (Відсутнє) ---

function New-AppStatus {
    param(
        [string]$Id,
        [string]$Name,
        [ValidateSet('Present', 'Disabled', 'Absent')]
        [string]$State,
        [string]$Version = '',
        [array]$Items = @(),
        [array]$DisabledItems = @(),
        [string]$StateNote = ''
    )

    $labels = @{
        Present  = 'Присутнє'
        Disabled = 'Вимкнено'
        Absent   = 'Відсутнє'
    }

    [PSCustomObject]@{
        Id            = $Id
        Name          = $Name
        State         = $State
        StateLabel    = $labels[$State]
        Installed     = ($State -eq 'Present')
        HasRemnants   = ($State -eq 'Disabled')
        NeedsAction   = ($State -in @('Present', 'Disabled'))
        Version       = [string]$Version
        Items         = $Items
        DisabledItems = $DisabledItems
        StateNote     = $StateNote
    }
}

function Resolve-AppState {
    param(
        [bool]$Present,
        [bool]$DisabledRemnants
    )
    if ($Present) { return 'Present' }
    if ($DisabledRemnants) { return 'Disabled' }
    return 'Absent'
}

function Get-AppxAllUserStoreRegistryPath {
    return 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Appx\AppxAllUserStore\Applications'
}

function Get-AppxAllUserStoreEntries {
    param([Parameter(Mandatory)][string[]]$Patterns)

    $root = Get-AppxAllUserStoreRegistryPath
    if (-not (Test-Path -LiteralPath $root)) { return @() }

    $items = @()
    foreach ($key in (Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue)) {
        $leaf = [string]$key.PSChildName
        foreach ($pattern in $Patterns) {
            if ($leaf -match $pattern) {
                $version = ''
                if ($leaf -match '_([\d\.]+)_') { $version = $Matches[1] }
                $items += [PSCustomObject]@{
                    Name    = $leaf
                    Version = $version
                    Path    = $root
                }
                break
            }
        }
    }
    return @($items)
}

function Get-VersionFromAppxPackageName {
    param([string]$Name)

    if ([string]::IsNullOrWhiteSpace($Name)) { return '' }
    if ($Name -match '_([\d\.]+)_') { return [string]$Matches[1] }
    return ''
}

function Resolve-AppStatusVersion {
    param(
        [array]$Items = @(),
        [array]$DisabledItems = @(),
        [string[]]$AppxPatterns = @(),
        [scriptblock]$ExtraResolver = $null
    )

    foreach ($source in @($Items, $DisabledItems)) {
        $ver = ($source | Where-Object { $_.Version } | Select-Object -First 1).Version
        if ($ver) { return [string]$ver }
    }

    if ($AppxPatterns.Count -gt 0) {
        $ver = (Get-AppxAllUserStoreEntries -Patterns $AppxPatterns | Select-Object -First 1).Version
        if ($ver) { return [string]$ver }

        if (Test-IsAdministrator) {
            foreach ($pkg in (Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue)) {
                foreach ($pattern in $AppxPatterns) {
                    if ($pkg.DisplayName -notmatch $pattern) { continue }
                    $ver = Get-VersionFromAppxPackageName ([string]$pkg.PackageName)
                    if (-not $ver) { $ver = Get-VersionFromAppxPackageName ([string]$pkg.DisplayName) }
                    if ($ver) { return $ver }
                }
            }
        }

        $appsRoot = Join-Path ${env:ProgramFiles} 'WindowsApps'
        if (Test-Path -LiteralPath $appsRoot) {
            foreach ($dir in (Get-ChildItem -LiteralPath $appsRoot -Directory -ErrorAction SilentlyContinue)) {
                foreach ($pattern in $AppxPatterns) {
                    if ($dir.Name -notmatch $pattern) { continue }
                    $ver = Get-VersionFromAppxPackageName $dir.Name
                    if ($ver) { return $ver }
                }
            }
        }

        $packagesRoot = Join-Path $env:LOCALAPPDATA 'Packages'
        if (Test-Path -LiteralPath $packagesRoot) {
            foreach ($dir in (Get-ChildItem -LiteralPath $packagesRoot -Directory -ErrorAction SilentlyContinue)) {
                foreach ($pattern in $AppxPatterns) {
                    if ($dir.Name -notmatch $pattern) { continue }
                    $ver = Get-VersionFromAppxPackageName $dir.Name
                    if ($ver) { return $ver }
                }
            }
        }
    }

    if ($ExtraResolver) {
        $ver = & $ExtraResolver
        if ($ver) { return [string]$ver }
    }

    foreach ($item in $DisabledItems) {
        $ver = Get-VersionFromAppxPackageName ([string]$item.Name)
        if ($ver) { return $ver }
    }

    return ''
}

function Get-AppxPackagesByPatterns {
    param(
        [Parameter(Mandatory)][string[]]$Patterns,
        [switch]$IncludeAllUsers
    )

    $seen = @{}
    $packages = @()

    $sources = @(
        @(Get-AppxPackage -ErrorAction SilentlyContinue)
    )
    if ($IncludeAllUsers) {
        try {
            $sources += @(Get-AppxPackage -AllUsers -ErrorAction Stop)
        } catch { }
    }

    foreach ($pkg in $sources) {
        if (-not $pkg) { continue }
        foreach ($pattern in $Patterns) {
            if ($pkg.Name -match $pattern) {
                $id = [string]$pkg.PackageFullName
                if ($seen.ContainsKey($id)) { break }
                $seen[$id] = $true
                $packages += $pkg
                break
            }
        }
    }

    return @($packages | Sort-Object Name -Unique)
}

function Test-AppxPatternsPresent {
    param([Parameter(Mandatory)][string[]]$Patterns)
    return @(Get-AppxPackagesByPatterns -Patterns $Patterns).Count -gt 0
}

function Get-AppxRemnantItems {
    param([Parameter(Mandatory)][string[]]$Patterns)

    $items = @()
    foreach ($entry in (Get-AppxAllUserStoreEntries -Patterns $Patterns)) {
        $items += [PSCustomObject]@{
            Name    = "Образ Windows (AllUserStore): $($entry.Name)"
            Path    = $entry.Path
            Version = [string]$entry.Version
        }
    }

    if (Test-IsAdministrator) {
        foreach ($pkg in (Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue)) {
            foreach ($pattern in $Patterns) {
                if ($pkg.DisplayName -notmatch $pattern) { continue }
                $version = Get-VersionFromAppxPackageName ([string]$pkg.PackageName)
                if (-not $version) { $version = Get-VersionFromAppxPackageName ([string]$pkg.DisplayName) }
                $items += [PSCustomObject]@{
                    Name    = "Provisioned: $($pkg.DisplayName)"
                    Path    = ''
                    Version = $version
                }
                break
            }
        }
    }

    return @($items | Sort-Object Name -Unique)
}

function Test-AppxPatternsRemnants {
    param([Parameter(Mandatory)][string[]]$Patterns)

    if (Test-AppxPatternsPresent -Patterns $Patterns) { return $false }
    return @((Get-AppxRemnantItems -Patterns $Patterns)).Count -gt 0
}

# --- OneDrive ---

function Get-OneDriveSetupPaths {
    $paths = @()
    foreach ($entry in (Get-UninstallEntries -Pattern '^Microsoft OneDrive')) {
        if ($entry.UninstallString) {
            $parts = Split-UninstallCommand -Command $entry.UninstallString
            if ($parts.Exe) { $paths += $parts.Exe }
        }
    }

    $odRoot = Join-Path $env:LOCALAPPDATA 'Microsoft\OneDrive'
    if (Test-Path -LiteralPath $odRoot) {
        $paths += @(Get-ChildItem -LiteralPath $odRoot -Filter 'OneDriveSetup.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)
    }

    $pf86 = ${env:ProgramFiles(x86)}
    if ($pf86) {
        $paths += @(Get-ChildItem -LiteralPath (Join-Path $pf86 'Microsoft OneDrive') -Filter 'OneDriveSetup.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)
    }

    foreach ($fallback in @(
        (Join-Path $env:SystemRoot 'SysWOW64\OneDriveSetup.exe'),
        (Join-Path $env:SystemRoot 'System32\OneDriveSetup.exe')
    )) {
        if (Test-Path -LiteralPath $fallback) { $paths += $fallback }
    }

    return @($paths | Select-Object -Unique)
}

function Get-OneDriveComponents {
    $items = @()

    foreach ($entry in (Get-UninstallEntries -Pattern '^Microsoft OneDrive')) {
        $items += $entry
    }

    $userExe = Join-Path $env:LOCALAPPDATA 'Microsoft\OneDrive\OneDrive.exe'
    if ((Test-Path -LiteralPath $userExe) -and -not ($items | Where-Object { $_.Path -like '*OneDrive*' })) {
        $items += [PSCustomObject]@{
            Name                 = 'Microsoft OneDrive (користувацький)'
            Version              = (Get-Item -LiteralPath $userExe).VersionInfo.FileVersion
            UninstallString      = ''
            QuietUninstallString = ''
            Path                 = $userExe
        }
    }

    return @($items)
}

function Test-OneDriveInstalled {
    if (Get-Process -Name 'OneDrive' -ErrorAction SilentlyContinue) { return $true }
    return @(Get-OneDriveComponents).Count -gt 0
}

function Test-OneDriveDisabledRemnants {
    if (Test-OneDriveInstalled) { return $false }
    $paths = @(
        (Join-Path $env:LOCALAPPDATA 'Microsoft\OneDrive'),
        (Join-Path $env:USERPROFILE 'OneDrive')
    )
    return @($paths | Where-Object { Test-Path -LiteralPath $_ }).Count -gt 0
}

function Get-OneDriveDisabledItems {
    $items = @()
    foreach ($path in @(
        (Join-Path $env:LOCALAPPDATA 'Microsoft\OneDrive'),
        (Join-Path $env:USERPROFILE 'OneDrive')
    )) {
        if (Test-Path -LiteralPath $path) {
            $items += [PSCustomObject]@{ Name = 'Залишкова папка'; Path = $path }
        }
    }
    return @($items)
}

function Get-OneDriveStatus {
    $items = @(Get-OneDriveComponents)
    $disabledItems = @(Get-OneDriveDisabledItems)
    $state = Resolve-AppState -Present (Test-OneDriveInstalled) -DisabledRemnants (Test-OneDriveDisabledRemnants)
    $ver = Resolve-AppStatusVersion -Items $items -DisabledItems $disabledItems -ExtraResolver {
        foreach ($p in (Get-OneDriveSetupPaths)) {
            if (-not (Test-Path -LiteralPath $p)) { continue }
            return [string](Get-Item -LiteralPath $p).VersionInfo.FileVersion
        }
        $exe = Join-Path $env:LOCALAPPDATA 'Microsoft\OneDrive\OneDrive.exe'
        if (Test-Path -LiteralPath $exe) {
            return [string](Get-Item -LiteralPath $exe).VersionInfo.FileVersion
        }
        return ''
    }
    $note = if ($state -eq 'Disabled') { 'Програму видалено, залишились папки синхронізації' } else { '' }
    New-AppStatus -Id 'OneDrive' -Name 'Microsoft OneDrive' -State $state -Version $ver `
        -Items $items -DisabledItems $disabledItems -StateNote $note
}

function Invoke-RemoveOneDrive {
    Initialize-UkrainianConsole
    $items = @(Get-OneDriveComponents)

    if (-not (Test-OneDriveInstalled)) {
        Write-StatusLine 'OK' 'OneDrive не знайдено' 'Green'
        exit 0
    }

    Write-Host ""
    Write-StatusLine 'i' 'Видалення Microsoft OneDrive...' 'Cyan'
    Write-Host ""

    Get-Process -Name 'OneDrive' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 1

    $removed = $false

    foreach ($entry in ($items | Where-Object { $_.UninstallString })) {
        if (Invoke-UninstallEntry -Item $entry) { $removed = $true }
    }

    foreach ($path in (Get-OneDriveSetupPaths)) {
        if (-not (Test-Path -LiteralPath $path)) { continue }
        Write-Host "  [i] $path /uninstall /allusers" -ForegroundColor Cyan
        $proc = Start-Process -FilePath $path -ArgumentList '/uninstall', '/allusers' -PassThru -NoNewWindow
        $code = Wait-ProcessWithProgress -Process $proc -Message 'OneDrive'
        if ($code -eq 0) { $removed = $true }
    }

    Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'OneDrive' -ErrorAction SilentlyContinue
    Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'OneDriveSetup' -ErrorAction SilentlyContinue

    $ok = Wait-RemovalSettle -TestRemaining { Test-OneDriveInstalled }
    Write-Host ""
    if ($ok) {
        Write-StatusLine 'OK' 'OneDrive видалено' 'Green'
        exit 0
    }
    if ($removed) {
        Write-StatusLine '!' 'OneDrive частково видалено — перезавантажте ПК' 'Yellow'
        exit 1
    }
    Write-StatusLine '!' 'Не вдалося видалити OneDrive — спробуйте від імені адміністратора' 'Yellow'
    exit 1
}

# --- Skype ---

function Get-SkypeComponents {
    $items = @()
    $seen = @{}

    foreach ($entry in (Get-UninstallEntries -Pattern 'Skype for Business|^Skype$|SkypeMeetings|Skype \d')) {
        if ($entry.Name -match 'Component|Extensibility|Licensing') { continue }
        $items += $entry
    }

    foreach ($root in @(
        'C:\Program Files\Microsoft Office\root\Office16',
        'C:\Program Files (x86)\Microsoft Office\root\Office16',
        'C:\Program Files\Microsoft Office\Office16'
    )) {
        $lync = Join-Path $root 'lync.exe'
        if (-not (Test-Path -LiteralPath $lync)) { continue }
        $id = 'Skype for Business (Office)'
        if ($seen.ContainsKey($id)) { continue }
        $seen[$id] = $true
        $items += [PSCustomObject]@{
            Name                 = 'Skype for Business (Office)'
            Version              = (Get-Item -LiteralPath $lync).VersionInfo.FileVersion
            UninstallString      = ''
            QuietUninstallString = ''
            Path                 = $lync
        }
    }

    return @($items | Sort-Object Name)
}

function Test-SkypeInstalled { return @(Get-SkypeComponents).Count -gt 0 }

function Test-SkypeDisabledRemnants { return $false }

function Get-SkypeStatus {
    $items = @(Get-SkypeComponents)
    $ver = Resolve-AppStatusVersion -Items $items
    $present = ($items.Count -gt 0)
    $state = Resolve-AppState -Present $present -DisabledRemnants $false
    New-AppStatus -Id 'Skype' -Name 'Skype' -State $state -Version $ver -Items $items
}

function Invoke-RemoveSkype {
    Initialize-UkrainianConsole
    $items = @(Get-SkypeComponents)

    if ($items.Count -eq 0) {
        Write-StatusLine 'OK' 'Skype не знайдено' 'Green'
        exit 0
    }

    Write-Host ""
    Write-StatusLine 'i' 'Видалення Skype...' 'Cyan'
    Write-Host ""

    $officeOnly = @($items | Where-Object { -not $_.UninstallString })
    if ($officeOnly.Count -gt 0) {
        Write-Host "  [!] Skype for Business (Office) — потрібен Office ODT setup.exe" -ForegroundColor Yellow
        Write-Host "      Використайте пункт [7] в Office-інсталяторі або видаліть через Office." -ForegroundColor Yellow
        Write-Host ""
    }

    $removed = $false
    foreach ($entry in ($items | Where-Object { $_.UninstallString })) {
        if (Invoke-UninstallEntry -Item $entry) { $removed = $true }
    }

    $ok = Wait-RemovalSettle -TestRemaining { Test-SkypeInstalled }
    Write-Host ""
    if ($ok) {
        Write-StatusLine 'OK' 'Skype видалено' 'Green'
        exit 0
    }
    if ($removed) {
        Write-StatusLine '!' 'Частина компонентів Skype залишилась' 'Yellow'
        exit 1
    }
    Write-StatusLine '!' 'Не вдалося видалити Skype for Business (Office)' 'Yellow'
    exit 1
}

# --- Teams ---

function Remove-AppxPackagesByPattern {
    param([string]$Pattern, [string]$Label)

    $removed = $false
    $packages = @(
        Get-AppxPackage -ErrorAction SilentlyContinue | Where-Object { $_.Name -match $Pattern }
    )
    foreach ($pkg in $packages) {
        Write-Host "  [i] Appx: $($pkg.Name)" -ForegroundColor Cyan
        try {
            Remove-AppxPackage -Package $pkg.PackageFullName -ErrorAction Stop
            $removed = $true
            Write-Host "  [OK] $($pkg.Name) — видалено" -ForegroundColor Green
        } catch {
            Write-Host "  [!] $($pkg.Name) — $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }

    if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        return $removed
    }

    foreach ($pkg in (Get-AppxPackage -AllUsers -ErrorAction SilentlyContinue | Where-Object { $_.Name -match $Pattern })) {
        Write-Host "  [i] Appx (AllUsers): $($pkg.Name)" -ForegroundColor Cyan
        try {
            Remove-AppxPackage -Package $pkg.PackageFullName -AllUsers -ErrorAction Stop
            $removed = $true
            Write-Host "  [OK] $($pkg.Name) — видалено (AllUsers)" -ForegroundColor Green
        } catch {
            Write-Host "  [!] $($pkg.Name) — $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }

    return $removed
}

function Get-TeamsComponents {
    $items = @()
    $seen = @{}

    foreach ($entry in (Get-UninstallEntries -Pattern 'Microsoft Teams|Teams Machine-Wide|Teams Meeting')) {
        if ($entry.Name -match 'Component|Extensibility|Licensing') { continue }
        $items += $entry
    }

    $teamsPaths = @(
        (Join-Path $env:LOCALAPPDATA 'Microsoft\Teams\Update.exe'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\Teams\current\Teams.exe')
    )
    foreach ($path in $teamsPaths) {
        if (-not (Test-Path -LiteralPath $path)) { continue }
        $id = "Teams|$path"
        if ($seen.ContainsKey($id)) { continue }
        $seen[$id] = $true
        if ($path -like '*Update.exe') {
            $items += [PSCustomObject]@{
                Name                 = 'Microsoft Teams (класичний)'
                Version              = ''
                UninstallString      = "`"$path`" --uninstall -s"
                QuietUninstallString = "`"$path`" --uninstall -s"
                Path                 = $path
            }
        } else {
            $items += [PSCustomObject]@{
                Name                 = 'Microsoft Teams (класичний, файли)'
                Version              = (Get-Item -LiteralPath $path).VersionInfo.FileVersion
                UninstallString      = ''
                QuietUninstallString = ''
                Path                 = $path
            }
        }
    }

    foreach ($pkg in (Get-AppxPackage -ErrorAction SilentlyContinue | Where-Object { $_.Name -match 'MSTeams|Teams' })) {
        $id = "Appx|$($pkg.Name)"
        if ($seen.ContainsKey($id)) { continue }
        $seen[$id] = $true
        $items += [PSCustomObject]@{
            Name                 = "Microsoft Teams (Appx: $($pkg.Name))"
            Version              = [string]$pkg.Version
            UninstallString      = ''
            QuietUninstallString = ''
            Path                 = [string]$pkg.InstallLocation
            AppxPackage          = $pkg.PackageFullName
        }
    }

    return @($items | Sort-Object Name)
}

function Test-TeamsInstalled {
    if (Get-Process -Name 'Teams', 'ms-teams' -ErrorAction SilentlyContinue) { return $true }
    return @(Get-TeamsComponents).Count -gt 0
}

function Test-TeamsDisabledRemnants {
    if (Test-TeamsInstalled) { return $false }
    if (Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'Microsoft\Teams')) { return $true }
    return @(Get-AppxAllUserStoreEntries -Patterns @('MSTeams')).Count -gt 0
}

function Get-TeamsDisabledItems {
    $items = @()
    $teamsDir = Join-Path $env:LOCALAPPDATA 'Microsoft\Teams'
    if (Test-Path -LiteralPath $teamsDir) {
        $items += [PSCustomObject]@{ Name = 'Залишкова папка Teams'; Path = $teamsDir }
    }
    foreach ($entry in (Get-AppxAllUserStoreEntries -Patterns @('MSTeams'))) {
        $items += [PSCustomObject]@{
            Name    = "Образ Windows (AllUserStore): $($entry.Name)"
            Path    = $entry.Path
            Version = [string]$entry.Version
        }
    }
    return @($items)
}

function Get-TeamsStatus {
    $items = @(Get-TeamsComponents)
    $disabledItems = @(Get-TeamsDisabledItems)
    $ver = Resolve-AppStatusVersion -Items $items -DisabledItems $disabledItems -AppxPatterns @('MSTeams')
    $state = Resolve-AppState -Present (Test-TeamsInstalled) -DisabledRemnants (Test-TeamsDisabledRemnants)
    $note = if ($state -eq 'Disabled') {
        'Teams видалено для користувача; пакет або дані лишились у системі'
    } else { '' }
    New-AppStatus -Id 'Teams' -Name 'Microsoft Teams' -State $state -Version $ver `
        -Items $items -DisabledItems $disabledItems -StateNote $note
}

function Invoke-RemoveTeams {
    Initialize-UkrainianConsole
    $items = @(Get-TeamsComponents)

    if (-not (Test-TeamsInstalled)) {
        Write-StatusLine 'OK' 'Teams не знайдено' 'Green'
        exit 0
    }

    Write-Host ""
    Write-StatusLine 'i' 'Видалення Microsoft Teams...' 'Cyan'
    Write-Host ""

    Get-Process -Name 'Teams', 'ms-teams' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 1

    $removed = $false
    $step = 0
    foreach ($entry in ($items | Where-Object { $_.UninstallString })) {
        $step++
        Write-Host "  ── Крок $($step): $($entry.Name) ──" -ForegroundColor White
        if (Invoke-UninstallEntry -Item $entry) { $removed = $true }
        Write-Host ""
    }

    foreach ($entry in ($items | Where-Object { $_.AppxPackage })) {
        $step++
        Write-Host "  ── Крок $($step): $($entry.Name) ──" -ForegroundColor White
        try {
            Remove-AppxPackage -Package $entry.AppxPackage -ErrorAction Stop
            Write-Host "  [OK] $($entry.Name) — видалено" -ForegroundColor Green
            $removed = $true
        } catch {
            Write-Host "  [!] $($entry.Name) — $($_.Exception.Message)" -ForegroundColor Yellow
        }
        Write-Host ""
    }

    if (Remove-AppxPackagesByPattern -Pattern 'MSTeams' -Label 'Teams') { $removed = $true }

    $teamsDir = Join-Path $env:LOCALAPPDATA 'Microsoft\Teams'
    if ((Test-Path -LiteralPath $teamsDir) -and -not (Test-TeamsInstalled)) {
        Remove-Item -LiteralPath $teamsDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    $ok = Wait-RemovalSettle -TestRemaining { Test-TeamsInstalled }
    Write-Host ""
    if ($ok) {
        Write-StatusLine 'OK' 'Teams видалено' 'Green'
        exit 0
    }
    if ($removed) {
        Write-StatusLine '!' 'Teams частково видалено — перезавантажте ПК' 'Yellow'
        exit 1
    }
    Write-StatusLine '!' 'Не вдалося видалити Teams' 'Yellow'
    exit 1
}

# --- Google Drive ---

function Get-GoogleDriveComponents {
    $items = @()
    foreach ($entry in (Get-UninstallEntries -Pattern 'Google Drive|Google Backup and Sync|Drive File Stream')) {
        $items += $entry
    }

    $paths = @(
        (Join-Path $env:LOCALAPPDATA 'Google\DriveFS'),
        (Join-Path ${env:ProgramFiles} 'Google\Drive File Stream'),
        (Join-Path ${env:ProgramFiles(x86)} 'Google\Drive File Stream')
    )
    foreach ($path in $paths) {
        if (-not (Test-Path -LiteralPath $path)) { continue }
        if ($items | Where-Object { $_.Path -eq $path }) { continue }
        $items += [PSCustomObject]@{
            Name                 = 'Google Drive (файли)'
            Version              = ''
            UninstallString      = ''
            QuietUninstallString = ''
            Path                 = $path
        }
    }

    return @($items | Sort-Object Name -Unique)
}

function Test-GoogleDriveInstalled {
    if (Get-Process -Name 'GoogleDriveFS', 'GoogleDriveSync' -ErrorAction SilentlyContinue) { return $true }
    return @(Get-UninstallEntries -Pattern 'Google Drive|Google Backup and Sync|Drive File Stream').Count -gt 0
}

function Get-GoogleDriveDisabledItems {
    if (Test-GoogleDriveInstalled) { return @() }
    $items = @()
    foreach ($path in @(
        (Join-Path $env:LOCALAPPDATA 'Google\DriveFS'),
        (Join-Path ${env:ProgramFiles} 'Google\Drive File Stream'),
        (Join-Path ${env:ProgramFiles(x86)} 'Google\Drive File Stream')
    )) {
        if (Test-Path -LiteralPath $path) {
            $items += [PSCustomObject]@{ Name = 'Залишкові файли'; Path = $path }
        }
    }
    return @($items)
}

function Test-GoogleDriveDisabledRemnants {
    return @(Get-GoogleDriveDisabledItems).Count -gt 0
}

function Get-GoogleDriveStatus {
    $items = if (Test-GoogleDriveInstalled) { @(Get-GoogleDriveComponents) } else { @() }
    $disabledItems = @(Get-GoogleDriveDisabledItems)
    $ver = Resolve-AppStatusVersion -Items $items -DisabledItems $disabledItems -ExtraResolver {
        foreach ($path in @(
            (Join-Path $env:LOCALAPPDATA 'Google\DriveFS'),
            (Join-Path ${env:ProgramFiles} 'Google\Drive File Stream'),
            (Join-Path ${env:ProgramFiles(x86)} 'Google\Drive File Stream')
        )) {
            if (-not (Test-Path -LiteralPath $path)) { continue }
            $exe = Get-ChildItem -LiteralPath $path -Filter 'GoogleDriveFS.exe' -Recurse -ErrorAction SilentlyContinue |
                Select-Object -First 1
            if ($exe) { return [string]$exe.VersionInfo.FileVersion }
        }
        return ''
    }
    $state = Resolve-AppState -Present (Test-GoogleDriveInstalled) -DisabledRemnants (Test-GoogleDriveDisabledRemnants)
    $note = if ($state -eq 'Disabled') { 'Програму видалено, залишились файли на диску' } else { '' }
    New-AppStatus -Id 'GoogleDrive' -Name 'Google Drive' -State $state -Version $ver `
        -Items $items -DisabledItems $disabledItems -StateNote $note
}

function Invoke-RemoveGoogleDrive {
    Initialize-UkrainianConsole
    $items = @(Get-GoogleDriveComponents)

    if ($items.Count -eq 0) {
        Write-StatusLine 'OK' 'Google Drive не знайдено' 'Green'
        exit 0
    }

    Write-Host ""
    Write-StatusLine 'i' 'Видалення Google Drive...' 'Cyan'
    Write-Host ""

    Get-Process -Name 'GoogleDriveFS', 'GoogleDriveSync' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

    $removed = $false
    foreach ($entry in ($items | Where-Object { $_.UninstallString })) {
        if (Invoke-UninstallEntry -Item $entry) { $removed = $true }
    }

    $ok = Wait-RemovalSettle -TestRemaining { Test-GoogleDriveInstalled }
    Write-Host ""
    if ($ok) {
        Write-StatusLine 'OK' 'Google Drive видалено' 'Green'
        exit 0
    }
    if ($removed) {
        Write-StatusLine '!' 'Google Drive частково видалено — перезавантажте ПК' 'Yellow'
        exit 1
    }
    Write-StatusLine '!' 'Не знайдено деінсталятор — видаліть через Параметри Windows' 'Yellow'
    exit 1
}

# --- Copilot ---

function Get-CopilotAppxPatterns {
    return @(
        'Microsoft\.Copilot',
        'Microsoft\.Windows\.Ai\.Copilot',
        'Microsoft\.Windows\.Ai',
        'MicrosoftWindows\.Client\.WebExperience',
        'Microsoft\.MicrosoftOfficeHub'
    )
}

function Get-CopilotSearchPatterns {
    return @(
        'Copilot',
        'Microsoft\.MicrosoftOfficeHub',
        'MicrosoftWindows\.Client\.WebExperience',
        'Microsoft\.Copilot',
        'Microsoft\.Windows\.Ai'
    )
}

function Get-CopilotLayoutRegexes {
    return @(
        ',\{"applicationId":"(?:Microsoft\.MicrosoftOfficeHub|Microsoft\.Copilot|MicrosoftWindows\.Client\.WebExperience|Microsoft\.Windows\.Ai)[^"]*"[^\}]*"targetedContentTileId":"[^"]+"\}',
        '\{"applicationId":"(?:Microsoft\.MicrosoftOfficeHub|Microsoft\.Copilot|MicrosoftWindows\.Client\.WebExperience|Microsoft\.Windows\.Ai)[^"]*"[^\}]*"targetedContentTileId":"[^"]+"\},'
    )
}

function Test-CopilotTaskbarButtonEnabled {
    $val = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' `
        -Name 'ShowCopilotButton' -ErrorAction SilentlyContinue
    if (-not $val -or $null -eq $val.ShowCopilotButton) { return $false }
    return ([int]$val.ShowCopilotButton -ne 0)
}

function Get-CopilotAppxPackages {
    param([switch]$AllUsers)

    $patterns = Get-CopilotAppxPatterns
    $packages = @()

    $source = if ($AllUsers) {
        Get-AppxPackage -AllUsers -ErrorAction SilentlyContinue
    } else {
        Get-AppxPackage -ErrorAction SilentlyContinue
    }

    foreach ($pkg in $source) {
        foreach ($pattern in $patterns) {
            if ($pkg.Name -match $pattern) {
                $packages += $pkg
                break
            }
        }
    }

    return @($packages | Sort-Object Name -Unique)
}

function Test-CopilotPolicyDisabled {
    $paths = @(
        'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot',
        'HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot'
    )
    foreach ($path in $paths) {
        $val = Get-ItemProperty -Path $path -Name 'TurnOffWindowsCopilot' -ErrorAction SilentlyContinue
        if ($val -and $val.TurnOffWindowsCopilot -eq 1) { return $true }
    }
    return $false
}

function Get-CopilotComponents {
    $items = @()
    $seen = @{}

    foreach ($pkg in (Get-CopilotAppxPackages)) {
        $id = "Appx|$($pkg.PackageFullName)"
        if ($seen.ContainsKey($id)) { continue }
        $seen[$id] = $true
        $items += [PSCustomObject]@{
            Name        = "Copilot (Appx: $($pkg.Name))"
            Version     = [string]$pkg.Version
            Path        = [string]$pkg.InstallLocation
            AppxPackage = [string]$pkg.PackageFullName
        }
    }

    foreach ($entry in (Get-UninstallEntries -Pattern 'Copilot')) {
        $id = "Reg|$($entry.Name)"
        if ($seen.ContainsKey($id)) { continue }
        $seen[$id] = $true
        $items += $entry
    }

    foreach ($pin in (Get-ProgrammableTilePinItems -SearchPatterns (Get-CopilotSearchPatterns))) {
        $id = "Pin|$($pin.Path)"
        if ($seen.ContainsKey($id)) { continue }
        $seen[$id] = $true
        $items += [PSCustomObject]@{
            Name    = $pin.Name
            Version = ''
            Path    = $pin.Path
        }
    }

    if (Test-CopilotTaskbarButtonEnabled) {
        $items += [PSCustomObject]@{
            Name    = 'Кнопка Copilot на панелі задач'
            Version = ''
            Path    = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced\ShowCopilotButton'
        }
    }

    return @($items)
}

function Test-CopilotInstalled {
    if (@(Get-CopilotAppxPackages).Count -gt 0) { return $true }
    if (@(Get-UninstallEntries -Pattern '^Microsoft Copilot|Copilot$').Count -gt 0) { return $true }
    if (Test-ProgrammableTilePinPresent -SearchPatterns (Get-CopilotSearchPatterns)) { return $true }
    if (Test-CopilotTaskbarButtonEnabled) { return $true }
    return $false
}

function Test-CopilotDisabledRemnants {
    if (Test-CopilotInstalled) { return $false }
    if (Test-Path -LiteralPath 'C:\Program Files (x86)\Microsoft\Copilot') { return $true }
    return @(Get-AppxRemnantItems -Patterns (Get-CopilotAppxPatterns)).Count -gt 0
}

function Get-CopilotDisabledItems {
    $items = @()
    if (Test-CopilotPolicyDisabled) {
        $items += [PSCustomObject]@{ Name = 'Політика TurnOffWindowsCopilot'; Path = 'HKLM/HKCU\...\WindowsCopilot' }
    }
    $copilotPf = 'C:\Program Files (x86)\Microsoft\Copilot'
    if (Test-Path -LiteralPath $copilotPf) {
        $items += [PSCustomObject]@{ Name = 'Залишкова папка Copilot'; Path = $copilotPf }
    }
    $items += @(Get-AppxRemnantItems -Patterns (Get-CopilotAppxPatterns))
    return @($items | Sort-Object Name -Unique)
}

function Get-CopilotStatus {
    $items = if (Test-CopilotInstalled) { @(Get-CopilotComponents) } else { @() }
    $disabledItems = @(Get-CopilotDisabledItems)
    $ver = Resolve-AppStatusVersion -Items $items -DisabledItems $disabledItems -AppxPatterns (Get-CopilotAppxPatterns)
    $state = Resolve-AppState -Present (Test-CopilotInstalled) -DisabledRemnants (Test-CopilotDisabledRemnants)
    $note = if ($state -eq 'Disabled') {
        'Copilot / M365 Copilot видалено; залишився provisioned-пакет у образі Windows'
    } elseif ($state -eq 'Absent' -and (Test-CopilotPolicyDisabled)) {
        'Copilot вимкнено політиками Windows'
    } else { '' }
    New-AppStatus -Id 'Copilot' -Name 'Microsoft Copilot / M365 Copilot' -State $state -Version $ver `
        -Items $items -DisabledItems $disabledItems -StateNote $note
}

function Test-CopilotNeedsRemoval {
    return (Test-CopilotInstalled) -or (Test-CopilotDisabledRemnants)
}

function Disable-CopilotPolicies {
    Write-Host "  [i] Вимкнення Copilot через політики Windows..." -ForegroundColor Cyan

    $paths = @('HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot')
    if (Test-IsAdministrator) {
        $paths = @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot') + $paths
    }

    foreach ($path in $paths) {
        try {
            if (-not (Test-Path -LiteralPath $path)) {
                New-Item -Path $path -Force -ErrorAction Stop | Out-Null
            }
            Set-ItemProperty -Path $path -Name 'TurnOffWindowsCopilot' -Value 1 -Type DWord -Force -ErrorAction Stop
        } catch {
            Write-Host "  [!] $path — $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }

    try {
        Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' `
            -Name 'ShowCopilotButton' -Value 0 -Type DWord -Force -ErrorAction Stop
    } catch {
        Write-Host "  [!] ShowCopilotButton — $($_.Exception.Message)" -ForegroundColor Yellow
    }

    Write-Host "  [OK] Політики Copilot застосовано" -ForegroundColor Green
}

function Remove-ProvisionedCopilotPackages {
    $patterns = Get-CopilotAppxPatterns
    $removed = $false

    foreach ($pkg in (Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue)) {
        $match = $false
        foreach ($pattern in $patterns) {
            if ($pkg.DisplayName -match $pattern) { $match = $true; break }
        }
        if (-not $match) { continue }

        Write-Host "  [i] Provisioned: $($pkg.DisplayName)" -ForegroundColor Cyan
        try {
            Remove-AppxProvisionedPackage -Online -PackageName $pkg.PackageName -ErrorAction Stop
            Write-Host "  [OK] $($pkg.DisplayName) — видалено з образу Windows" -ForegroundColor Green
            $removed = $true
        } catch {
            Write-Host "  [!] $($pkg.DisplayName) — $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }

    return $removed
}

function Invoke-RemoveCopilot {
    Initialize-UkrainianConsole

    if (-not (Test-CopilotNeedsRemoval)) {
        Write-StatusLine 'OK' 'Copilot / M365 Copilot не знайдено' 'Green'
        Disable-CopilotPolicies
        exit 0
    }

    Write-Host ""
    if (Test-CopilotInstalled) {
        Write-StatusLine 'i' 'Повне видалення Microsoft Copilot / M365 Copilot (OfficeHub)...' 'Cyan'
    } else {
        Write-StatusLine 'i' 'Copilot частково видалено — прибираємо залишки (OfficeHub, образ Windows)...' 'Cyan'
    }
    Write-Host ""

    Get-Process -Name 'Copilot', 'Microsoft.Copilot', 'WebExperienceHostApp', 'OfficeHub' -ErrorAction SilentlyContinue |
        Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 1

    $removed = $false
    $step = 0
    $patterns = Get-CopilotAppxPatterns
    $pattern = ($patterns -join '|')
    $searchPatterns = Get-CopilotSearchPatterns

    if (Test-ProgrammableTilePinPresent -SearchPatterns $searchPatterns) {
        $step++
        Write-Host "  ── Крок $($step): закріплення в меню Пуск ──" -ForegroundColor White
        if (Remove-ProgrammableTilePins -SearchPatterns $searchPatterns -LayoutRegexes (Get-CopilotLayoutRegexes) -Label 'Copilot / M365 Copilot') {
            $removed = $true
        }
        Write-Host ""
    }

    if (@(Get-CopilotAppxPackages).Count -gt 0) {
        foreach ($pkg in @(Get-CopilotAppxPackages)) {
            $step++
            Write-Host "  ── Крок $($step): $($pkg.Name) ──" -ForegroundColor White
            try {
                Remove-AppxPackage -Package $pkg.PackageFullName -ErrorAction Stop
                Write-Host "  [OK] $($pkg.Name) — видалено" -ForegroundColor Green
                $removed = $true
            } catch {
                Write-Host "  [!] $($pkg.Name) — $($_.Exception.Message)" -ForegroundColor Yellow
            }
            Write-Host ""
        }
    } elseif (Test-AppxPatternsRemnants -Patterns $patterns) {
        Write-Host "  ── Крок 1: Appx / образ Windows ──" -ForegroundColor White
        if (Remove-AppxPackagesByPattern -Pattern $pattern -Label 'Copilot / M365 Copilot') { $removed = $true }
        Write-Host ""
    }

    if (Test-IsAdministrator) {
        foreach ($pkg in (Get-CopilotAppxPackages -AllUsers)) {
            $step++
            Write-Host "  ── Крок $($step): $($pkg.Name) (AllUsers) ──" -ForegroundColor White
            try {
                Remove-AppxPackage -Package $pkg.PackageFullName -AllUsers -ErrorAction Stop
                Write-Host "  [OK] $($pkg.Name) — видалено (AllUsers)" -ForegroundColor Green
                $removed = $true
            } catch {
                Write-Host "  [!] $($pkg.Name) — $($_.Exception.Message)" -ForegroundColor Yellow
            }
            Write-Host ""
        }

        if (Remove-ProvisionedCopilotPackages) { $removed = $true }
    } elseif (Test-AppxPatternsRemnants -Patterns $patterns) {
        Write-Host "  [!] Для видалення з образу Windows потрібні права адміністратора" -ForegroundColor Yellow
        Write-Host ""
    }

    foreach ($entry in (Get-UninstallEntries -Pattern 'Copilot' | Where-Object { $_.UninstallString })) {
        $step++
        Write-Host "  ── Крок $($step): $($entry.Name) ──" -ForegroundColor White
        if (Invoke-UninstallEntry -Item $entry) { $removed = $true }
        Write-Host ""
    }

    Disable-CopilotPolicies
    Restart-WindowsShellUI

    $stillInstalled = Test-CopilotInstalled
    $stillRemnants = Test-AppxPatternsRemnants -Patterns $patterns
    Write-Host ""
    if (-not $stillInstalled -and -not $stillRemnants) {
        Write-StatusLine 'OK' 'Copilot / M365 Copilot повністю видалено або вимкнено' 'Green'
        Write-Host "  Перезавантажте ПК, якщо Copilot ще видно в меню «Пуск» або на панелі задач." -ForegroundColor Gray
        exit 0
    }
    if (-not $stillInstalled -and $stillRemnants) {
        Write-StatusLine '!' 'Copilot видалено для користувача; пакет лишився в образі Windows — запустіть від адміністратора' 'Yellow'
        exit 1
    }
    if ($removed) {
        Write-StatusLine '!' 'Copilot частково видалено — перезавантажте ПК' 'Yellow'
        exit 1
    }
    Write-StatusLine '!' 'Не вдалося видалити Copilot — запустіть від адміністратора' 'Yellow'
    exit 1
}

# --- Xbox ---

function Get-XboxAppxPatterns {
    return @(
        'Microsoft\.Xbox',
        'Microsoft\.GamingApp',
        'Microsoft\.GamingServices',
        'Microsoft\.GameBar',
        'Microsoft\.GameOverlay',
        'XboxGameCallableUI'
    )
}

function Get-XboxServiceNames {
    return @('XblAuthManager', 'XblGameSave', 'XboxGipSvc', 'XboxNetApiSvc')
}

function Get-XboxAppxPackages {
    param([switch]$AllUsers)

    $patterns = Get-XboxAppxPatterns
    $packages = @()
    $source = if ($AllUsers) {
        Get-AppxPackage -AllUsers -ErrorAction SilentlyContinue
    } else {
        Get-AppxPackage -ErrorAction SilentlyContinue
    }

    foreach ($pkg in $source) {
        foreach ($pattern in $patterns) {
            if ($pkg.Name -match $pattern) {
                $packages += $pkg
                break
            }
        }
    }

    return @($packages | Sort-Object Name -Unique)
}

function Test-IsAdministrator {
    return ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Restart-WindowsShellUI {
    Get-Process -Name 'StartMenuExperienceHost', 'ShellExperienceHost', 'SearchHost' -ErrorAction SilentlyContinue |
        Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 1
}

function Test-GameBarEnabled {
    $paths = @(
        @{ Path = 'HKCU:\System\GameConfigStore'; Name = 'GameDVR_Enabled' },
        @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR'; Name = 'AppCaptureEnabled' }
    )
    foreach ($item in $paths) {
        $val = Get-ItemProperty -Path $item.Path -Name $item.Name -ErrorAction SilentlyContinue
        if ($val -and $null -ne $val.($item.Name) -and [int]$val.($item.Name) -ne 0) {
            return $true
        }
    }
    return $false
}

function Get-XboxComponents {
    $items = @()
    $seen = @{}

    foreach ($pkg in (Get-XboxAppxPackages)) {
        $id = "Appx|$($pkg.PackageFullName)"
        if ($seen.ContainsKey($id)) { continue }
        $seen[$id] = $true
        $items += [PSCustomObject]@{
            Name        = "Xbox (Appx: $($pkg.Name))"
            Version     = [string]$pkg.Version
            Path        = [string]$pkg.InstallLocation
            AppxPackage = [string]$pkg.PackageFullName
        }
    }

    foreach ($entry in (Get-UninstallEntries -Pattern 'Xbox|Game Bar|Gaming Services|Gaming App')) {
        $id = "Reg|$($entry.Name)"
        if ($seen.ContainsKey($id)) { continue }
        $seen[$id] = $true
        $items += $entry
    }

    if (Test-GameBarEnabled) {
        $items += [PSCustomObject]@{
            Name    = 'Xbox Game Bar (увімкнено)'
            Version = ''
            Path    = 'HKCU\System\GameConfigStore'
        }
    }

    return @($items)
}

function Test-XboxInstalled {
    $userApps = @(Get-XboxAppxPackages | Where-Object {
        $_.InstallLocation -notlike '*\Windows\SystemApps\*'
    })
    if ($userApps.Count -gt 0) { return $true }
    if (@(Get-UninstallEntries -Pattern 'Xbox|Game Bar|Gaming Services|Gaming App').Count -gt 0) { return $true }
    if (Test-GameBarEnabled) { return $true }
    return $false
}

function Get-XboxSystemRemnants {
    $packages = @(Get-XboxAppxPackages)
    if (Test-IsAdministrator) {
        $packages += @(Get-XboxAppxPackages -AllUsers)
    }
    return @($packages | Where-Object {
        $_.InstallLocation -like '*\Windows\SystemApps\*'
    } | Sort-Object Name -Unique)
}

function Get-XboxDisabledItems {
    $items = @()
    foreach ($pkg in (Get-XboxSystemRemnants)) {
        $items += [PSCustomObject]@{
            Name    = "Системний залишок: $($pkg.Name)"
            Path    = [string]$pkg.InstallLocation
            Version = [string]$pkg.Version
        }
    }
    foreach ($svcName in (Get-XboxServiceNames)) {
        $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue
        if (-not $svc) { continue }
        $items += [PSCustomObject]@{
            Name = "Служба: $svcName ($($svc.StartType))"
            Path = 'services.msc'
        }
    }
    if (-not (Test-GameBarEnabled)) {
        $items += [PSCustomObject]@{
            Name = 'Game Bar заблоковано (реєстр/політика)'
            Path = 'HKCU\System\GameConfigStore'
        }
    }
    return @($items)
}

function Test-XboxDisabledRemnants {
    if (Test-XboxInstalled) { return $false }
    return @(Get-XboxDisabledItems).Count -gt 0
}

function Get-XboxStatus {
    $presentItems = @()
    if (Test-XboxInstalled) {
        foreach ($pkg in (Get-XboxAppxPackages | Where-Object {
            $_.InstallLocation -notlike '*\Windows\SystemApps\*'
        })) {
            $presentItems += [PSCustomObject]@{
                Name    = "Xbox (Appx: $($pkg.Name))"
                Version = [string]$pkg.Version
                Path    = [string]$pkg.InstallLocation
            }
        }
        foreach ($entry in (Get-UninstallEntries -Pattern 'Xbox|Game Bar|Gaming Services|Gaming App')) {
            $presentItems += $entry
        }
        if (Test-GameBarEnabled) {
            $presentItems += [PSCustomObject]@{
                Name    = 'Xbox Game Bar (активний)'
                Version = ''
                Path    = 'HKCU\System\GameConfigStore'
            }
        }
    }

    $disabledItems = @(Get-XboxDisabledItems)
    $ver = Resolve-AppStatusVersion -Items $presentItems -DisabledItems $disabledItems `
        -AppxPatterns (Get-XboxAppxPatterns) -ExtraResolver {
        $v = (Get-XboxSystemRemnants | Select-Object -First 1).Version
        if ($v) { return [string]$v }
        return ''
    }
    $state = Resolve-AppState -Present (Test-XboxInstalled) -DisabledRemnants (Test-XboxDisabledRemnants)
    $note = if ($state -eq 'Disabled') {
        'Xbox App видалено; залишились служби Windows або системні файли (видалення заборонено Microsoft)'
    } else { '' }
    New-AppStatus -Id 'Xbox' -Name 'Microsoft Xbox / Game Bar' -State $state -Version ([string]$ver) `
        -Items $presentItems -DisabledItems $disabledItems -StateNote $note
}

function Remove-GameBarRegistry {
    Write-Host "  [i] Видалення записів Game Bar з реєстру..." -ForegroundColor Cyan

    foreach ($path in @(
        'HKCU:\System\GameConfigStore',
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR'
    )) {
        if (-not (Test-Path -LiteralPath $path)) {
            New-Item -Path $path -Force -ErrorAction SilentlyContinue | Out-Null
        }
    }

    Set-ItemProperty -Path 'HKCU:\System\GameConfigStore' -Name 'GameDVR_Enabled' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
    Set-ItemProperty -Path 'HKCU:\System\GameConfigStore' -Name 'AppCaptureEnabled' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
    Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' -Name 'AppCaptureEnabled' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
    Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' -Name 'GameDVR_Enabled' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue

    foreach ($path in @(
        'HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR',
        'HKCU:\Software\Policies\Microsoft\Windows\GameDVR'
    )) {
        try {
            if (-not (Test-Path -LiteralPath $path)) { New-Item -Path $path -Force | Out-Null }
            Set-ItemProperty -Path $path -Name 'AllowGameDVR' -Value 0 -Type DWord -Force
        } catch {
            Write-Host "  [!] GameDVR ($path): $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }

    Write-Host "  [OK] Записи Game Bar видалено / заблоковано" -ForegroundColor Green
}

function Remove-XboxWindowsComponents {
    $removed = $false

    foreach ($cap in (Get-WindowsCapability -Online -ErrorAction SilentlyContinue | Where-Object {
        $_.Name -match 'Xbox|Game\.|Gaming' -and $_.State -eq 'Installed'
    })) {
        Write-Host "  [i] Windows Capability: $($cap.Name)" -ForegroundColor Cyan
        try {
            Remove-WindowsCapability -Online -Name $cap.Name -ErrorAction Stop | Out-Null
            Write-Host "  [OK] $($cap.Name) — видалено з Windows" -ForegroundColor Green
            $removed = $true
        } catch {
            Write-Host "  [!] $($cap.Name) — $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }

    foreach ($feat in (Get-WindowsOptionalFeature -Online -ErrorAction SilentlyContinue | Where-Object {
        ($_.FeatureName -match 'Xbox|GameBar|Gaming') -and $_.State -eq 'Enabled'
    })) {
        Write-Host "  [i] Windows Feature: $($feat.FeatureName)" -ForegroundColor Cyan
        try {
            Disable-WindowsOptionalFeature -Online -FeatureName $feat.FeatureName -Remove -NoRestart -ErrorAction Stop | Out-Null
            Write-Host "  [OK] $($feat.FeatureName) — видалено" -ForegroundColor Green
            $removed = $true
        } catch {
            Write-Host "  [!] $($feat.FeatureName) — $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }

    return $removed
}

function Remove-XboxLeftoverFolders {
    $removed = $false
    $paths = @(
        (Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.XboxApp*'),
        (Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.GamingApp*'),
        (Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.XboxGamingOverlay*'),
        (Join-Path $env:ProgramData 'Microsoft\XboxApp'),
        (Join-Path ${env:ProgramFiles} 'WindowsApps\Microsoft.Xbox*'),
        (Join-Path ${env:ProgramFiles} 'WindowsApps\Microsoft.GamingApp*'),
        (Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\*\BHO\Microsoft.XboxApp')
    )

    foreach ($pattern in $paths) {
        foreach ($folder in (Get-Item -Path $pattern -ErrorAction SilentlyContinue)) {
            Write-Host "  [i] Папка: $($folder.FullName)" -ForegroundColor Cyan
            try {
                Remove-Item -LiteralPath $folder.FullName -Recurse -Force -ErrorAction Stop
                Write-Host "  [OK] Видалено" -ForegroundColor Green
                $removed = $true
            } catch {
                Write-Host "  [!] $($_.Exception.Message)" -ForegroundColor Yellow
            }
        }
    }

    return $removed
}

function Stop-XboxServices {
    Write-Host "  [i] Зупинка служб Xbox перед видаленням..." -ForegroundColor Cyan
    foreach ($svcName in (Get-XboxServiceNames)) {
        $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue
        if (-not $svc) { continue }
        if ($svc.Status -eq 'Running') {
            Stop-Service -Name $svcName -Force -ErrorAction SilentlyContinue
            Write-Host "  [OK] $svcName — зупинено" -ForegroundColor Green
        }
    }
}

function Remove-ProvisionedXboxPackages {
    $patterns = Get-XboxAppxPatterns
    $removed = $false

    foreach ($pkg in (Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue)) {
        $match = $false
        foreach ($pattern in $patterns) {
            if ($pkg.DisplayName -match $pattern) { $match = $true; break }
        }
        if (-not $match) { continue }

        Write-Host "  [i] Provisioned: $($pkg.DisplayName)" -ForegroundColor Cyan
        try {
            Remove-AppxProvisionedPackage -Online -PackageName $pkg.PackageName -ErrorAction Stop
            Write-Host "  [OK] $($pkg.DisplayName) — видалено з образу Windows" -ForegroundColor Green
            $removed = $true
        } catch {
            Write-Host "  [!] $($pkg.DisplayName) — $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }

    return $removed
}

function Invoke-RemoveXbox {
    Initialize-UkrainianConsole

    if (-not (Test-IsAdministrator)) {
        Write-Host ""
        Write-StatusLine '!' 'Для ПОВНОГО видалення Xbox потрібен запуск від адміністратора!' 'Red'
        Write-Host "  Запустіть Remove-Apps.bat → ПКМ → Запуск від імені адміністратора → [6]" -ForegroundColor Yellow
        exit 1
    }

    if (-not (Test-XboxInstalled)) {
        Write-StatusLine 'OK' 'Xbox не знайдено — програми вже видалені' 'Green'
        exit 0
    }

    Write-Host ""
    Write-StatusLine 'i' 'Повне видалення Microsoft Xbox / Game Bar...' 'Cyan'
    Write-Host "  (Appx, компоненти Windows, папки, деінсталятори)" -ForegroundColor Gray
    Write-Host ""

    Get-Process -Name 'GameBar', 'GameBarFTServer', 'XboxApp', 'XboxGameBarWidgets' -ErrorAction SilentlyContinue |
        Stop-Process -Force -ErrorAction SilentlyContinue
    Stop-XboxServices
    Start-Sleep -Seconds 1

    $removed = $false
    $step = 0

    foreach ($entry in (Get-UninstallEntries -Pattern 'Xbox|Game Bar|Gaming Services|Gaming App' | Where-Object { $_.UninstallString })) {
        $step++
        Write-Host "  ── Крок $($step): $($entry.Name) ──" -ForegroundColor White
        if (Invoke-UninstallEntry -Item $entry) { $removed = $true }
        Write-Host ""
    }

    foreach ($pkg in (Get-XboxAppxPackages)) {
        $step++
        Write-Host "  ── Крок $($step): $($pkg.Name) ──" -ForegroundColor White
        try {
            Remove-AppxPackage -Package $pkg.PackageFullName -ErrorAction Stop
            Write-Host "  [OK] $($pkg.Name) — видалено" -ForegroundColor Green
            $removed = $true
        } catch {
            Write-Host "  [!] $($pkg.Name) — $($_.Exception.Message)" -ForegroundColor Yellow
        }
        Write-Host ""
    }

    foreach ($pkg in (Get-XboxAppxPackages -AllUsers)) {
        $step++
        Write-Host "  ── Крок $($step): $($pkg.Name) (AllUsers) ──" -ForegroundColor White
        try {
            Remove-AppxPackage -Package $pkg.PackageFullName -AllUsers -ErrorAction Stop
            Write-Host "  [OK] $($pkg.Name) — видалено (AllUsers)" -ForegroundColor Green
            $removed = $true
        } catch {
            Write-Host "  [!] $($pkg.Name) — $($_.Exception.Message)" -ForegroundColor Yellow
        }
        Write-Host ""
    }

    if (Remove-ProvisionedXboxPackages) { $removed = $true }
    if (Remove-XboxWindowsComponents) { $removed = $true }
    if (Remove-XboxLeftoverFolders) { $removed = $true }

    Write-Host ""
    Remove-GameBarRegistry

    $ok = Wait-RemovalSettle -TestRemaining { Test-XboxInstalled }
    Write-Host ""

    $leftAppx = @(Get-XboxAppxPackages -AllUsers)
    if ($ok) {
        Write-StatusLine 'OK' 'Xbox / Game Bar — програми видалено з системи' 'Green'
        $remnants = @(Get-XboxSystemRemnants)
        if ($remnants.Count -gt 0) {
            Write-Host ""
            Write-Host "  [i] Windows залишив системний файл (Microsoft забороняє видалення):" -ForegroundColor Gray
            foreach ($p in $remnants) { Write-Host "      - $($p.Name)  ($($p.InstallLocation))" -ForegroundColor DarkGray }
            Write-Host "  Це НЕ Xbox App і НЕ Game Bar — Win+G не працює, ігор немає." -ForegroundColor Gray
        }
        Write-Host "  Перезавантажте ПК." -ForegroundColor Gray
        exit 0
    }
    if ($removed) {
        Write-StatusLine '!' 'Частина компонентів Xbox видалена — перезавантажте ПК' 'Yellow'
        if ($leftAppx.Count -gt 0) {
            Write-Host "  [!] Windows не дозволив видалити:" -ForegroundColor Yellow
            foreach ($p in $leftAppx) { Write-Host "      - $($p.Name)" -ForegroundColor DarkYellow }
        }
        exit 1
    }
    Write-StatusLine '!' 'Не вдалося видалити Xbox' 'Yellow'
    exit 1
}

# --- Phone Link (Your Phone) ---

function Get-PhoneLinkAppxPatterns {
    return @(
        'Microsoft\.YourPhone',
        'MicrosoftWindows\.CrossDevice',
        'Microsoft\.PhoneLink',
        'YourPhone'
    )
}

function Get-PhoneLinkServiceNames {
    return @('PhoneSvc', 'CDPUserSvc')
}

function Get-PhoneLinkServices {
    $services = @()
    foreach ($pattern in (Get-PhoneLinkServiceNames)) {
        $services += @(Get-Service -Name "$pattern*" -ErrorAction SilentlyContinue)
    }
    return @($services | Sort-Object Name -Unique)
}

function Get-PhoneLinkAppxPackages {
    param([switch]$AllUsers)

    $patterns = Get-PhoneLinkAppxPatterns
    $packages = @()
    $source = if ($AllUsers -and (Test-IsAdministrator)) {
        Get-AppxPackage -AllUsers -ErrorAction SilentlyContinue
    } else {
        Get-AppxPackage -ErrorAction SilentlyContinue
    }

    foreach ($pkg in $source) {
        foreach ($pattern in $patterns) {
            if ($pkg.Name -match $pattern) {
                $packages += $pkg
                break
            }
        }
    }

    return @($packages | Sort-Object Name -Unique)
}

function Test-PhoneLinkInstalled {
    if (@(Get-PhoneLinkAppxPackages).Count -gt 0) { return $true }
    if (@(Get-UninstallEntries -Pattern 'Phone Link|Your Phone|YourPhone|Смартфон').Count -gt 0) { return $true }
    if (Get-Process -Name 'YourPhoneApp', 'PhoneExperienceHost', 'CrossDeviceService' -ErrorAction SilentlyContinue) { return $true }
    return $false
}

function Get-PhoneLinkLeftoverPaths {
    $paths = @(
        (Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.YourPhone*'),
        (Join-Path $env:LOCALAPPDATA 'Packages\MicrosoftWindows.CrossDevice*'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\YourPhone'),
        (Join-Path $env:LOCALAPPDATA 'ConnectedDevicesPlatform')
    )
    $found = @()
    foreach ($pattern in $paths) {
        foreach ($item in (Get-Item -Path $pattern -ErrorAction SilentlyContinue)) {
            $found += $item.FullName
        }
    }
    return @($found | Select-Object -Unique)
}

function Test-PhoneLinkDisabledRemnants {
    if (Test-PhoneLinkInstalled) { return $false }
    if (@(Get-PhoneLinkLeftoverPaths).Count -gt 0) { return $true }
    foreach ($svcName in (Get-PhoneLinkServiceNames)) {
        $svc = Get-Service -Name "$svcName*" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($svc -and $svc.StartType -ne 'Disabled') { return $true }
    }
    return @(Get-AppxRemnantItems -Patterns (Get-PhoneLinkAppxPatterns)).Count -gt 0
}

function Get-PhoneLinkDisabledItems {
    if (Test-PhoneLinkInstalled) { return @() }

    $items = @()
    foreach ($path in (Get-PhoneLinkLeftoverPaths)) {
        $items += [PSCustomObject]@{ Name = 'Залишкова папка'; Path = $path }
    }
    foreach ($svc in (Get-PhoneLinkServices)) {
        if ($svc.StartType -eq 'Disabled') { continue }
        $items += [PSCustomObject]@{
            Name = "Служба: $($svc.Name) ($($svc.StartType))"
            Path = 'services.msc'
        }
    }
    $items += @(Get-AppxRemnantItems -Patterns (Get-PhoneLinkAppxPatterns))
    return @($items | Sort-Object Name -Unique)
}

function Get-PhoneLinkStatus {
    $items = @()
    foreach ($pkg in (Get-PhoneLinkAppxPackages)) {
        $items += [PSCustomObject]@{
            Name    = "Phone Link (Appx: $($pkg.Name))"
            Version = [string]$pkg.Version
            Path    = [string]$pkg.InstallLocation
        }
    }
    foreach ($entry in (Get-UninstallEntries -Pattern 'Phone Link|Your Phone|YourPhone|Смартфон')) {
        $items += $entry
    }

    $disabledItems = @(Get-PhoneLinkDisabledItems)
    $ver = Resolve-AppStatusVersion -Items $items -DisabledItems $disabledItems -AppxPatterns (Get-PhoneLinkAppxPatterns)
    $state = Resolve-AppState -Present (Test-PhoneLinkInstalled) -DisabledRemnants (Test-PhoneLinkDisabledRemnants)
    $note = if ($state -eq 'Disabled') { 'Phone Link видалено; залишились папки або служба PhoneSvc' } else { '' }
    New-AppStatus -Id 'PhoneLink' -Name 'Phone Link (Смартфон)' -State $state -Version ([string]$ver) `
        -Items $items -DisabledItems $disabledItems -StateNote $note
}

function Stop-PhoneLinkProcesses {
    $names = @(
        'YourPhoneApp', 'PhoneExperienceHost', 'CrossDeviceService',
        'Microsoft.YourPhone', 'PhoneLink'
    )
    Get-Process -Name $names -ErrorAction SilentlyContinue |
        Stop-Process -Force -ErrorAction SilentlyContinue

    Get-Process -ErrorAction SilentlyContinue | Where-Object {
        $_.Path -and $_.Path -match 'YourPhone|CrossDevice|PhoneLink|ConnectedDevicesPlatform'
    } | Stop-Process -Force -ErrorAction SilentlyContinue
}

function Stop-PhoneLinkServices {
    $changed = $false
    foreach ($svc in (Get-PhoneLinkServices)) {
        try {
            if ($svc.Status -eq 'Running') {
                Stop-Service -Name $svc.Name -Force -ErrorAction Stop
            }
            if ($svc.StartType -ne 'Disabled') {
                Set-Service -Name $svc.Name -StartupType Disabled -ErrorAction Stop
            }
            $changed = $true
        } catch {
            Write-Host "  [!] $($svc.Name) — $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }
    return $changed
}

function Disable-PhoneLinkService {
    Write-Host "  [i] Зупинка служб Phone Link / Connected Devices..." -ForegroundColor Cyan
    $changed = Stop-PhoneLinkServices
    foreach ($svc in (Get-PhoneLinkServices)) {
        Write-Host "  [OK] $($svc.Name) — $($svc.Status), $($svc.StartType) (системна служба, видалення неможливе)" -ForegroundColor Green
    }
    return $changed
}

function Remove-PhoneLinkPolicies {
    Write-Host "  [i] Блокування Phone Link через політики..." -ForegroundColor Cyan
    foreach ($path in @(
        'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Phone',
        'HKCU:\Software\Policies\Microsoft\Windows\Phone'
    )) {
        try {
            if (-not (Test-Path -LiteralPath $path)) { New-Item -Path $path -Force | Out-Null }
            Set-ItemProperty -Path $path -Name 'PhoneLinkEnabled' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
            Set-ItemProperty -Path $path -Name 'EnablePhoneLink' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
        } catch {
            Write-Host "  [!] Політика ($path): $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }
    Write-Host "  [OK] Phone Link заблоковано в політиках" -ForegroundColor Green
}

function Remove-ProvisionedPhoneLinkPackages {
    $patterns = Get-PhoneLinkAppxPatterns
    $removed = $false

    foreach ($pkg in (Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue)) {
        $match = $false
        foreach ($pattern in $patterns) {
            if ($pkg.DisplayName -match $pattern) { $match = $true; break }
        }
        if (-not $match) { continue }

        Write-Host "  [i] Provisioned: $($pkg.DisplayName)" -ForegroundColor Cyan
        try {
            Remove-AppxProvisionedPackage -Online -PackageName $pkg.PackageName -ErrorAction Stop
            Write-Host "  [OK] $($pkg.DisplayName) — видалено з образу Windows" -ForegroundColor Green
            $removed = $true
        } catch {
            Write-Host "  [!] $($pkg.DisplayName) — $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }

    return $removed
}

function Remove-PhoneLinkLeftoverFolders {
    param([int]$MaxAttempts = 3)

    $removed = $false
    $paths = @(Get-PhoneLinkLeftoverPaths)
    if ($paths.Count -eq 0) { return $false }

    for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
        Stop-PhoneLinkProcesses
        Stop-PhoneLinkServices | Out-Null
        Start-Sleep -Seconds 2

        $remaining = @()
        foreach ($path in $paths) {
            if (-not (Test-Path -LiteralPath $path)) { continue }

            Write-Host "  [i] Папка: $path" -ForegroundColor Cyan
            try {
                Remove-Item -LiteralPath $path -Recurse -Force -ErrorAction Stop
                Write-Host "  [OK] Видалено" -ForegroundColor Green
                $removed = $true
            } catch {
                Write-Host "  [!] $($_.Exception.Message)" -ForegroundColor Yellow
                $remaining += $path
            }
        }

        if ($remaining.Count -eq 0) { break }
        $paths = @($remaining)
        if ($attempt -lt $MaxAttempts) {
            Write-Host "  [i] Повторна спроба ($($attempt + 1)/$MaxAttempts)..." -ForegroundColor Gray
        }
    }

    return $removed
}

function Invoke-RemovePhoneLink {
    Initialize-UkrainianConsole

    if (-not (Test-IsAdministrator)) {
        Write-Host ""
        Write-StatusLine '!' 'Для ПОВНОГО видалення Phone Link потрібен запуск від адміністратора!' 'Red'
        Write-Host "  Запустіть Remove-Apps.bat → ПКМ → Запуск від імені адміністратора → [7]" -ForegroundColor Yellow
        exit 1
    }

    if (-not (Test-PhoneLinkInstalled) -and -not (Test-PhoneLinkDisabledRemnants)) {
        Write-StatusLine 'OK' 'Phone Link не знайдено' 'Green'
        exit 0
    }

    Write-Host ""
    Write-StatusLine 'i' 'Повне видалення Phone Link (Смартфон)...' 'Cyan'
    Write-Host "  (Appx, CrossDevice, папки, provisioned)" -ForegroundColor Gray
    Write-Host ""

    Stop-PhoneLinkProcesses
    Stop-PhoneLinkServices | Out-Null
    Start-Sleep -Seconds 1

    $removed = $false
    $step = 0

    foreach ($entry in (Get-UninstallEntries -Pattern 'Phone Link|Your Phone|YourPhone|Смартфон' | Where-Object { $_.UninstallString })) {
        $step++
        Write-Host "  ── Крок $($step): $($entry.Name) ──" -ForegroundColor White
        if (Invoke-UninstallEntry -Item $entry) { $removed = $true }
        Write-Host ""
    }

    foreach ($pkg in (Get-PhoneLinkAppxPackages)) {
        $step++
        Write-Host "  ── Крок $($step): $($pkg.Name) ──" -ForegroundColor White
        try {
            Remove-AppxPackage -Package $pkg.PackageFullName -ErrorAction Stop
            Write-Host "  [OK] $($pkg.Name) — видалено" -ForegroundColor Green
            $removed = $true
        } catch {
            Write-Host "  [!] $($pkg.Name) — $($_.Exception.Message)" -ForegroundColor Yellow
        }
        Write-Host ""
    }

    foreach ($pkg in (Get-PhoneLinkAppxPackages -AllUsers)) {
        $step++
        Write-Host "  ── Крок $($step): $($pkg.Name) (AllUsers) ──" -ForegroundColor White
        try {
            Remove-AppxPackage -Package $pkg.PackageFullName -AllUsers -ErrorAction Stop
            Write-Host "  [OK] $($pkg.Name) — видалено (AllUsers)" -ForegroundColor Green
            $removed = $true
        } catch {
            Write-Host "  [!] $($pkg.Name) — $($_.Exception.Message)" -ForegroundColor Yellow
        }
        Write-Host ""
    }

    if (Remove-ProvisionedPhoneLinkPackages) { $removed = $true }
    if (Disable-PhoneLinkService) { $removed = $true }
    if (Remove-PhoneLinkLeftoverFolders) { $removed = $true }
    Write-Host ""
    Remove-PhoneLinkPolicies

    $ok = Wait-RemovalSettle -TestRemaining { Test-PhoneLinkInstalled }
    Write-Host ""

    if ($ok) {
        $remnants = @(Get-PhoneLinkDisabledItems)
        if ($remnants.Count -eq 0) {
            Write-StatusLine 'OK' 'Phone Link повністю видалено' 'Green'
            exit 0
        }
        Write-StatusLine 'OK' 'Phone Link — програми видалено з системи' 'Green'
        Write-Host "  [i] Залишки після видалення:" -ForegroundColor Gray
        foreach ($r in $remnants) {
            Write-Host "      - $($r.Name)" -ForegroundColor DarkGray
            if ($r.Path) { Write-Host "        $($r.Path)" -ForegroundColor DarkGray }
        }
        Write-Host "  Перезавантажте ПК, якщо запис ще видно в Параметрах Windows." -ForegroundColor Gray
        exit 0
    }
    if ($removed) {
        Write-StatusLine '!' 'Phone Link частково видалено — перезавантажте ПК' 'Yellow'
        exit 1
    }
    Write-StatusLine '!' 'Не вдалося видалити Phone Link' 'Yellow'
    exit 1
}

# --- Bing / News / Weather (Microsoft Store Appx) ---

function Get-StoreAppxPackages {
    param(
        [Parameter(Mandatory)][string[]]$Patterns,
        [switch]$AllUsers
    )

    return @(Get-AppxPackagesByPatterns -Patterns $Patterns -IncludeAllUsers:$AllUsers)
}

function Get-StoreAppComponents {
    param([Parameter(Mandatory)][string[]]$Patterns)

    $items = @()
    foreach ($pkg in (Get-AppxPackagesByPatterns -Patterns $Patterns)) {
        $items += [PSCustomObject]@{
            Name                 = $pkg.Name
            Version              = [string]$pkg.Version
            UninstallString      = ''
            QuietUninstallString = ''
            Path                 = [string]$pkg.InstallLocation
            AppxPackage          = $pkg.PackageFullName
        }
    }
    return @($items)
}

function Test-StoreAppInstalled {
    param([Parameter(Mandatory)][string[]]$Patterns)
    return Test-AppxPatternsPresent -Patterns $Patterns
}

function Get-StoreAppStatus {
    param(
        [Parameter(Mandatory)][string]$Id,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string[]]$Patterns,
        [string]$DisabledNote = 'Appx видалено для користувача; пакет лишився в образі Windows і може бути перевстановлений'
    )

    $present = Test-AppxPatternsPresent -Patterns $Patterns
    $items = if ($present) { @(Get-StoreAppComponents -Patterns $Patterns) } else { @() }
    $disabledItems = @()
    if (-not $present) {
        $disabledItems = @(Get-AppxRemnantItems -Patterns $Patterns)
    }
    $ver = Resolve-AppStatusVersion -Items $items -DisabledItems $disabledItems -AppxPatterns $Patterns
    $hasRemnants = @($disabledItems).Count -gt 0
    $state = Resolve-AppState -Present:$present -DisabledRemnants:$hasRemnants
    $note = if ($state -eq 'Disabled') { $DisabledNote } else { '' }
    New-AppStatus -Id $Id -Name $Name -State $state -Version $ver `
        -Items $items -DisabledItems $disabledItems -StateNote $note
}

function Remove-ProvisionedStorePackages {
    param([Parameter(Mandatory)][string[]]$Patterns)

    if (-not (Test-IsAdministrator)) { return $false }

    $removed = $false
    foreach ($pkg in (Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue)) {
        $match = $false
        foreach ($pattern in $Patterns) {
            if ($pkg.DisplayName -match $pattern) { $match = $true; break }
        }
        if (-not $match) { continue }

        Write-Host "  [i] Provisioned: $($pkg.DisplayName)" -ForegroundColor Cyan
        try {
            Remove-AppxProvisionedPackage -Online -PackageName $pkg.PackageName -ErrorAction Stop
            Write-Host "  [OK] $($pkg.DisplayName) — видалено з образу Windows" -ForegroundColor Green
            $removed = $true
        } catch {
            Write-Host "  [!] $($pkg.DisplayName) — $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }

    return $removed
}

function Invoke-RemoveStoreApp {
    param(
        [Parameter(Mandatory)][string]$DisplayName,
        [Parameter(Mandatory)][string[]]$Patterns
    )

    Initialize-UkrainianConsole

    if (-not (Test-StoreAppInstalled -Patterns $Patterns)) {
        Write-StatusLine 'OK' "$DisplayName не знайдено (активний Appx)" 'Green'
        if (Test-IsAdministrator) {
            Remove-ProvisionedStorePackages -Patterns $Patterns | Out-Null
        } elseif (Test-AppxPatternsRemnants -Patterns $Patterns) {
            Write-Host "  [!] Пакет лишився в образі Windows — запустіть від адміністратора для повного видалення" -ForegroundColor Yellow
            exit 1
        }
        exit 0
    }

    Write-Host ""
    Write-StatusLine 'i' "Видалення $DisplayName..." 'Cyan'
    Write-Host ""

    $removed = $false
    $pattern = ($Patterns -join '|')
    if (Remove-AppxPackagesByPattern -Pattern $pattern -Label $DisplayName) { $removed = $true }
    if (Remove-ProvisionedStorePackages -Patterns $Patterns) { $removed = $true }

    $ok = Wait-RemovalSettle -TestRemaining { Test-StoreAppInstalled -Patterns $Patterns }
    Write-Host ""
    if ($ok -and -not (Test-AppxPatternsRemnants -Patterns $Patterns)) {
        Write-StatusLine 'OK' "$DisplayName видалено" 'Green'
        exit 0
    }
    if ($removed) {
        Write-StatusLine '!' "$DisplayName частково видалено — перезавантажте ПК або запустіть від адміністратора" 'Yellow'
        exit 1
    }
    Write-StatusLine '!' "Не вдалося видалити $DisplayName" 'Yellow'
    exit 1
}

function Get-BingAppPatterns {
    return @('Microsoft\.BingSearch', '^Microsoft\.Bing$')
}

function Get-BingStatus {
    Get-StoreAppStatus -Id 'Bing' -Name 'Bing' -Patterns (Get-BingAppPatterns)
}

function Invoke-RemoveBing {
    Invoke-RemoveStoreApp -DisplayName 'Bing' -Patterns (Get-BingAppPatterns)
}

function Get-NewsAppPatterns {
    return @('Microsoft\.BingNews')
}

function Get-NewsStatus {
    Get-StoreAppStatus -Id 'News' -Name 'Microsoft News (Start)' -Patterns (Get-NewsAppPatterns) `
        -DisabledNote 'News видалено; залишився provisioned-пакет у образі Windows'
}

function Invoke-RemoveNews {
    Invoke-RemoveStoreApp -DisplayName 'Microsoft News (Start)' -Patterns (Get-NewsAppPatterns)
}

function Get-WeatherAppPatterns {
    return @('Microsoft\.BingWeather')
}

function Get-WeatherStatus {
    Get-StoreAppStatus -Id 'Weather' -Name 'Weather (Погода)' -Patterns (Get-WeatherAppPatterns) `
        -DisabledNote 'Weather видалено; залишився provisioned-пакет у образі Windows'
}

function Invoke-RemoveWeather {
    Invoke-RemoveStoreApp -DisplayName 'Weather (Погода)' -Patterns (Get-WeatherAppPatterns)
}

function Get-GetHelpAppPatterns {
    return @('Microsoft\.GetHelp')
}

function Get-GetHelpStatus {
    Get-StoreAppStatus -Id 'GetHelp' -Name 'Get Help' -Patterns (Get-GetHelpAppPatterns) `
        -DisabledNote 'Get Help видалено; залишився provisioned-пакет у образі Windows'
}

function Invoke-RemoveGetHelp {
    Invoke-RemoveStoreApp -DisplayName 'Get Help' -Patterns (Get-GetHelpAppPatterns)
}

function Get-TipsAppPatterns {
    return @(
        'Microsoft\.Getstarted',
        'Microsoft\.GetTips',
        'MicrosoftWindows\.Client\.Tips'
    )
}

function Get-TipsStatus {
    Get-StoreAppStatus -Id 'Tips' -Name 'Tips (Поради)' -Patterns (Get-TipsAppPatterns) `
        -DisabledNote 'Tips видалено; залишився provisioned-пакет у образі Windows'
}

function Invoke-RemoveTips {
    Invoke-RemoveStoreApp -DisplayName 'Tips (Поради)' -Patterns (Get-TipsAppPatterns)
}

function Get-ClipchampAppPatterns {
    return @('Clipchamp\.Clipchamp', 'Microsoft\.Clipchamp')
}

function Get-ClipchampStatus {
    Get-StoreAppStatus -Id 'Clipchamp' -Name 'Clipchamp' -Patterns (Get-ClipchampAppPatterns) `
        -DisabledNote 'Clipchamp видалено; залишився provisioned-пакет у образі Windows'
}

function Invoke-RemoveClipchamp {
    Invoke-RemoveStoreApp -DisplayName 'Clipchamp' -Patterns (Get-ClipchampAppPatterns)
}

# --- Programmable Start tiles + Appx (shared) ---

function Get-ProgrammableTileCloudStorePath {
    return 'HKCU:\Software\Microsoft\Windows\CurrentVersion\CloudStore\Store\Cache\DefaultAccount\$de${faf0c823-e966-4740-b830-3583a4978810}$$windows.data.placeholdertilecollection'
}

function Get-StartMenuProgrammableLayoutFiles {
    return @(Get-ChildItem "$env:LOCALAPPDATA\Packages\Microsoft.Windows.StartMenuExperienceHost*\LocalState\88000784" -File -ErrorAction SilentlyContinue)
}

function Test-TextMatchesPatterns {
    param(
        [string]$Text,
        [Parameter(Mandatory)][string[]]$Patterns
    )

    if (-not $Text) { return $false }
    foreach ($pattern in $Patterns) {
        if ($Text -match $pattern) { return $true }
    }
    return $false
}

function Get-ProgrammableTilePinItems {
    param([Parameter(Mandatory)][string[]]$SearchPatterns)

    $items = @()
    foreach ($file in (Get-StartMenuProgrammableLayoutFiles)) {
        try {
            $raw = [System.IO.File]::ReadAllText($file.FullName)
            if (-not (Test-TextMatchesPatterns -Text $raw -Patterns $SearchPatterns)) { continue }

            $data = $raw | ConvertFrom-Json
            foreach ($tile in @($data.items)) {
                $tileJson = ($tile | ConvertTo-Json -Compress -Depth 6)
                if (-not (Test-TextMatchesPatterns -Text $tileJson -Patterns $SearchPatterns)) { continue }
                $items += [PSCustomObject]@{
                    Name = "Закріплено в Пуск: $($tile.displayName)"
                    Path = $file.FullName
                }
            }
        } catch { }
    }

    $cloudCurrent = Join-Path (Get-ProgrammableTileCloudStorePath) 'Current'
    if (Test-Path -LiteralPath $cloudCurrent) {
        $data = (Get-ItemProperty -LiteralPath $cloudCurrent -Name Data -ErrorAction SilentlyContinue).Data
        if ($data -is [byte[]]) {
            $text = [System.Text.Encoding]::Unicode.GetString($data)
            if (Test-TextMatchesPatterns -Text $text -Patterns $SearchPatterns) {
                $items += [PSCustomObject]@{
                    Name = 'Закріплено в Пуск (CloudStore)'
                    Path = $cloudCurrent
                }
            }
        }
    }

    return @($items | Sort-Object Name -Unique)
}

function Test-ProgrammableTilePinPresent {
    param([Parameter(Mandatory)][string[]]$SearchPatterns)
    return @(Get-ProgrammableTilePinItems -SearchPatterns $SearchPatterns).Count -gt 0
}

function Test-ProgrammableAppInstalled {
    param(
        [Parameter(Mandatory)][string[]]$AppxPatterns,
        [Parameter(Mandatory)][string[]]$SearchPatterns
    )

    if (Test-AppxPatternsPresent -Patterns $AppxPatterns) { return $true }
    return Test-ProgrammableTilePinPresent -SearchPatterns $SearchPatterns
}

function Remove-ProgrammableTileFromLayoutText {
    param(
        [string]$Text,
        [Parameter(Mandatory)][string[]]$LayoutRegexes
    )

    $result = $Text
    foreach ($regex in $LayoutRegexes) {
        $result = [regex]::Replace($result, $regex, '', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
    }
    return $result
}

function Remove-ProgrammableTilePins {
    param(
        [Parameter(Mandatory)][string[]]$SearchPatterns,
        [Parameter(Mandatory)][string[]]$LayoutRegexes,
        [string]$Label = 'Додаток'
    )

    $removed = $false
    Get-Process -Name 'StartMenuExperienceHost', 'ShellExperienceHost' -ErrorAction SilentlyContinue |
        Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 1

    foreach ($file in (Get-StartMenuProgrammableLayoutFiles)) {
        try {
            $raw = [System.IO.File]::ReadAllText($file.FullName)
            if (-not (Test-TextMatchesPatterns -Text $raw -Patterns $SearchPatterns)) { continue }

            $newRaw = Remove-ProgrammableTileFromLayoutText -Text $raw -LayoutRegexes $LayoutRegexes
            if ($newRaw -eq $raw) { continue }

            [System.IO.File]::WriteAllText($file.FullName, $newRaw, [System.Text.UTF8Encoding]::new($false))
            Write-Host "  [OK] $Label видалено з programmable layout" -ForegroundColor Green
            Write-Host "      $($file.FullName)" -ForegroundColor DarkGray
            $removed = $true
        } catch {
            Write-Host "  [!] Layout $($file.Name) — $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }

    $cloudRoot = Get-ProgrammableTileCloudStorePath
    $cloudCurrent = Join-Path $cloudRoot 'Current'
    if (Test-Path -LiteralPath $cloudCurrent) {
        $data = (Get-ItemProperty -LiteralPath $cloudCurrent -Name Data -ErrorAction SilentlyContinue).Data
        if ($data -is [byte[]]) {
            $text = [System.Text.Encoding]::Unicode.GetString($data)
            if (Test-TextMatchesPatterns -Text $text -Patterns $SearchPatterns) {
                try {
                    Remove-Item -LiteralPath $cloudRoot -Recurse -Force -ErrorAction Stop
                    Write-Host "  [OK] CloudStore PlaceholderTileCollection очищено" -ForegroundColor Green
                    $removed = $true
                } catch {
                    Write-Host "  [!] CloudStore — $($_.Exception.Message)" -ForegroundColor Yellow
                }
            }
        }
    }

    return $removed
}

function Get-ProgrammableAppStatus {
    param(
        [Parameter(Mandatory)][string]$Id,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string[]]$AppxPatterns,
        [Parameter(Mandatory)][string[]]$SearchPatterns,
        [string]$PinOnlyNote = '',
        [string]$DisabledNote = 'Appx видалено для користувача; пакет лишився в образі Windows і може бути перевстановлений'
    )

    $presentItems = @()
    foreach ($item in (Get-StoreAppComponents -Patterns $AppxPatterns)) {
        $presentItems += $item
    }
    foreach ($pin in (Get-ProgrammableTilePinItems -SearchPatterns $SearchPatterns)) {
        $presentItems += [PSCustomObject]@{
            Name                 = $pin.Name
            Version              = ''
            UninstallString      = ''
            QuietUninstallString = ''
            Path                 = $pin.Path
        }
    }

    $present = Test-ProgrammableAppInstalled -AppxPatterns $AppxPatterns -SearchPatterns $SearchPatterns
    $disabledItems = @()
    if (-not $present) {
        $disabledItems = @(Get-AppxRemnantItems -Patterns $AppxPatterns)
    }
    $ver = Resolve-AppStatusVersion -Items $presentItems -DisabledItems $disabledItems -AppxPatterns $AppxPatterns
    $hasRemnants = (-not $present) -and (@($disabledItems).Count -gt 0)
    $state = Resolve-AppState -Present:$present -DisabledRemnants:$hasRemnants

    $hasAppx = Test-AppxPatternsPresent -Patterns $AppxPatterns
    $hasPin = Test-ProgrammableTilePinPresent -SearchPatterns $SearchPatterns
    $note = if ($present -and $hasPin -and -not $hasAppx -and $PinOnlyNote) {
        $PinOnlyNote
    } elseif ($state -eq 'Disabled') {
        $DisabledNote
    } else { '' }

    New-AppStatus -Id $Id -Name $Name -State $state -Version $ver `
        -Items $presentItems -DisabledItems $disabledItems -StateNote $note
}

function Invoke-RemoveProgrammableApp {
    param(
        [Parameter(Mandatory)][string]$DisplayName,
        [Parameter(Mandatory)][string[]]$AppxPatterns,
        [Parameter(Mandatory)][string[]]$SearchPatterns,
        [Parameter(Mandatory)][string[]]$LayoutRegexes,
        [string[]]$ProcessNames = @()
    )

    Initialize-UkrainianConsole

    $hasAppx = Test-AppxPatternsPresent -Patterns $AppxPatterns
    $hasPin = Test-ProgrammableTilePinPresent -SearchPatterns $SearchPatterns
    $hasRemnants = Test-AppxPatternsRemnants -Patterns $AppxPatterns

    if (-not $hasAppx -and -not $hasPin -and -not $hasRemnants) {
        Write-StatusLine 'OK' "$DisplayName не знайдено" 'Green'
        exit 0
    }

    Write-Host ""
    Write-StatusLine 'i' "Видалення $DisplayName..." 'Cyan'
    Write-Host ""

    if ($ProcessNames.Count -gt 0) {
        Get-Process -Name $ProcessNames -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 1
    }

    $removed = $false

    if ($hasPin) {
        Write-Host "  ── Крок 1: закріплення в меню Пуск ──" -ForegroundColor White
        if (Remove-ProgrammableTilePins -SearchPatterns $SearchPatterns -LayoutRegexes $LayoutRegexes -Label $DisplayName) {
            $removed = $true
        }
        Write-Host ""
    }

    if ($hasAppx -or $hasRemnants) {
        Write-Host "  ── Крок 2: Appx / образ Windows ──" -ForegroundColor White
        $pattern = ($AppxPatterns -join '|')
        if (Remove-AppxPackagesByPattern -Pattern $pattern -Label $DisplayName) { $removed = $true }
        if (Remove-ProvisionedStorePackages -Patterns $AppxPatterns) { $removed = $true }
        if ($hasRemnants -and -not (Test-IsAdministrator)) {
            Write-Host "  [!] Для видалення з образу Windows потрібні права адміністратора" -ForegroundColor Yellow
        }
        Write-Host ""
    }

    Restart-WindowsShellUI

    $stillPresent = Test-ProgrammableAppInstalled -AppxPatterns $AppxPatterns -SearchPatterns $SearchPatterns
    $stillRemnants = Test-AppxPatternsRemnants -Patterns $AppxPatterns
    if (-not $stillPresent -and -not $stillRemnants) {
        Write-StatusLine 'OK' "$DisplayName видалено" 'Green'
        Write-Host "  [i] Якщо запис ще видно в меню «Пуск» — перезавантажте ПК." -ForegroundColor Gray
        exit 0
    }
    if (-not $stillPresent -and $stillRemnants) {
        Write-StatusLine '!' "$DisplayName видалено для користувача; пакет лишився в образі Windows — запустіть від адміністратора" 'Yellow'
        exit 1
    }
    if ($removed) {
        Write-StatusLine '!' "$DisplayName частково видалено — перезавантажте ПК" 'Yellow'
        exit 1
    }
    Write-StatusLine '!' "Не вдалося видалити $DisplayName" 'Yellow'
    exit 1
}

# --- LinkedIn ---

function Get-LinkedInAppPatterns {
    return @(
        'LinkedIn\.LinkedIn',
        '5336\.MicrosoftLinkedIn',
        'LinkedInforWindows',
        '7EE7776C\.LinkedInforWindows'
    )
}

function Get-LinkedInSearchPatterns {
    return @((Get-LinkedInAppPatterns) + '9WZDNCRFJ4Q7')
}

function Get-LinkedInLayoutRegexes {
    return @(
        ',\{"applicationId":"(?:7EE7776C\.LinkedInforWindows[^"]*|LinkedIn\.LinkedIn[^"]*)"[^\}]*"targetedContentTileId":"[^"]+"\}',
        '\{"applicationId":"(?:7EE7776C\.LinkedInforWindows[^"]*|LinkedIn\.LinkedIn[^"]*)"[^\}]*"targetedContentTileId":"[^"]+"\},'
    )
}

function Get-LinkedInStatus {
    Get-ProgrammableAppStatus -Id 'LinkedIn' -Name 'LinkedIn' `
        -AppxPatterns (Get-LinkedInAppPatterns) -SearchPatterns (Get-LinkedInSearchPatterns) `
        -PinOnlyNote 'LinkedIn закріплено в меню Пуск як промо-плитка Microsoft Store (Appx не встановлено)' `
        -DisabledNote 'LinkedIn видалено; залишився provisioned-пакет у образі Windows'
}

function Invoke-RemoveLinkedIn {
    Invoke-RemoveProgrammableApp -DisplayName 'LinkedIn' `
        -AppxPatterns (Get-LinkedInAppPatterns) -SearchPatterns (Get-LinkedInSearchPatterns) `
        -LayoutRegexes (Get-LinkedInLayoutRegexes)
}

# --- To Do ---

function Get-ToDoAppPatterns {
    return @('Microsoft\.Todos')
}

function Get-ToDoSearchPatterns {
    return @('Microsoft\.Todos', '9NBLGGH5R558', 'To Do')
}

function Get-ToDoLayoutRegexes {
    return @(
        ',\{"applicationId":"Microsoft\.Todos[^"]*"[^\}]*"targetedContentTileId":"[^"]+"\}',
        '\{"applicationId":"Microsoft\.Todos[^"]*"[^\}]*"targetedContentTileId":"[^"]+"\},'
    )
}

function Get-ToDoStatus {
    Get-ProgrammableAppStatus -Id 'ToDo' -Name 'Microsoft To Do' `
        -AppxPatterns (Get-ToDoAppPatterns) -SearchPatterns (Get-ToDoSearchPatterns) `
        -PinOnlyNote 'To Do закріплено в меню Пуск як промо-плитка Microsoft Store (Appx не встановлено)' `
        -DisabledNote 'To Do видалено; залишився provisioned-пакет у образі Windows'
}

function Invoke-RemoveToDo {
    Invoke-RemoveProgrammableApp -DisplayName 'Microsoft To Do' `
        -AppxPatterns (Get-ToDoAppPatterns) -SearchPatterns (Get-ToDoSearchPatterns) `
        -LayoutRegexes (Get-ToDoLayoutRegexes) -ProcessNames @('Todo', 'Microsoft.Todos')
}
# --- Common ---

function Get-AllAppsStatus {
    return @(
        Get-OneDriveStatus
        Get-SkypeStatus
        Get-TeamsStatus
        Get-GoogleDriveStatus
        Get-CopilotStatus
        Get-XboxStatus
        Get-PhoneLinkStatus
        Get-BingStatus
        Get-NewsStatus
        Get-WeatherStatus
        Get-GetHelpStatus
        Get-TipsStatus
        Get-ClipchampStatus
        Get-LinkedInStatus
        Get-ToDoStatus
    )
}

function Show-AppDetails {
    param($Status)

    switch ($Status.State) {
        'Absent' {
            Write-StatusLine 'OK' "$($Status.Name) — відсутнє" 'Green'
            return
        }
        'Disabled' {
            Write-StatusLine 'i' "$($Status.Name) — вимкнено / залишки" 'Cyan'
        }
        'Present' {
            Write-StatusLine '!' "$($Status.Name) — присутнє ($($Status.Items.Count) компонент)" 'Yellow'
        }
    }

    if ($Status.StateNote) {
        Write-Host "    $($Status.StateNote)" -ForegroundColor Gray
    }

    if ($Status.Items.Count -gt 0) {
        Write-Host ""
        Write-Host "    Активні компоненти:" -ForegroundColor White
        foreach ($item in $Status.Items) {
            Write-Host "    - $($item.Name)"
            if ($item.Version) { Write-Host "      Версія: $($item.Version)" }
            if ($item.Path)    { Write-Host "      Шлях:   $($item.Path)" }
        }
    }

    if ($Status.DisabledItems.Count -gt 0) {
        Write-Host ""
        Write-Host "    Залишки / вимкнено:" -ForegroundColor DarkYellow
        foreach ($item in $Status.DisabledItems) {
            Write-Host "    - $($item.Name)" -ForegroundColor DarkYellow
            if ($item.Path) { Write-Host "      Шлях:   $($item.Path)" -ForegroundColor DarkGray }
        }
    }

    Write-Host ""
}

function Get-AppMenuLabel {
    param([string]$Id)

    switch ($Id) {
        'GoogleDrive' { return 'Google Drive' }
        'PhoneLink'   { return 'Phone Link' }
        'News'        { return 'Microsoft News' }
        'GetHelp'     { return 'Get Help' }
        'Tips'        { return 'Tips (Поради)' }
        'ToDo'        { return 'Microsoft To Do' }
        default       { return $Id }
    }
}

function Get-AppStateMenuLabel {
    param([string]$State)

    switch ($State) {
        'Present'  { return '[присутнє]' }
        'Disabled' { return '[вимкнено]' }
        default    { return '[відсутнє]' }
    }
}

function Get-AppMenuKey {
    param([string]$Id)

    switch ($Id) {
        'OneDrive'    { return '1' }
        'Skype'       { return '2' }
        'Teams'       { return '3' }
        'GoogleDrive' { return '4' }
        'Copilot'     { return '5' }
        'Xbox'        { return '6' }
        'PhoneLink'   { return '7' }
        'Bing'        { return '8' }
        'News'        { return '9' }
        'Weather'     { return 'A' }
        'GetHelp'     { return 'B' }
        'Tips'        { return 'C' }
        'Clipchamp'   { return 'D' }
        'LinkedIn'    { return 'E' }
        'ToDo'        { return 'G' }
        default       { return '' }
    }
}

function Get-AppStateColor {
    param([string]$State)

    switch ($State) {
        'Present'  { return 'Yellow' }
        'Disabled' { return 'DarkYellow' }
        default    { return 'Green' }
    }
}

function Write-StatusTable {
    param([array]$Apps)

    Initialize-UkrainianConsole

    $keyW = 4
    $nameW = 28
    $stateW = 14
    $verW = 22

    $pad = {
        param([string]$Text, [int]$Width)
        if ($Text.Length -ge $Width) { return $Text.Substring(0, $Width) }
        return $Text + (' ' * ($Width - $Text.Length))
    }

    $border = '  +' + ('-' * ($keyW + 2)) + '+' + ('-' * ($nameW + 2)) + '+' + ('-' * ($stateW + 2)) + '+' + ('-' * ($verW + 2)) + '+'
    $row = {
        param([string]$Key, [string]$Name, [string]$State, [string]$Version)
        $keyCol = if ($Key) { "[$Key]" } else { '' }
        '  | ' + (& $pad $keyCol $keyW) + ' | ' + (& $pad $Name $nameW) + ' | ' + (& $pad $State $stateW) + ' | ' + (& $pad $Version $verW) + ' |'
    }

    Write-Host ""
    Write-Host $border -ForegroundColor DarkGray
    Write-Host (& $row '#' 'Додаток' 'Стан' 'Версія') -ForegroundColor White
    Write-Host $border -ForegroundColor DarkGray

    foreach ($app in $Apps) {
        $ver = if ($app.Version) { "v$($app.Version)" } else { '' }
        $line = & $row (Get-AppMenuKey $app.Id) (Get-AppMenuLabel $app.Id) (Get-AppStateMenuLabel $app.State) $ver
        Write-Host $line -ForegroundColor (Get-AppStateColor $app.State)
    }

    Write-Host $border -ForegroundColor DarkGray
    Write-Host (& $row 'H' 'Детальна перевірка всіх додатків' '' '') -ForegroundColor Cyan
    Write-Host (& $row '0' 'Вихід' '' '') -ForegroundColor Gray
    Write-Host $border -ForegroundColor DarkGray
    Write-Host ""
    Write-Host "  Легенда: " -NoNewline -ForegroundColor DarkGray
    Write-Host "жовтий" -NoNewline -ForegroundColor Yellow
    Write-Host " = присутнє  " -NoNewline -ForegroundColor DarkGray
    Write-Host "зелений" -NoNewline -ForegroundColor Green
    Write-Host " = відсутнє  " -NoNewline -ForegroundColor DarkGray
    Write-Host "темно-жовтий" -NoNewline -ForegroundColor DarkYellow
    Write-Host " = вимкнено / залишки" -ForegroundColor DarkGray
}

function Invoke-GetStatus {
    param([string]$Format)

    $apps = @(Get-AllAppsStatus)

    if ($Format -eq 'Brief') {
        foreach ($app in $apps) {
            $ver = ($app.Version -replace '\|', '/')
            Write-Output ('{0}|{1}|{2}' -f $app.Id, $app.State, $ver)
        }
        return
    }

    if ($Format -eq 'Table') {
        Write-StatusTable -Apps $apps
        return
    }

    Initialize-UkrainianConsole
    Write-Host ""
    Write-StatusLine 'i' 'Перевірка стану додатків...' 'Cyan'
    Write-Host "  Легенда: присутнє = встановлено | вимкнено = залишки/образ Windows | відсутнє = немає слідів" -ForegroundColor Gray
    Write-Host ""
    foreach ($app in $apps) {
        Show-AppDetails -Status $app
    }
}

function Invoke-CheckApp {
    param([scriptblock]$GetStatus)

    Initialize-UkrainianConsole
    $status = & $GetStatus
    Write-Host ""
    Show-AppDetails -Status $status
    if ($status.NeedsAction) { exit 2 }
    exit 0
}

# --- Dispatcher ---

switch ($Command) {
    'GetStatus' {
        Invoke-GetStatus -Format $OutputFormat
    }
    'CheckOneDrive' {
        Invoke-CheckApp -GetStatus { Get-OneDriveStatus }
    }
    'CheckSkype' {
        Invoke-CheckApp -GetStatus { Get-SkypeStatus }
    }
    'CheckTeams' {
        Invoke-CheckApp -GetStatus { Get-TeamsStatus }
    }
    'CheckGoogleDrive' {
        Invoke-CheckApp -GetStatus { Get-GoogleDriveStatus }
    }
    'CheckCopilot' {
        Invoke-CheckApp -GetStatus { Get-CopilotStatus }
    }
    'CheckXbox' {
        Invoke-CheckApp -GetStatus { Get-XboxStatus }
    }
    'CheckPhoneLink' {
        Invoke-CheckApp -GetStatus { Get-PhoneLinkStatus }
    }
    'CheckBing' {
        Invoke-CheckApp -GetStatus { Get-BingStatus }
    }
    'CheckNews' {
        Invoke-CheckApp -GetStatus { Get-NewsStatus }
    }
    'CheckWeather' {
        Invoke-CheckApp -GetStatus { Get-WeatherStatus }
    }
    'CheckGetHelp' {
        Invoke-CheckApp -GetStatus { Get-GetHelpStatus }
    }
    'CheckTips' {
        Invoke-CheckApp -GetStatus { Get-TipsStatus }
    }
    'CheckClipchamp' {
        Invoke-CheckApp -GetStatus { Get-ClipchampStatus }
    }
    'CheckLinkedIn' {
        Invoke-CheckApp -GetStatus { Get-LinkedInStatus }
    }
    'CheckToDo' {
        Invoke-CheckApp -GetStatus { Get-ToDoStatus }
    }
    'RemoveOneDrive' {
        Invoke-RemoveOneDrive
    }
    'RemoveSkype' {
        Invoke-RemoveSkype
    }
    'RemoveTeams' {
        Invoke-RemoveTeams
    }
    'RemoveGoogleDrive' {
        Invoke-RemoveGoogleDrive
    }
    'RemoveCopilot' {
        Invoke-RemoveCopilot
    }
    'RemoveXbox' {
        Invoke-RemoveXbox
    }
    'RemovePhoneLink' {
        Invoke-RemovePhoneLink
    }
    'RemoveBing' {
        Invoke-RemoveBing
    }
    'RemoveNews' {
        Invoke-RemoveNews
    }
    'RemoveWeather' {
        Invoke-RemoveWeather
    }
    'RemoveGetHelp' {
        Invoke-RemoveGetHelp
    }
    'RemoveTips' {
        Invoke-RemoveTips
    }
    'RemoveClipchamp' {
        Invoke-RemoveClipchamp
    }
    'RemoveLinkedIn' {
        Invoke-RemoveLinkedIn
    }
    'RemoveToDo' {
        Invoke-RemoveToDo
    }
}
