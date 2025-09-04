# Windows System Repair Script with Real-Time Progress Display
# Shows actual command progress as it runs

# Force TLS 1.2
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# Self-elevate to Administrator
if (!([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "Requesting Administrator privileges..." -ForegroundColor Yellow
    Write-Host "Please click YES on the UAC prompt" -ForegroundColor Cyan
    
    $arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    
    try {
        Start-Process PowerShell.exe -Verb RunAs -ArgumentList $arguments
        exit
    }
    catch {
        Write-Host "ERROR: Failed to obtain Administrator privileges" -ForegroundColor Red
        Write-Host "Please run this script as Administrator manually" -ForegroundColor Yellow
        Write-Host "Press any key to exit..."
        $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
        exit 1
    }
}

Clear-Host

# Setup logging
$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$logPath = Join-Path $env:TEMP "Repair_$timestamp.log"

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "     NERDY NEIGHBOR REPAIR TOOL" -ForegroundColor Cyan
Write-Host "    Windows System Repair Utility" -ForegroundColor DarkCyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Computer:  $env:COMPUTERNAME" -ForegroundColor White
Write-Host "User:      $env:USERNAME" -ForegroundColor White
Write-Host "Log File:  $logPath" -ForegroundColor White
Write-Host "Time:      $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" -ForegroundColor White
Write-Host ""
Write-Host "IMPORTANT: Each tool will show its own progress indicator" -ForegroundColor Yellow
Write-Host ""

# Start transcript for logging only
Start-Transcript -Path $logPath -Force | Out-Null

try {
    $drive = $env:SystemDrive
    $hasErrors = $false
    
    # Step 1: CHKDSK
    Write-Host "========================================" -ForegroundColor DarkCyan
    Write-Host "[1/4] DISK CHECK (CHKDSK)" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor DarkCyan
    Write-Host "Command: chkdsk $drive /scan /forceofflinefix" -ForegroundColor Gray
    Write-Host "Purpose: Scan disk for errors and bad sectors" -ForegroundColor Gray
    Write-Host ""
    Write-Host "Starting CHKDSK..." -ForegroundColor Yellow
    Write-Host ""
    
    # Run CHKDSK with real-time output - try /scan first, fall back if needed
    $chkdskExit = 0
    
    # First try with /scan /forceofflinefix (better for shadow copy issues)
    & chkdsk.exe $drive /scan /forceofflinefix
    $chkdskExit = $LASTEXITCODE
    
    # If shadow copy error, try without /perf
    if ($chkdskExit -eq 10 -or $chkdskExit -eq 50) {
        Write-Host ""
        Write-Host "Retrying CHKDSK without performance scan..." -ForegroundColor Yellow
        Write-Host ""
        & chkdsk.exe $drive /scan
        $chkdskExit = $LASTEXITCODE
    }
    
    # If still failing, try simple read-only scan
    if ($chkdskExit -ne 0 -and $chkdskExit -ne 1 -and $chkdskExit -ne 2 -and $chkdskExit -ne 3) {
        Write-Host ""
        Write-Host "Running read-only disk check..." -ForegroundColor Yellow
        Write-Host ""
        & chkdsk.exe $drive
        $chkdskExit = $LASTEXITCODE
    }
    
    Write-Host ""
    if ($chkdskExit -eq 0) {
        Write-Host "[SUCCESS] No disk errors found" -ForegroundColor Green
    }
    elseif ($chkdskExit -eq 1 -or $chkdskExit -eq 2) {
        Write-Host "[SUCCESS] Minor issues fixed or cleanup performed" -ForegroundColor Green
    }
    elseif ($chkdskExit -eq 3) {
        Write-Host "[WARNING] Disk errors found - offline repair needed at next reboot" -ForegroundColor Yellow
        $hasErrors = $true
    }
    else {
        Write-Host "[WARNING] CHKDSK completed with code $chkdskExit - continuing with other repairs" -ForegroundColor Yellow
        $hasErrors = $true
    }
    Write-Host ""
    
    # Pause briefly
    Start-Sleep -Seconds 2
    
    # Step 2: SFC First Pass
    Write-Host "========================================" -ForegroundColor DarkCyan
    Write-Host "[2/4] SYSTEM FILE CHECKER - PASS 1" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor DarkCyan
    Write-Host "Command: sfc /scannow" -ForegroundColor Gray
    Write-Host "Purpose: Scan and repair Windows system files" -ForegroundColor Gray
    Write-Host ""
    Write-Host "Starting SFC (this takes 10-20 minutes)..." -ForegroundColor Yellow
    Write-Host "You will see percentage progress below:" -ForegroundColor Yellow
    Write-Host ""
    
    # Run SFC with real-time output
    & sfc.exe /scannow
    $sfcExit = $LASTEXITCODE
    
    Write-Host ""
    if ($sfcExit -eq 0) {
        Write-Host "[SUCCESS] System file scan completed successfully" -ForegroundColor Green
    }
    else {
        Write-Host "[WARNING] System files may need repair - will retry after DISM" -ForegroundColor Yellow
        $hasErrors = $true
    }
    Write-Host ""
    
    # Pause briefly
    Start-Sleep -Seconds 2
    
    # Step 3: DISM
    Write-Host "========================================" -ForegroundColor DarkCyan
    Write-Host "[3/4] DEPLOYMENT IMAGE SERVICING (DISM)" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor DarkCyan
    Write-Host "Command: DISM /Online /Cleanup-Image /RestoreHealth" -ForegroundColor Gray
    Write-Host "Purpose: Repair Windows component store" -ForegroundColor Gray
    Write-Host ""
    Write-Host "Starting DISM (this takes 15-30 minutes)..." -ForegroundColor Yellow
    Write-Host "Progress will be shown as percentage below:" -ForegroundColor Yellow
    Write-Host "Note: DISM may download files from Windows Update" -ForegroundColor Yellow
    Write-Host ""
    
    # Run DISM with real-time output
    & DISM.exe /Online /Cleanup-Image /RestoreHealth
    $dismExit = $LASTEXITCODE
    
    # If RestoreHealth not supported (older Windows), try CheckHealth
    if ($dismExit -eq 87) {
        Write-Host ""
        Write-Host "RestoreHealth not supported on this Windows version" -ForegroundColor Yellow
        Write-Host "Running basic health check instead..." -ForegroundColor Yellow
        Write-Host ""
        
        & DISM.exe /Online /Cleanup-Image /CheckHealth
        $dismExit = $LASTEXITCODE
    }
    
    Write-Host ""
    if ($dismExit -eq 0) {
        Write-Host "[SUCCESS] Component store repair completed" -ForegroundColor Green
    }
    else {
        Write-Host "[WARNING] DISM completed with warnings" -ForegroundColor Yellow
        $hasErrors = $true
    }
    Write-Host ""
    
    # Pause briefly
    Start-Sleep -Seconds 2
    
    # Step 4: SFC Second Pass
    Write-Host "========================================" -ForegroundColor DarkCyan
    Write-Host "[4/4] SYSTEM FILE CHECKER - FINAL PASS" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor DarkCyan
    Write-Host "Command: sfc /scannow" -ForegroundColor Gray
    Write-Host "Purpose: Final verification of system files" -ForegroundColor Gray
    Write-Host ""
    Write-Host "Starting final SFC scan..." -ForegroundColor Yellow
    Write-Host "You will see percentage progress below:" -ForegroundColor Yellow
    Write-Host ""
    
    # Run SFC with real-time output
    & sfc.exe /scannow
    $sfc2Exit = $LASTEXITCODE
    
    Write-Host ""
    if ($sfc2Exit -eq 0) {
        Write-Host "[SUCCESS] Final system file verification passed" -ForegroundColor Green
    }
    else {
        Write-Host "[WARNING] Some system files may still need attention" -ForegroundColor Yellow
        $hasErrors = $true
    }
    Write-Host ""
    
    # Final Summary
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "  REPAIR PROCESS COMPLETE" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""
    
    if ($hasErrors) {
        Write-Host "Status: COMPLETED WITH WARNINGS" -ForegroundColor Yellow
        Write-Host ""
        Write-Host "Some issues were detected. Recommendations:" -ForegroundColor Yellow
        Write-Host "  1. Restart your computer" -ForegroundColor White
        Write-Host "  2. Run Windows Update" -ForegroundColor White
        Write-Host "  3. Run this script again after reboot" -ForegroundColor White
        
        if ($chkdskExit -eq 3) {
            Write-Host ""
            Write-Host "IMPORTANT: Disk errors need offline repair!" -ForegroundColor Red
            Write-Host ""
            Write-Host "Schedule CHKDSK for next reboot? (Y/N):" -ForegroundColor Cyan
            $response = Read-Host
            if ($response -eq 'Y' -or $response -eq 'y') {
                Write-Host "Scheduling disk check..." -ForegroundColor Yellow
                & chkdsk.exe $drive /f /x
                Write-Host ""
                Write-Host "Disk check scheduled for next reboot" -ForegroundColor Green
            }
        }
    }
    else {
        Write-Host "Status: ALL REPAIRS SUCCESSFUL!" -ForegroundColor Green
        Write-Host ""
        Write-Host "Your system is healthy. No issues detected." -ForegroundColor Green
    }
    
    Write-Host ""
    Write-Host "Full log saved to:" -ForegroundColor Gray
    Write-Host "$logPath" -ForegroundColor Cyan
}
catch {
    Write-Host ""
    Write-Host "[ERROR] An unexpected error occurred:" -ForegroundColor Red
    Write-Host "$($_.Exception.Message)" -ForegroundColor Red
    Write-Host ""
    Write-Host "Log saved to: $logPath" -ForegroundColor Gray
}
finally {
    Stop-Transcript -ErrorAction SilentlyContinue | Out-Null
    
    Write-Host ""
    Write-Host "Press any key to exit..." -ForegroundColor Gray
    $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
}
