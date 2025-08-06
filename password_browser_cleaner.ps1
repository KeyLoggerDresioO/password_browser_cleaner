<#
.SYNOPSIS
    Usuwa pliki z hasłami z różnych przeglądarek dla wszystkich użytkowników systemu.
    
.DESCRIPTION
    Skrypt sprawdza i usuwa pliki zawierające hasła z następujących przeglądarek:
    - Google Chrome
    - Brave Browser
    - Mozilla Firefox
    - Microsoft Edge
    
    Przed usunięciem pliku sprawdza czy proces przeglądarki jest uruchomiony
    i zamyka go jeśli to konieczne.
    
.PARAMETER WhatIf
    Pokazuje co zostanie wykonane bez faktycznego usuwania plików.
    
.PARAMETER Verbose
    Wyświetla szczegółowe informacje o wykonywanych operacjach.
    
.EXAMPLE
    .\password_browser_cleaner.ps1
    Usuwa pliki z hasłami ze wszystkich przeglądarek.
    
.EXAMPLE
    .\password_browser_cleaner.ps1 -WhatIf
    Pokazuje jakie pliki zostałyby usunięte bez faktycznego usuwania.
    
.NOTES
    Wymaga uprawnień administratora do dostępu do profilów innych użytkowników.
    Autor: Claude AI Assistant
    Data utworzenia: $(Get-Date -Format "yyyy-MM-dd")
#>

[CmdletBinding()]
param(
    [switch]$WhatIf
)

# Definicja pliku logu
$logFile = Join-Path $env:TEMP "password_browser_cleaner_log.txt"

# Wyczyszczenie starego pliku logu na początku
if (Test-Path $logFile) {
    Clear-Content $logFile
}

# Funkcja do logowania
function Write-Log {
    param(
        [string]$Message,
        [string]$Level = "INFO"
    )
    
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logMessage = "[$timestamp] [$Level] $Message"

    # Zapis do pliku
    try {
        $logMessage | Out-File -FilePath $logFile -Append -Encoding UTF8
    }
    catch {
        Write-Host "CRITICAL: Could not write to log file: $logFile. Error: $($_.Exception.Message)" -ForegroundColor Red
    }
    
    switch ($Level) {
        "ERROR" { Write-Host $logMessage -ForegroundColor Red }
        "WARNING" { Write-Host $logMessage -ForegroundColor Yellow }
        "SUCCESS" { Write-Host $logMessage -ForegroundColor Green }
        default { Write-Host $logMessage -ForegroundColor White }
    }
}

# Funkcja do sprawdzania i zamykania procesów przeglądarki
function Stop-BrowserProcess {
    param(
        [string]$ProcessName,
        [string]$BrowserName
    )
    
    try {
        $processes = Get-Process -Name $ProcessName -ErrorAction SilentlyContinue
        if ($processes) {
            Write-Log "Znaleziono uruchomione procesy ${BrowserName} (${ProcessName}). Zamykanie..." "WARNING"
            
            if (-not $WhatIf) {
                $processes | Stop-Process -Force -ErrorAction SilentlyContinue
                Start-Sleep -Seconds 2
                
                # Sprawdź czy procesy zostały zamknięte
                $remainingProcesses = Get-Process -Name $ProcessName -ErrorAction SilentlyContinue
                if ($remainingProcesses) {
                    Write-Log "Nie udało się zamknąć wszystkich procesów ${BrowserName}" "ERROR"
                    return $false
                } else {
                    Write-Log "Pomyślnie zamknięto wszystkie procesy ${BrowserName}" "SUCCESS"
                    return $true
                }
            } else {
                Write-Log "WhatIf: Zamknięto by procesy ${BrowserName} (${ProcessName})" "INFO"
                return $true
            }
        } else {
            Write-Log "Brak uruchomionych procesów ${BrowserName}" "INFO"
            return $true
        }
    }
    catch {
        $errorMessage = $_.Exception.Message
        Write-Log "Błąd podczas zamykania procesów ${BrowserName}: ${errorMessage}" "ERROR"
        return $false
    }
}

# Funkcja do usuwania pliku z hasłami
function Remove-PasswordFile {
    param(
        [string]$FilePath,
        [string]$BrowserName,
        [string]$UserProfile = "Bieżący użytkownik"
    )
    
    try {
        if (Test-Path $FilePath) {
            Write-Log "Znaleziono plik z hasłami ${BrowserName} dla ${UserProfile}: ${FilePath}" "INFO"
            
            if (-not $WhatIf) {
                Remove-Item -Path $FilePath -Force -ErrorAction Stop
                Write-Log "Pomyślnie usunięto plik z hasłami ${BrowserName} dla ${UserProfile}" "SUCCESS"
            } else {
                Write-Log "WhatIf: Usunięto by plik z hasłami ${BrowserName} dla ${UserProfile}: ${FilePath}" "INFO"
            }
            return $true
        } else {
            Write-Log "Plik z hasłami ${BrowserName} dla ${UserProfile} nie istnieje: ${FilePath}" "INFO"
            return $false
        }
    }
    catch {
        $errorMessage = $_.Exception.Message
        Write-Log "Błąd podczas usuwania pliku ${BrowserName} dla ${UserProfile}: ${errorMessage}" "ERROR"
        return $false
    }
}

# Funkcja do czyszczenia Chrome/Brave/Edge (podobna struktura)
function Clear-ChromiumBasedBrowser {
    param(
        [string]$BrowserName,
        [string]$ProcessName,
        [string]$UserDataFolderName
    )
    
    Write-Log "=== Czyszczenie ${BrowserName} ===" "INFO"
    
    if ($BrowserName -eq "Microsoft Edge") {
        Write-Log "WAŻNE: Aby trwale usunąć hasła z Microsoft Edge, upewnij się, że synchronizacja haseł jest wyłączona w ustawieniach przeglądarki (edge://settings/passwords)." "WARNING"
    }

    # Sprawdź i zamknij procesy przeglądarki
    if (-not (Stop-BrowserProcess -ProcessName $ProcessName -BrowserName $BrowserName)) {
        Write-Log "Pominięto czyszczenie ${BrowserName} - nie udało się zamknąć procesów" "WARNING"
        return
    }
    
    # Pobierz wszystkie profile użytkowników
    $userProfiles = Get-ChildItem -Path $env:SystemDrive\Users -Directory -ErrorAction SilentlyContinue | 
                   Where-Object { $_.Name -notlike "*$" -and $_.Name -ne "Public" -and $_.Name -ne "Default" }
    
    $filesRemovedCount = 0
    
    foreach ($userProfile in $userProfiles) {
        $userName = $userProfile.Name
        $userDataBasePath = Join-Path $userProfile.FullName "AppData\Local\${UserDataFolderName}"
        
        if (Test-Path $userDataBasePath) {
            # Znajdź wszystkie profile przeglądarki (np. Default, Profile 1, Profile 2)
            $browserProfiles = Get-ChildItem -Path $userDataBasePath -Directory -ErrorAction SilentlyContinue | Where-Object { ($_.Name -like "Default" -or $_.Name -like "Profile*") -and -not [string]::IsNullOrWhiteSpace($_.Name) }

            foreach ($browserProfile in $browserProfiles) {
                Write-Log "Przetwarzanie profilu '${browserProfile.Name}' dla użytkownika '${userName}'..." "INFO"

                $filesToDelete = @(
                    (Join-Path $browserProfile.FullName "Login Data"),
                    (Join-Path $browserProfile.FullName "Login Data-journal"),
                    (Join-Path $browserProfile.FullName "Cookies")
                )

                foreach ($file in $filesToDelete) {
                    if (Test-Path $file) {
                        if (Remove-PasswordFile -FilePath $file -BrowserName $BrowserName -UserProfile "${userName} (${browserProfile.Name})") {
                            $filesRemovedCount++
                        }
                    }
                }
            }
        }
    }
    
    Write-Log "Zakończono czyszczenie ${BrowserName}. Usunięto pliki: ${filesRemovedCount}" "SUCCESS"
}

# Funkcja do czyszczenia Firefox
function Clear-Firefox {
    Write-Log "=== Czyszczenie Mozilla Firefox ===" "INFO"
    
    # Sprawdź i zamknij procesy Firefox
    if (-not (Stop-BrowserProcess -ProcessName "firefox" -BrowserName "Firefox")) {
        Write-Log "Pominięto czyszczenie Firefox - nie udało się zamknąć procesów" "WARNING"
        return
    }
    
    # Pobierz wszystkie profile użytkowników
    $userProfiles = Get-ChildItem -Path $env:SystemDrive\Users -Directory -ErrorAction SilentlyContinue | 
                   Where-Object { $_.Name -notlike "*$" -and $_.Name -ne "Public" -and $_.Name -ne "Default" }
    
    $filesRemoved = 0
    
    foreach ($userProfile in $userProfiles) {
        $userName = $userProfile.Name
        $firefoxProfilesPath = Join-Path $userProfile.FullName "AppData\Roaming\Mozilla\Firefox\Profiles"
        
        if (Test-Path $firefoxProfilesPath) {
            try {
                $loginFiles = Get-ChildItem -Path $firefoxProfilesPath -Recurse -Name "logins.json" -ErrorAction SilentlyContinue
                
                foreach ($loginFile in $loginFiles) {
                    $fullPath = Join-Path $firefoxProfilesPath $loginFile
                    if (Remove-PasswordFile -FilePath $fullPath -BrowserName "Firefox" -UserProfile $userName) {
                        $filesRemoved++
                    }
                }
            }
            catch {
                $errorMessage = $_.Exception.Message
                Write-Log "Błąd podczas przeszukiwania profili Firefox dla użytkownika ${userName}: ${errorMessage}" "ERROR"
            }
        } else {
            Write-Log "Katalog profili Firefox nie istnieje dla użytkownika ${userName}" "INFO"
        }
    }
    
    Write-Log "Zakończono czyszczenie Firefox. Usunięto pliki: ${filesRemoved}" "SUCCESS"
}

# Funkcja do agresywnego czyszczenia profili Microsoft Edge
function Clear-EdgeAggressive {
    param(
        [string]$ProcessName = "msedge",
        [string]$BrowserName = "Microsoft Edge",
        [string]$BackupRootPath
    )
    
    Write-Log "=== Agresywne czyszczenie ${BrowserName} ===" "WARNING"
    Write-Log "Ta metoda usunie całe foldery profili (historię, zakładki, ustawienia itp.)." "WARNING"

    # Kopia zapasowa zakładek Edge
    Backup-EdgeBookmarksToHTML -BackupRootPath $BackupRootPath

    Write-Log "WAŻNE: Aby trwale usunąć hasła, upewnij się, że synchronizacja haseł jest wyłączona w ustawieniach przeglądarki (edge://settings/passwords)." "WARNING"

    # Sprawdź i zamknij procesy przeglądarki
    if (-not (Stop-BrowserProcess -ProcessName $ProcessName -BrowserName $BrowserName)) {
        Write-Log "Pominięto czyszczenie ${BrowserName} - nie udało się zamknąć procesów" "WARNING"
        return
    }
    
    # Pobierz wszystkie profile użytkowników
    $userProfiles = Get-ChildItem -Path $env:SystemDrive\Users -Directory -ErrorAction SilentlyContinue | 
                   Where-Object { $_.Name -notlike "*$" -and $_.Name -ne "Public" -and $_.Name -ne "Default" }
    
    $profilesRemovedCount = 0
    
    foreach ($userProfile in $userProfiles) {
        $userName = $userProfile.Name
        $userDataBasePath = Join-Path $userProfile.FullName "AppData\Local\Microsoft\Edge\User Data"
        
        if (Test-Path $userDataBasePath) {
            # Znajdź wszystkie profile przeglądarki (np. Default, Profile 1, Profile 2)
            $browserProfiles = Get-ChildItem -Path $userDataBasePath -Directory -ErrorAction SilentlyContinue | Where-Object { ($_.Name -like "Default" -or $_.Name -like "Profile*") -and -not [string]::IsNullOrWhiteSpace($_.Name) }

            foreach ($browserProfile in $browserProfiles) {
                Write-Log "Usuwanie całego profilu '${browserProfile.Name}' dla użytkownika '${userName}'..." "INFO"
                if (-not $WhatIf) {
                    try {
                        Remove-Item -Path $browserProfile.FullName -Recurse -Force -ErrorAction Stop
                        Write-Log "Pomyślnie usunięto profil '${browserProfile.Name}' dla użytkownika '${userName}'" "SUCCESS"
                        $profilesRemovedCount++
                    }
                    catch {
                        $errorMessage = $_.Exception.Message
                        Write-Log "Błąd podczas usuwania profilu '${browserProfile.Name}' dla użytkownika '${userName}': ${errorMessage}" "ERROR"
                    }
                } else {
                    Write-Log "WhatIf: Usunięto by cały profil '${browserProfile.Name}' dla użytkownika '${userName}': ${browserProfile.FullName}" "INFO"
                    $profilesRemovedCount++
                }
            }
        }
    }
    
    Write-Log "Zakończono agresywne czyszczenie ${BrowserName}. Usunięto profile: ${profilesRemovedCount}" "SUCCESS"
}

# Funkcja do tworzenia kopii zapasowej zakładek Edge do formatu HTML
function Backup-EdgeBookmarksToHTML {
    param(
        [string]$BackupRootPath
    )

    Write-Log "=== Tworzenie kopii zapasowej zakładek Microsoft Edge do HTML ===" "INFO"

    $userProfiles = Get-ChildItem -Path $env:SystemDrive\Users -Directory -ErrorAction SilentlyContinue | 
                   Where-Object { $_.Name -notlike "*$" -and $_.Name -ne "Public" -and $_.Name -ne "Default" }

    $backupPerformed = $false

    foreach ($userProfile in $userProfiles) {
        $userName = $userProfile.Name
        $userDataBasePath = Join-Path $userProfile.FullName "AppData\Local\Microsoft\Edge\User Data"

        if (Test-Path $userDataBasePath) {
            $browserProfiles = Get-ChildItem -Path $userDataBasePath -Directory -ErrorAction SilentlyContinue | Where-Object { ($_.Name -like "Default" -or $_.Name -like "Profile*") -and -not [string]::IsNullOrWhiteSpace($_.Name) }

            foreach ($browserProfile in $browserProfiles) {
                $bookmarksFile = Join-Path $browserProfile.FullName "Bookmarks"
                if (Test-Path $bookmarksFile) {
                    $htmlBackupFile = Join-Path $BackupRootPath "Edge_Bookmarks_${userName}_${browserProfile.Name}.html"
                    Write-Log "Tworzenie kopii zapasowej zakładek dla ${userName} (${browserProfile.Name}) do ${htmlBackupFile}" "INFO"
                    
                    try {
                        # Nagłówek HTML
                        '<!DOCTYPE NETSCAPE-Bookmark-file-1><META HTTP-EQUIV="Content-Type" CONTENT="text/html; charset=UTF-8"><TITLE>Bookmarks</TITLE><H1>Bookmarks</H1><DL><p>' | Out-File -FilePath $htmlBackupFile -Force -Encoding utf8
                        
                        $data = Get-Content $bookmarksFile -Encoding UTF8 | Out-String | ConvertFrom-Json
                        $sections = $data.roots.PSObject.Properties | Select-Object -ExpandProperty name
                        
                        foreach ($entry in $sections) {
                            Get-BookmarkFolderHTML -Node $data.roots.$entry -OutputFilePath $htmlBackupFile
                        }
                        
                        # Stopka HTML
                        '</DL>' | Out-File -FilePath $htmlBackupFile -Append -Force -Encoding utf8
                        $backupPerformed = $true
                    }
                    catch {
                        Write-Log "Błąd podczas tworzenia kopii zapasowej zakładek dla ${userName} (${browserProfile.Name}): $($_.Exception.Message)" "ERROR"
                    }
                }
            }
        }
    }

    if ($backupPerformed) {
        Write-Log "Pomyślnie utworzono kopię zapasową zakładek Edge." "SUCCESS"
    } else {
        Write-Log "Nie znaleziono żadnych plików zakładek Edge do zarchiwizowania." "INFO"
    }
}

# Funkcja pomocnicza do rekurencyjnego przetwarzania folderów zakładek
function Get-BookmarkFolderHTML {
    [cmdletbinding()]
    Param(
        [Parameter(ValueFromPipeline=$true)] $Node,
        [string]$OutputFilePath
    )

    $Date_LDAP_NT_EPOCH = Get-Date -Year 1601 -Month 1 -Day 1 -Hour 0 -Minute 0 -Second 0

    foreach ($child in $Node.children) {
        $DateAdded = [Decimal]$child.date_added
        if ($DateAdded -gt 0) {
            $DateAdded = $Date_LDAP_NT_EPOCH.AddTicks($DateAdded * 10)
            $DateAdded = $DateAdded | Get-Date -UFormat %s
            $DateAdded = [int][double]::Parse($DateAdded) - 1
        }

        $DateModified = [Decimal]$child.date_modified
        if ($DateModified -gt 0) {
            $DateModified = $Date_LDAP_NT_EPOCH.AddTicks($DateModified * 10)
            $DateModified = $DateModified | Get-Date -UFormat %s
            $DateModified = [int][double]::Parse($DateModified) - 1
        }

        if ($child.type -eq 'folder') {
            "        <DT><H3 FOLDED ADD_DATE=`"$($DateAdded)`" LAST_MODIFIED=`"$($DateModified)`">$($child.name)</H3>" | Out-File -FilePath $OutputFilePath -Append -Force -Encoding utf8
            "        <DL><p>" | Out-File -FilePath $OutputFilePath -Append -Force -Encoding utf8
            Get-BookmarkFolderHTML -Node $child -OutputFilePath $OutputFilePath
            "        </DL><p>" | Out-File -FilePath $OutputFilePath -Append -Force -Encoding utf8
        } else {
            "        <DT><A HREF=`"$($child.url)`" ADD_DATE=`"$($DateAdded)`">$($child.name)</A>" | Out-File -FilePath $OutputFilePath -Append -Force -Encoding utf8
        }
    }
}

# Funkcja do tworzenia pliku z instrukcją importu zakładek
function Create-ImportInstructions {
    param(
        [string]$BackupPath
    )

    $instructionText = @"
# Instrukcja importu zakładek do przeglądarki Microsoft Edge

Twoja kopia zapasowa zakładek z przeglądarki Microsoft Edge została zapisana w tym folderze w pliku z rozszerzeniem .html.
Aby przywrócić zakładki, postępuj zgodnie z poniższymi krokami:

1.  **Otwórz przeglądarkę Microsoft Edge.**

2.  **Otwórz Menu Ulubionych:**
    *   Kliknij ikonę menu (trzy kropki) w prawym górnym rogu okna.
    *   Z menu wybierz **Ulubione**.

3.  **Przejdź do opcji importu:**
    *   W panelu "Ulubione", który się pojawi, ponownie kliknij ikonę z trzema kropkami.
    *   Wybierz opcję **Importuj dane przeglądarki**.

4.  **Wybierz źródło importu:**
    *   Na stronie ustawień, która się otworzy, znajdź sekcję "Importuj dane przeglądarki".
    *   Kliknij przycisk **Wybierz, co chcesz importować**.

5.  **Skonfiguruj import:**
    *   W nowym oknie, z rozwijanej listy "Importuj z", wybierz opcję **Plik HTML z ulubionymi lub zakładkami**.
    *   Upewnij się, że pole wyboru **Ulubione lub zakładki** jest zaznaczone.

6.  **Wybierz plik do importu:**
    *   Kliknij przycisk **Wybierz plik**.
    *   W oknie eksploratora plików przejdź do tego folderu.
    *   Wybierz plik z kopią zapasową zakładek. Nazwa pliku będzie wyglądać podobnie do: `Edge_Bookmarks_NAZWA-UŻYTKOWNIKA_Default.html`.

7.  **Zakończ proces:**
    *   Kliknij przycisk **Otwórz**, a następnie **Gotowe**.

Twoje zakładki zostały pomyślnie zaimportowane i powinny być teraz widoczne w menu "Ulubione".
"@

    $instructionFilePath = Join-Path $BackupPath "instrukcja_importu_zakładek.txt"
    try {
        $instructionText | Out-File -FilePath $instructionFilePath -Encoding UTF8 -Force
        Write-Log "Utworzono plik z instrukcją importu zakładek: $instructionFilePath" "SUCCESS"
    }
    catch {
        Write-Log "Nie udało się utworzyć pliku z instrukcją: $($_.Exception.Message)" "ERROR"
    }
}

# Główna funkcja
function Start-PasswordCleanup {
    $backupRootPath = Join-Path $env:USERPROFILE "Desktop\Bookmarks_Backup_$(Get-Date -Format 'yyyy-MM-dd_HH-mm-ss')"
    New-Item -ItemType Directory -Path $backupRootPath -Force | Out-Null

    # Utwórz plik z instrukcją
    Create-ImportInstructions -BackupPath $backupRootPath

    Write-Log "Rozpoczęcie czyszczenia plików z hasłami z przeglądarek..." "INFO"
    Write-Log "Tryb WhatIf: ${WhatIf}" "INFO"
    
    # Sprawdź uprawnienia administratora
    $isAdmin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole] "Administrator")
    if (-not $isAdmin) {
        Write-Log "UWAGA: Skrypt nie jest uruchomiony z uprawnieniami administratora. Niektóre operacje mogą się nie powieść." "WARNING"
    }
    
    # Czyszczenie Chrome
    Clear-ChromiumBasedBrowser -BrowserName "Google Chrome" -ProcessName "chrome" -UserDataFolderName "Google\Chrome\User Data"
    
    
    
    # Agresywne czyszczenie Edge z backupem zakładek
    Clear-EdgeAggressive -BackupRootPath $backupRootPath
    
    # Czyszczenie Firefox
    Clear-Firefox
    
    Write-Log "Zakończono czyszczenie wszystkich przeglądarek." "SUCCESS"
    
    if ($WhatIf) {
        Write-Log "Tryb WhatIf: Żadne pliki nie zostały faktycznie usunięte." "INFO"
    }

    # Informacja o kopii zapasowej
    Write-Host "`n--- Kopia Zapasowa i Instrukcje ---" -ForegroundColor Cyan
    Write-Host "Kopia zapasowa zakładek oraz szczegółowa instrukcja ich przywrócenia zostały zapisane w folderze:" -ForegroundColor Cyan
    Write-Host $backupRootPath -ForegroundColor Yellow
}

# Uruchomienie głównej funkcji
try {
    Start-PasswordCleanup
    Write-Log "Log file saved to: $logFile" "INFO"
}
catch {
    $errorMessage = $_.Exception.Message
    Write-Log "Krytyczny błąd podczas wykonywania skryptu: ${errorMessage}" "ERROR"
    Write-Log "Log file saved to: $logFile" "INFO"
    exit 1
}