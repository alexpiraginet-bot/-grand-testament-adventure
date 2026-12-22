# Offline x64 build with Windows PowerShell 5.1 and .NET Framework 4.8.
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$Sdk,
    [Parameter(Mandatory=$true)][string]$Install,
    [string]$Icon,
    [ValidatePattern('\A[A-Za-z0-9][A-Za-z0-9_-]{0,39}\z')][string]$PlaytestId
)
$ErrorActionPreference = 'Stop'
$sourceDir = $PSScriptRoot
$Sdk = [IO.Path]::GetFullPath([IO.Path]::Combine($PWD.Path, $Sdk))
$Install = [IO.Path]::GetFullPath([IO.Path]::Combine($PWD.Path, $Install))
$compiler = [IO.Path]::Combine($env:WINDIR, 'Microsoft.NET\Framework64\v4.0.30319\csc.exe')
if (-not [IO.File]::Exists($compiler)) { throw 'Instale o .NET Framework 4.8 x64.' }

# Pin the actual runtime files, even when the SDK has already been unpacked.
$parts = @(
    @('lib\net462\Microsoft.Web.WebView2.Core.dll', 'Microsoft.Web.WebView2.Core.dll', '642c61c8058209cc33bb79eac3fd112eafb7c1fc65145ab5e359cdc89236a08c'),
    @('lib\net462\Microsoft.Web.WebView2.WinForms.dll', 'Microsoft.Web.WebView2.WinForms.dll', 'f27dcef62182f02049c47a2560ac800a3eb6b9fae2ce95fc074c596251b960db'),
    @('runtimes\win-x64\native\WebView2Loader.dll', 'WebView2Loader.dll', 'a8a6cd8d6df1f913671bcd96b6298b6f53fd066a84ae891e4d865bc1b8e8e9e4'),
    @('LICENSE.txt', 'WebView2-LICENSE.txt', '0af8f1b807512aae39c2ac1aa4d0cae65cabecb6fd554b8439a5162a0d6eca55'),
    @('NOTICE.txt', 'WebView2-NOTICE.txt', '106423785c5b7eba0a8e61d1837f2132e9c828e20ad530f565d981c1df60dd90')
)
foreach ($part in $parts) {
    $sha = [Security.Cryptography.SHA256]::Create()
    $file = [IO.File]::OpenRead([IO.Path]::Combine($Sdk, $part[0]))
    try { $actual = [BitConverter]::ToString($sha.ComputeHash($file)).Replace('-', '') }
    finally { $file.Dispose(); $sha.Dispose() }
    if ($actual -ne $part[2]) { throw "Verifique o SDK WebView2 1.0.3124.44 ($($part[0]))."}
}
$null = [IO.Directory]::CreateDirectory($Install)
$stage = [IO.Path]::Combine($Install, [Guid]::NewGuid().ToString('N') + '.exe')
$target = [IO.Path]::Combine($Install, 'Cafarnaum.exe')
$compileArgs = @(
    '/nologo', '/target:winexe', '/platform:x64', '/unsafe', '/optimize+', '/codepage:65001',
    '/langversion:5', '/warn:4', '/noconfig', '/reference:System.dll', '/reference:System.Core.dll',
    '/reference:System.Windows.Forms.dll', '/reference:System.Drawing.dll',
    ('/reference:' + [IO.Path]::Combine($Sdk, $parts[0][0])),
    ('/reference:' + [IO.Path]::Combine($Sdk, $parts[1][0])),
    ('/out:' + $stage)
)
if ($Icon) { $compileArgs += '/win32icon:' + [IO.Path]::GetFullPath([IO.Path]::Combine($PWD.Path, $Icon)) }
$compileArgs += [IO.Path]::Combine($sourceDir, 'Cafarnaum.cs')
$compileArgs += [IO.Path]::Combine($sourceDir, 'LocalFrames.cs')
$profileSource = $stage + '.cs'
try {
    if ($PlaytestId) {
        $definition = 'namespace Cafarnaum { internal static class Playtest { internal const string Id = "' + $PlaytestId + '"; } }'
        [IO.File]::WriteAllText($profileSource, $definition, [Text.Encoding]::ASCII)
        $compileArgs += '/define:PLAYTEST'
        $compileArgs += $profileSource
    }
    & $compiler @compileArgs
    if ($LASTEXITCODE -ne 0 -or -not [IO.File]::Exists($stage)) { throw 'Falha na compilacao de Cafarnaum.' }
    foreach ($part in $parts) {
        [IO.File]::Copy([IO.Path]::Combine($Sdk, $part[0]), [IO.Path]::Combine($Install, $part[1]), $true)
    }
    [IO.File]::Copy($stage, $target, $true)
} finally {
    if ([IO.File]::Exists($stage)) { [IO.File]::Delete($stage) }
    if ([IO.File]::Exists($profileSource)) { [IO.File]::Delete($profileSource) }
}
$target
