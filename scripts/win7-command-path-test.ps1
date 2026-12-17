# Checks apps/desktop/scripts/command-path.ps1 in the PowerShell that runs it, against throwaway registry keys: installs and
# removes the dsh command for several initial PATH values, and expects PATH back as it was.
# DSH registers the command with PowerShell 7 on Windows 7, but its uninstaller cleans up with the system's 2.0, so run this in both:
#   powershell -NoProfile -InputFormat None -ExecutionPolicy Bypass -File win7-command-path-test.ps1 <path to command-path.ps1>
param([string]$Script)
$ErrorActionPreference = 'Stop'
. $Script
$root = 'Software\DshPathMatrix'
$cu = [Microsoft.Win32.Registry]::CurrentUser
$work = Join-Path $env:TEMP 'dsh-path-matrix'
$installation = Join-Path $work 'App'
$dir = Join-Path $installation 'resources\runtime\cli\bin'
$options = @{ EnvironmentKey = "$root\Environment"; OwnerKey = "$root\Command"; MachinePath = ''; MutexName = 'Local\DshPathMatrix' }
$fail = 0
function Read-PathValue {
    $k = $cu.OpenSubKey("$root\Environment")
    try { $v = $k.GetValue('Path', $null, 'DoNotExpandEnvironmentNames'); if ($null -eq $v) { '<absent>' } else { "[$v]" } } finally { $k.Close() }
}
function Set-InitialPath($value) {
    if ($cu.OpenSubKey($root)) { $cu.DeleteSubKeyTree($root) }
    $k = $cu.CreateSubKey("$root\Environment")
    if ($null -ne $value) { $k.SetValue('Path', $value, 'ExpandString') }
    $k.Close()
}
function Invoke-Operation([string]$operation, [string]$removed) {
    $state = Invoke-DshCommandPath -Request @{ operation = 'inspect'; directory = $dir } @options
    Invoke-DshCommandPath -Request @{ operation = $operation; directory = $dir; expected = $state.fingerprint } @options -RemovedInstallation $removed
}
function Test-Case([string]$name, [string]$actual, [string]$expected) {
    if ($actual -ceq $expected) { "PASS $name" } else { $script:fail++; "FAIL $name`r`n  actual   $actual`r`n  expected $expected" }
}
"PowerShell $($PSVersionTable.PSVersion)"
[void](New-Item -ItemType Directory -Force $dir); [IO.File]::WriteAllText((Join-Path $dir 'dsh.cmd'), '')
try {
    foreach ($case in @(
        @('absent', $null, "[$dir]"),
        @('empty', '', "[$dir;]"),
        @('one entry', 'C:\one', "[$dir;C:\one]"),
        @('two entries', '%USERPROFILE%\bin;C:\two', "[$dir;%USERPROFILE%\bin;C:\two]"),
        @('trailing separator', 'C:\one;', "[$dir;C:\one;]"),
        @('directory already listed', $dir, "[$dir;$dir]")
    )) {
        try {
            Set-InitialPath $case[1]; $before = Read-PathValue
            $s = Invoke-Operation 'install'
            Test-Case "$($case[0]): install" "$(Read-PathValue) managed=$($s.managed) available=$($s.available)" "$($case[2]) managed=True available=True"
            $s = Invoke-Operation 'install'
            Test-Case "$($case[0]): install again" (Read-PathValue) $case[2]
            $s = Invoke-Operation 'remove'
            Test-Case "$($case[0]): remove" "$(Read-PathValue) managed=$($s.managed)" "$before managed=False"
        } catch { $fail++; "FAIL $($case[0]): $($_.Exception.Message)" }
    }
    # What PowerShell 7 leaves when PATH did not exist: a single entry.
    try {
        Set-InitialPath $dir
        $k = $cu.CreateSubKey("$root\Command"); $k.SetValue('Directory', $dir); $k.SetValue('PathWasAbsent', 1); $k.SetValue('RetainedEntries', 0); $k.Close()
        $s = Invoke-Operation 'remove'
        Test-Case 'registered by PowerShell 7: remove' "$(Read-PathValue) managed=$($s.managed)" '<absent> managed=False'
    } catch { $fail++; "FAIL registered by PowerShell 7: $($_.Exception.Message)" }
    # The uninstaller's second pass removes an unowned entry once the installation directory is gone.
    Remove-Item -Recurse -Force $installation
    foreach ($case in @(@('unowned only entry', $dir, '[]'), @('unowned with another', "C:\one;$dir", '[C:\one]'), @('unrelated only entry', 'C:\one', '[C:\one]'))) {
        try {
            Set-InitialPath $case[1]; [void](Invoke-Operation 'remove' $installation)
            Test-Case "$($case[0]): cleanup" (Read-PathValue) $case[2]
        } catch { $fail++; "FAIL $($case[0]): $($_.Exception.Message)" }
    }
} finally {
    if ($cu.OpenSubKey($root)) { $cu.DeleteSubKeyTree($root) }
    if (Test-Path $work) { Remove-Item -Recurse -Force $work }
}
if ($fail) { "$fail FAILED"; exit 1 } else { 'ALL PASS' }
