@echo off
:: ============================================================================
::  TOGGLE_SSD USER SETTINGS  (Timings are in milliseconds: 1000 ms = 1 sec)
::  Edit the values on the right of '=' and save. Takes effect on next run.
:: ============================================================================

:: Auto-close delay after task finishes (0 = stay open until Esc or X clicked)
set "CFG_AUTO_CLOSE_MS=5000"

:: Short startup pause after showing card before running disk toggle
set "CFG_START_DELAY_MS=50"

:: Grace delay after an error before any click/keypress dismisses the card
set "CFG_ERROR_ARM_MS=400"

:: Polling speed for click/keypress error dismissal
set "CFG_ERROR_POLL_MS=60"

:: Popup card size in pixels (0 = Auto-scale cleanly to your screen resolution)
set "CFG_WIN_WIDTH=0"
set "CFG_WIN_HEIGHT=0"

:: Margin distance from the bottom-right corner of the working area (in pixels)
set "CFG_EDGE_MARGIN_PX=12"

:: Windows 11 rounded corners (1 = Rounded, 0 = Sharp)
set "CFG_ROUNDED_CORNERS=1"

:: Target disk bus type (keep USB for external SSD)
set "CFG_BUS_TYPE=USB"

:: Optional partial name filter if multiple USB drives are plugged in (blank = first USB disk)
set "CFG_DISK_NAME_FILTER="

:: Safely dismount drive letters via fsutil before taking offline (1 = Yes, 0 = No)
set "CFG_DISMOUNT_VOLUMES=1"

:: Card header title and custom online note (leave CFG_ONLINE_NOTE blank to hide)
set "CFG_WINDOW_TITLE=SSD Virtual Toggle"
set "CFG_ONLINE_NOTE=D: & E: ready"

:: ============================================================================
::  CORE ENGINE (No need to edit below this line)
:: ============================================================================
set "SELF=%~f0"
set "ARG=%~1"
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -Command "$m='::#PS_'+'START#'; Invoke-Expression ((Get-Content -LiteralPath $env:SELF -Raw) -split $m, 2)[1]"
exit /b
::#PS_START#
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

function Get-CfgInt([string]$Name, [int]$Default, [int]$Min = 0) {
    $raw = [Environment]::GetEnvironmentVariable($Name)
    $val = 0
    if (-not [string]::IsNullOrWhiteSpace($raw) -and [int]::TryParse($raw.Trim(), [ref]$val)) {
        if ($val -ge $Min) { return $val }
    }
    return $Default
}

function Get-CfgStr([string]$Name, [string]$Default, [bool]$AllowEmpty = $false) {
    $raw = [Environment]::GetEnvironmentVariable($Name)
    if ($null -eq $raw) { return $Default }
    $trimmed = $raw.Trim()
    if (-not $AllowEmpty -and $trimmed.Length -eq 0) { return $Default }
    return $trimmed
}

$cfgAutoClose   = Get-CfgInt 'CFG_AUTO_CLOSE_MS'    5000 0
$cfgStartDelay  = Get-CfgInt 'CFG_START_DELAY_MS'   50   10
$cfgErrorArm    = Get-CfgInt 'CFG_ERROR_ARM_MS'     400  50
$cfgErrorPoll   = Get-CfgInt 'CFG_ERROR_POLL_MS'    60   20
$cfgWinW        = Get-CfgInt 'CFG_WIN_WIDTH'        0    0
$cfgWinH        = Get-CfgInt 'CFG_WIN_HEIGHT'       0    0
$cfgMargin      = Get-CfgInt 'CFG_EDGE_MARGIN_PX'   12   0
$cfgRounded     = (Get-CfgInt 'CFG_ROUNDED_CORNERS' 1    0) -ne 0
$cfgBusType     = Get-CfgStr 'CFG_BUS_TYPE'         'USB'
$cfgDiskFilter  = Get-CfgStr 'CFG_DISK_NAME_FILTER' ''    $true
$cfgDismount    = (Get-CfgInt 'CFG_DISMOUNT_VOLUMES' 1   0) -ne 0
$cfgTitle       = Get-CfgStr 'CFG_WINDOW_TITLE'     'SSD Virtual Toggle'
$cfgOnlineNote  = Get-CfgStr 'CFG_ONLINE_NOTE'      ''    $true

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class NativeUI {
    [DllImport("dwmapi.dll")]
    public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int attrValue, int attrSize);
    [DllImport("user32.dll")]
    public static extern short GetAsyncKeyState(int vKey);
    [DllImport("user32.dll")]
    public static extern bool SetForegroundWindow(IntPtr hWnd);
}
"@

# Fixed standardized width & height (custom px if set, otherwise auto-scaled)
$wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
$winW = if ($cfgWinW -gt 0) { $cfgWinW } else { [Math]::Max(480, [Math]::Min(640, [int]($wa.Width * 0.36))) }
$winH = if ($cfgWinH -gt 0) { $cfgWinH } else { [Math]::Max(155, [Math]::Min(210, [int]($wa.Height * 0.19))) }

$bgColor = [System.Drawing.Color]::FromArgb(32, 32, 32)
$borderColor = [System.Drawing.Color]::FromArgb(62, 62, 62)

$form = New-Object System.Windows.Forms.Form
$form.FormBorderStyle = 'None'
$form.StartPosition = 'Manual'
$form.Size = New-Object System.Drawing.Size($winW, $winH)
$form.Location = New-Object System.Drawing.Point(($wa.Right - $winW - $cfgMargin), ($wa.Bottom - $winH - $cfgMargin))
$form.BackColor = $bgColor
$form.TopMost = $true
$form.ShowInTaskbar = $false
$form.KeyPreview = $true
$form.Padding = New-Object System.Windows.Forms.Padding(1)

if ($cfgRounded) {
    $form.Add_HandleCreated({
        try {
            $round = 2
            [void][NativeUI]::DwmSetWindowAttribute($form.Handle, 33, [ref]$round, 4)
        } catch {}
    })
}

$form.Add_Paint({
    param($s, $e)
    $pen = New-Object System.Drawing.Pen($borderColor, 1)
    $e.Graphics.DrawRectangle($pen, 0, 0, ($form.Width - 1), ($form.Height - 1))
    $pen.Dispose()
})

$header = New-Object System.Windows.Forms.Panel
$header.Dock = 'Top'
$header.Height = 32
$header.BackColor = [System.Drawing.Color]::FromArgb(38, 38, 38)
$header.Padding = New-Object System.Windows.Forms.Padding(12, 0, 6, 0)

$lblTitle = New-Object System.Windows.Forms.Label
$lblTitle.Text = $cfgTitle
$lblTitle.ForeColor = [System.Drawing.Color]::FromArgb(225, 225, 225)
$lblTitle.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)
$lblTitle.Dock = 'Fill'
$lblTitle.TextAlign = 'MiddleLeft'

$btnX = New-Object System.Windows.Forms.Button
$btnX.Text = [char]0x2715
$btnX.Dock = 'Right'
$btnX.Width = 30
$btnX.FlatStyle = 'Flat'
$btnX.FlatAppearance.BorderSize = 0
$btnX.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(196, 43, 28)
$btnX.BackColor = [System.Drawing.Color]::Transparent
$btnX.ForeColor = [System.Drawing.Color]::FromArgb(190, 190, 190)
$btnX.Font = New-Object System.Drawing.Font('Segoe UI', 9)
$btnX.TabStop = $false
$btnX.Add_Click({ $form.Close() })

$header.Controls.Add($lblTitle)
$header.Controls.Add($btnX)

$box = New-Object System.Windows.Forms.RichTextBox
$box.Dock = 'Fill'
$box.BackColor = $bgColor
$box.ForeColor = [System.Drawing.Color]::Gainsboro
$box.Font = New-Object System.Drawing.Font('Consolas', 9.5)
$box.BorderStyle = 'None'
$box.ReadOnly = $true
$box.TabStop = $false
$box.WordWrap = $true
$box.ScrollBars = 'Vertical'
$box.Cursor = [System.Windows.Forms.Cursors]::Arrow

$body = New-Object System.Windows.Forms.Panel
$body.Dock = 'Fill'
$body.Padding = New-Object System.Windows.Forms.Padding(12, 10, 12, 10)
$body.BackColor = $bgColor
$body.Controls.Add($box)

$form.Controls.Add($body)
$form.Controls.Add($header)

$script:canDismissError = $false

$closeTimer = New-Object System.Windows.Forms.Timer
$closeTimer.Interval = [Math]::Max(100, $cfgAutoClose)
$closeTimer.Add_Tick({
    $closeTimer.Stop()
    $form.Close()
})

function Start-AutoClose {
    if ($cfgAutoClose -gt 0) { $closeTimer.Start() }
}

function Write-Log([string]$Text, [System.Drawing.Color]$Color) {
    $box.SelectionStart = $box.TextLength
    $box.SelectionLength = 0
    $box.SelectionColor = $Color
    $box.AppendText("$Text`r`n")
    $box.ScrollToCaret()
    if ($closeTimer.Enabled) {
        $closeTimer.Stop()
        $closeTimer.Start()
    }
    [System.Windows.Forms.Application]::DoEvents()
}

# Dismiss error on any mouse click (inside or outside box) or any keypress
$dismissPoll = New-Object System.Windows.Forms.Timer
$dismissPoll.Interval = $cfgErrorPoll
$dismissPoll.Add_Tick({
    if (-not $script:canDismissError) { return }
    foreach ($vk in @(0x01, 0x02, 0x04)) {
        if (([NativeUI]::GetAsyncKeyState($vk) -band 0x8000) -ne 0) {
            $dismissPoll.Stop()
            $form.Close()
            return
        }
    }
    for ($vk = 0x08; $vk -le 0xDF; $vk++) {
        if ($vk -in @(0x14, 0x90, 0x91)) { continue }
        if (([NativeUI]::GetAsyncKeyState($vk) -band 0x8000) -ne 0) {
            $dismissPoll.Stop()
            $form.Close()
            return
        }
    }
})

$armTimer = New-Object System.Windows.Forms.Timer
$armTimer.Interval = $cfgErrorArm
$armTimer.Add_Tick({
    $armTimer.Stop()
    $script:canDismissError = $true
    $dismissPoll.Start()
})

$form.Add_KeyDown({
    if ($script:canDismissError -or $_.KeyCode -eq 'Escape') { $form.Close() }
})
$form.Add_Deactivate({
    if ($script:canDismissError) { $form.Close() }
})
$box.Add_MouseDown({
    if ($script:canDismissError) { $form.Close() }
})
$form.Add_FormClosed({
    $closeTimer.Stop()
    $armTimer.Stop()
    $dismissPoll.Stop()
})

$runTimer = New-Object System.Windows.Forms.Timer
$runTimer.Interval = $cfgStartDelay
$runTimer.Add_Tick({
    $runTimer.Stop()
    try {
        $folder = [System.IO.Path]::GetDirectoryName($env:SELF)
        $markerPath = [System.IO.Path]::Combine($folder, '.ssd_task_path')

        $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
        if (-not $isAdmin) {
            $vbs = [System.IO.Path]::ChangeExtension($env:SELF, '.vbs')
            if (Test-Path -LiteralPath $vbs) {
                Start-Process 'wscript.exe' -ArgumentList "`"$vbs`""
                $form.Close()
                return
            }
            throw 'Administrator rights required. Run Toggle_SSD.vbs instead.'
        }

        if ($env:ARG -eq '--uninstall-run') {
            Write-Log '> Removing whitelist task and traces...' ([System.Drawing.Color]::Cyan)
            Unregister-ScheduledTask -TaskName 'SSD_Virtual_Toggle' -Confirm:$false -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $markerPath -Force -ErrorAction SilentlyContinue
            Remove-Item -Path 'HKCU:\Software\SSD_Virtual_Toggle' -Recurse -Force -ErrorAction SilentlyContinue
            Write-Log '[CLEANED] All automation entries removed.' ([System.Drawing.Color]::LightGreen)
            Start-AutoClose
            return
        }

        if ($env:ARG -eq '--install') {
            Write-Log '> Whitelisting zero-popup Admin task...' ([System.Drawing.Color]::Cyan)
            $vbsPath = [System.IO.Path]::ChangeExtension($env:SELF, '.vbs')
            $userId = [Security.Principal.WindowsIdentity]::GetCurrent().Name

            $action = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument "`"$vbsPath`" --run"
            $principal = New-ScheduledTaskPrincipal -UserId $userId -LogonType Interactive -RunLevel Highest
            $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 5) -MultipleInstances IgnoreNew

            $cimClass = Get-CimClass -ClassName MSFT_TaskEventTrigger -Namespace Root/Microsoft/Windows/TaskScheduler
            $trigger = New-CimInstance -CimClass $cimClass -ClientOnly
            $trigger.Subscription = "<QueryList><Query Id='0' Path='Application'><Select Path='Application'>*[System[Provider[@Name='WSH'] and (EventID=4)]] and *[EventData[Data='SSD_VIRTUAL_TOGGLE_TRIGGER']]</Select></Query></QueryList>"
            $trigger.Enabled = $true

            Register-ScheduledTask -TaskName 'SSD_Virtual_Toggle' -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null

            try {
                $sched = New-Object -ComObject 'Schedule.Service'
                $sched.Connect()
                $t = $sched.GetFolder('\').GetTask('SSD_Virtual_Toggle')
                $sddl = $t.GetSecurityDescriptor(0x4)
                if ($sddl -notmatch 'GRGX;;;AU' -and $sddl -notmatch '0x1200a9;;;AU') {
                    $sddl = $sddl + '(A;;GRGX;;;AU)'
                    $t.SetSecurityDescriptor($sddl, 0)
                }
            } catch {}

            Remove-Item -Path 'HKCU:\Software\SSD_Virtual_Toggle' -Recurse -Force -ErrorAction SilentlyContinue
            if (Test-Path -LiteralPath $markerPath) { (Get-Item -LiteralPath $markerPath -Force).Attributes = 'Normal' }
            Set-Content -LiteralPath $markerPath -Value $env:SELF -Encoding ASCII
            (Get-Item -LiteralPath $markerPath -Force).Attributes = 'Hidden'

            Write-Log '[OK] Whitelisted with zero Registry keys.' ([System.Drawing.Color]::LightGreen)
        }

        Write-Log "> Checking external $cfgBusType SSD..." ([System.Drawing.Color]::Silver)
        $disks = @(Get-Disk | Where-Object { $_.BusType -eq $cfgBusType })
        if (-not [string]::IsNullOrWhiteSpace($cfgDiskFilter)) {
            $disks = @($disks | Where-Object { $_.FriendlyName -like "*$cfgDiskFilter*" })
        }
        $disk = $disks | Select-Object -First 1
        if (-not $disk) {
            if (-not [string]::IsNullOrWhiteSpace($cfgDiskFilter)) {
                throw "No $cfgBusType disk matching '*$cfgDiskFilter*' detected. Check the cable or CFG_DISK_NAME_FILTER."
            }
            throw "No external $cfgBusType SSD detected. Check that the USB cable is plugged in."
        }

        if ($disk.IsOffline) {
            Set-Disk -Number $disk.Number -IsOffline $false
            $suffix = if ([string]::IsNullOrWhiteSpace($cfgOnlineNote)) { '' } else { " ($cfgOnlineNote)" }
            Write-Log ("[PLUGGED IN] " + $disk.FriendlyName + " is ONLINE$suffix.") ([System.Drawing.Color]::LimeGreen)
        } else {
            if ($cfgDismount) {
                Get-Partition -DiskNumber $disk.Number | Where-Object { $_.DriveLetter } | ForEach-Object {
                    $dl = "$($_.DriveLetter):"
                    $prevEAP = $ErrorActionPreference
                    $ErrorActionPreference = 'Continue'
                    & fsutil volume dismount $dl 2>&1 | Out-Null
                    $ErrorActionPreference = $prevEAP
                }
            }
            Set-Disk -Number $disk.Number -IsOffline $true
            Write-Log ("[UNPLUGGED] " + $disk.FriendlyName + " is OFFLINE (Safe to unplug).") ([System.Drawing.Color]::Gold)
        }

        # Countdown starts only after the final message finishes
        Start-AutoClose
    } catch {
        $closeTimer.Stop()
        Write-Log '[ERROR] Operation failed:' ([System.Drawing.Color]::Tomato)
        Write-Log $_.Exception.Message ([System.Drawing.Color]::Salmon)
        Write-Log 'Click anywhere or press any key to close.' ([System.Drawing.Color]::DarkGray)
        [void][NativeUI]::SetForegroundWindow($form.Handle)
        $form.Activate()
        $armTimer.Start()
    }
})

$runTimer.Start()
[void]$form.ShowDialog()