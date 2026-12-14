param([string]$Install='.')
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath([IO.Path]::Combine($PWD.Path,$Install))
$target=Join-Path $root 'Cafarnaum.exe'
if(![IO.File]::Exists($target) -or ![IO.File]::Exists((Join-Path $root 'jogo\dist\index.html'))){throw 'Jogo ainda nao instalado'}
$shell=New-Object -ComObject WScript.Shell
foreach($type in @('DesktopDirectory','Programs')){
  $folder=[Environment]::GetFolderPath($type)
  if ([String]::IsNullOrWhiteSpace($folder)) {throw 'Pasta de atalhos indisponivel'}
  $file=Join-Path $folder 'Grand Testament - Cafarnaum Ultra.lnk'
  $link=$shell.CreateShortcut($file)
  if([IO.File]::Exists($file) -and ($link.TargetPath -ne $target -or $link.Arguments -ne '')){throw 'Ja existe outro atalho com esse nome'}
  $link.TargetPath=$target
  $link.WorkingDirectory=$root
  $link.IconLocation=$target+',0'
  $link.Description='Grand Testament Adventure - Cafarnaum | Ultra'
  $link.WindowStyle=1
  $link.Save()
  $check=$shell.CreateShortcut($file)
  if($check.TargetPath -ne $target -or $check.Arguments -ne '' -or $check.WorkingDirectory.TrimEnd('\') -ne $root.TrimEnd('\')){throw 'Falha ao conferir atalho'}
  Write-Output ("OK {0} - {1} ({2} bytes)" -f $type,[IO.Path]::GetFileName($file),(Get-Item -LiteralPath $file).Length)
}
