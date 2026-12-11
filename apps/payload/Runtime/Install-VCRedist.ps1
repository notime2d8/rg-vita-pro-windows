# Installs Microsoft's Visual C++ 2015-2022 Redistributable (ARM64, x64, x86) silently.
# Each installer must carry a valid Microsoft signature or it is not run.
param([string]$Dir = $PSScriptRoot)
$ErrorActionPreference = 'Stop'
foreach ($a in 'arm64','x64','x86') {
  $f = Join-Path $Dir "vc_redist.$a.exe"
  $sig = Get-AuthenticodeSignature $f
  if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation') { throw "${f}: signature $($sig.Status) $($sig.SignerCertificate.Subject)" }
  $p = Start-Process $f -ArgumentList '/install','/quiet','/norestart' -Wait -PassThru
  "${a}: version $((Get-Item $f).VersionInfo.FileVersion), exit $($p.ExitCode)"   # 0 ok, 3010 ok (restart wanted), 1638 newer already installed
}
