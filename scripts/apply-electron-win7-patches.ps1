# Applies patches\Electron-for-windows-7\v44.2.0 to the synced checkout in e\src.
# Order, following the patch repository's own chromium\apply_patches.bat:
#   1. chromium\<hash>.diff for each line of commit_hashes.txt, LAST line first (the .bat reverses it),
#      with `git apply --ignore-space-change`, checked before applying and stopping at the first failure;
#   2. electron\*.diff in src\electron;
#   3. third_party\electron_node\* in src\third_party\electron_node;
#   4. the two root-level patches (ui\views\win, third_party\nearby) in src;
#   5. our own fixes in win7-fixes\electron\<path under src>\*.patch, in the repository at that path.
# The chromium\ patches listed in $skip below are not applied. Re-running skips patches whose reverse already applies.
# Do not run `gclient sync` afterwards: it resets the tree.
param([string] $Src = (Join-Path (Split-Path $PSScriptRoot) 'e\src'))
$ErrorActionPreference = 'Stop'
$patches = Join-Path (Split-Path $PSScriptRoot) 'patches\Electron-for-windows-7\v44.2.0'
$fixes = Join-Path (Split-Path $PSScriptRoot) 'win7-fixes\electron'
$env:GIT_CONFIG_COUNT = '1'; $env:GIT_CONFIG_KEY_0 = 'core.autocrlf'; $env:GIT_CONFIG_VALUE_0 = 'false'

# chromium\ patches we leave out, so these files keep the upstream code. Each one undoes an upstream change that
# moved to Vista or Windows 7 APIs (SRWLock, condition variables, InitOnce, GetThreadGroupAffinity), putting back
# XP-era code that Windows 7 does not need. Eleven of them swap SRWLock for a hand-written "push lock". When the lock
# is contended, it waits on an event from CreateEvent, and a successful CreateEvent sets the thread's last error to 0.
# In PartitionAlloc that happens inside malloc/free, and code that frees memory between a failed Win32 call and
# GetLastError() then takes the failure for success. libuv's opendir of a missing directory returned a NULL
# directory and crashed the Host (dsh-win7 issue #4). No other patch touches the files these change.
# In a tree where one of them is applied, it is reverted, last applied first, before the rest are checked.
$skip = [ordered]@{
  '110ad5835ecd66995d0e7f66dca1b90dea595f5a' = 'libwebp thread_utils.c: emulated condition variable'
  '9dadc3b6e1c2d5e2e8a3b1188c905d5541a75df7' = 'BoringSSL CRYPTO_once without INIT_ONCE'
  '156edfe5361ad635c091265eb8035f2c310371d3' = 'BoringSSL CRYPTO_MUTEX: push lock'
  '2967bf355e1b8e3e89ab0e3cd5196ec930b97182' = 'libaom aom_pthread.h: emulated condition variable'
  '8cc525e82b639932870e4666c524420ff2c8536a' = 'libvpx vpx_pthread.h: emulated condition variable'
  '9b121dfc32810250938021952aab4172a988cb56' = 'ffmpeg w32pthreads.h: push lock, emulated condition variable and once'
  'f4f0f0e2af28098ac58f8548b13d1a1f46d7c846' = 'abseil win32_waiter.cc: push lock, emulated condition variable'
  'eb7d5b69e97f8e7982f59a3ce64da15af4940dfd' = 'BoringSSL thread-local destructors: CRITICAL_SECTION'
  '9a33184db45f00f4b929a2696229015258e66f3c' = 'dav1d thread.h: push lock, emulated condition variable and once'
  '4b298260f5327c09983083055a5775d5ce719cc1' = 'libc++ thread_win32.cpp: push lock, emulated condition variable, call_once, TLS, GetThreadId'
  'd7f053aa4653dd20df166d5b6258ac85893b90dd' = 'PartitionAlloc SpinningMutex: push lock'
  '9636af88b892703ed13ce9216723c63029b6dd1a' = 'dav1d cpu.c: GetThreadGroupAffinity looked up at run time'
  'd77922a23d5a7615fcd42b05c0fcc5b2e2f25e94' = 'libaom aom_pthread.h: push lock'
  '54f23b049e06b2397722c2b3ee8e0e7bc4e6bf9b' = 'libwebp dsp/cpu.h: push lock'
  'fdf1db62ef7ffe0f0dc77eac18c814a883fd55a0' = 'libvpx vpx_pthread.h: push lock'
  '6680723e663ce279fcf56355ff17513f07397a53' = 'libwebp thread_utils.c: push lock'
  '932ea64e32ee29518e601b8b1dcc4f40d2ca77ad' = 'XNNPACK init-once.c: push lock'
}

function Apply-One([string] $repo, [string] $patch) {
  $name = Split-Path $patch -Leaf
  git -C $repo apply --check --ignore-space-change $patch 2>$null
  if ($LASTEXITCODE -eq 0) {
    git -C $repo apply --ignore-space-change $patch
    if ($LASTEXITCODE -ne 0) { throw "apply failed after a clean check: $name" }
    return 'applied'
  }
  git -C $repo apply --check --reverse --ignore-space-change $patch 2>$null
  if ($LASTEXITCODE -eq 0) { return 'already' }
  git -C $repo apply --check --verbose --ignore-space-change $patch 2>&1 | Select-Object -Last 15 | ForEach-Object { Write-Host "    $_" }
  throw "patch does not apply: $name (in $repo)"
}

$hashes = Get-Content (Join-Path $patches 'chromium\commit_hashes.txt') | Where-Object { $_.Trim() } | ForEach-Object { $_.Trim() }
foreach ($hash in $skip.Keys) { if ($hashes -notcontains $hash) { throw "skip list names a patch the patch repository does not list: $hash" } }
# commit_hashes.txt order is the reverse of the order applied, so walking it forward reverts the last applied first.
foreach ($hash in ($hashes | Where-Object { $skip.Contains($_) })) {
  $patch = Join-Path $patches "chromium\$hash.diff"
  git -C $Src apply --check --reverse --ignore-space-change $patch 2>$null
  if ($LASTEXITCODE -eq 0) {
    git -C $Src apply --reverse --ignore-space-change $patch
    if ($LASTEXITCODE -ne 0) { throw "revert failed after a clean check: $hash" }
    $state = 'reverted'
  } else {
    $state = 'skipped'
  }
  Write-Host ("{0,-8} chromium\{1}.diff ({2})" -f $state, $hash, $skip[$hash])
}

$plan = @()
$hashes = @($hashes | Where-Object { -not $skip.Contains($_) })
[Array]::Reverse($hashes)
$plan += $hashes | ForEach-Object { [pscustomobject]@{ repo = $Src; patch = Join-Path $patches "chromium\$_.diff" } }
$plan += Get-ChildItem (Join-Path $patches 'electron') -File | Sort-Object Name | ForEach-Object { [pscustomobject]@{ repo = Join-Path $Src 'electron'; patch = $_.FullName } }
$plan += Get-ChildItem (Join-Path $patches 'third_party\electron_node') -File | Sort-Object Name | ForEach-Object { [pscustomobject]@{ repo = Join-Path $Src 'third_party\electron_node'; patch = $_.FullName } }
$plan += Get-ChildItem -Path (Join-Path $patches '*') -File -Include *.patch, *.diff | Sort-Object Name | ForEach-Object { [pscustomobject]@{ repo = $Src; patch = $_.FullName } }
$plan += Get-ChildItem $fixes -Recurse -File -Filter *.patch | Sort-Object FullName | ForEach-Object {
  [pscustomobject]@{ repo = Join-Path $Src $_.DirectoryName.Substring($fixes.Length).TrimStart('\'); patch = $_.FullName }
}

$counts = @{ applied = 0; already = 0 }
$index = 0
foreach ($step in $plan) {
  $index++
  $result = Apply-One $step.repo $step.patch
  $counts[$result]++
  $shown = if ($step.patch.StartsWith($fixes)) { 'win7-fixes\electron' + $step.patch.Substring($fixes.Length) } else { $step.patch.Substring($patches.Length + 1) }
  Write-Host ("[{0}/{1}] {2,-8} {3}" -f $index, $plan.Count, $result, $shown)
}
"done: $($counts.applied) applied, $($counts.already) already applied, $($plan.Count) total"
