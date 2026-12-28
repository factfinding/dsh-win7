# Writes this machine's rebuilt artifact hashes into deepseek-harness's primary-runtime lock.json:
#   - out\node-v<ver>-win-x64.zip                                -> targets.win-x64.nodeSha256
#   - out\win7-python-wheels\<wheel> (win7Shim-marked entries)  -> matching wheels[].sha256
# Builds are not byte-reproducible across machines/toolchains, so these values never join the
# customization series that gets rebased onto a new upstream branch; rebuild and rerun this instead.
# Usage: powershell -File scripts\update-local-hashes.ps1 [-WhatIf]
[CmdletBinding(SupportsShouldProcess)]
param()
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$lockPath = Join-Path $root 'deepseek-harness\scripts\primary-runtime\lock.json'
$raw = Get-Content -Raw -LiteralPath $lockPath
$lock = $raw | ConvertFrom-Json
$changed = 0

function Get-ArtifactHash([string] $file) {
  if (-not (Test-Path -LiteralPath $file)) { throw "missing artifact $file; build it first" }
  # Not Get-FileHash: under -WhatIf, Windows PowerShell 5.1's version returns nothing.
  $stream = [IO.File]::OpenRead($file)
  $sha256 = [Security.Cryptography.SHA256]::Create()
  try { return [BitConverter]::ToString($sha256.ComputeHash($stream)).Replace('-', '').ToLower() }
  finally { $sha256.Dispose(); $stream.Dispose() }
}

# nodeSha256: one occurrence in lock.json.
$nodeZip = Join-Path $root "out\node-v$($lock.nodeVersion)-win-x64.zip"
$nodeHash = Get-ArtifactHash $nodeZip
$oldNode = $lock.targets.'win-x64'.nodeSha256
if ($nodeHash -eq $oldNode) {
  Write-Host "unchanged $([IO.Path]::GetFileName($nodeZip))"
} else {
  Write-Host "nodeSha256: $oldNode -> $nodeHash"
  if (-not $raw.Contains($oldNode)) { throw "old nodeSha256 not found verbatim in lock.json" }
  $raw = $raw.Replace($oldNode, $nodeHash)
  $changed++
}

# win7Shim wheels: one occurrence each.
foreach ($wheel in $lock.targets.'win-x64'.wheels) {
  if (-not $wheel.win7Shim) { continue }
  $name = [uri]::UnescapeDataString(($wheel.url -split '/')[-1])
  $file = Join-Path (Join-Path $root 'out\win7-python-wheels') $name
  $hash = Get-ArtifactHash $file
  if ($hash -eq $wheel.sha256) {
    Write-Host "unchanged $name"
    continue
  }
  Write-Host "$name`: $($wheel.sha256) -> $hash"
  if (-not $raw.Contains($wheel.sha256)) { throw "old hash for $name not found verbatim in lock.json" }
  $raw = $raw.Replace($wheel.sha256, $hash)
  $changed++
}

if ($changed -gt 0 -and -not $WhatIfPreference) {
  $null = $raw | ConvertFrom-Json  # validity check before writing
  [IO.File]::WriteAllText($lockPath, $raw, [Text.UTF8Encoding]::new($false))
}
Write-Host "$changed hash value(s) updated."
