Option Explicit
Dim sh, dir, args, i
Set sh = CreateObject("WScript.Shell")
dir = CreateObject("Scripting.FileSystemObject").GetParentFolderName(WScript.ScriptFullName)
args = ""
For i = 0 To WScript.Arguments.Count - 1
  args = args & " -Rom """ & WScript.Arguments(i) & """"
Next
sh.Run "powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & dir & "\DSperate-Launcher.ps1""" & args, 0, False
