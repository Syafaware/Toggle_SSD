Option Explicit
Dim fso, WshShell, ShellApp, folder, baseName, batPath, markerPath, savedPath, ts, arg, rc

Set fso = CreateObject("Scripting.FileSystemObject")
Set WshShell = CreateObject("WScript.Shell")

folder = fso.GetParentFolderName(WScript.ScriptFullName)
baseName = fso.GetBaseName(WScript.ScriptFullName)
batPath = fso.BuildPath(folder, baseName & ".bat")
markerPath = fso.BuildPath(folder, ".ssd_task_path")

If Not fso.FileExists(batPath) Then
    MsgBox "Could not find " & baseName & ".bat in the same folder!", 16, "SSD Toggle Error"
    WScript.Quit 1
End If

arg = ""
If WScript.Arguments.Count > 0 Then arg = LCase(WScript.Arguments(0))

' Internal silent launch from Task Scheduler or setup
If arg = "--run" Or arg = "--install" Or arg = "--uninstall-run" Then
    WshShell.Run """" & batPath & """ " & arg, 0, False
    WScript.Quit 0
End If

' Optional full cleanup mode: run "Toggle_SSD.vbs --uninstall"
If arg = "--uninstall" Then
    Set ShellApp = CreateObject("Shell.Application")
    ShellApp.ShellExecute "wscript.exe", """" & WScript.ScriptFullName & """ --uninstall-run", "", "runas", 1
    WScript.Quit 0
End If

' Check local folder marker (zero Registry keys used)
savedPath = ""
If fso.FileExists(markerPath) Then
    On Error Resume Next
    Set ts = fso.OpenTextFile(markerPath, 1)
    If Err.Number = 0 Then
        If Not ts.AtEndOfStream Then savedPath = Trim(ts.ReadLine)
        ts.Close
    End If
    Err.Clear
    On Error GoTo 0
End If

If LCase(savedPath) = LCase(batPath) Then
    rc = WshShell.Run("schtasks /run /tn ""SSD_Virtual_Toggle""", 0, True)
    If rc <> 0 Then
        WshShell.LogEvent 4, "SSD_VIRTUAL_TOGGLE_TRIGGER"
    End If
    WScript.Quit 0
End If

' One-time whitelist registration (only runs once, or after moving/renaming the folder)
Set ShellApp = CreateObject("Shell.Application")
ShellApp.ShellExecute "wscript.exe", """" & WScript.ScriptFullName & """ --install", "", "runas", 1