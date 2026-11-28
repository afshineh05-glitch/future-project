$ErrorActionPreference = 'Stop'

$protocol = 'io.muscleup.app'
$executable = Join-Path $PSScriptRoot '..\build\windows\x64\runner\Debug\MuscleUp.exe'
$executable = [System.IO.Path]::GetFullPath($executable)
$protocolRoot = "HKCU:\Software\Classes\$protocol"

New-Item -Path $protocolRoot -Force | Out-Null
Set-Item -Path $protocolRoot -Value 'URL:MuscleUp Password Recovery'
New-ItemProperty -Path $protocolRoot -Name 'URL Protocol' -Value '' -PropertyType String -Force | Out-Null

$commandKey = Join-Path $protocolRoot 'shell\open\command'
New-Item -Path $commandKey -Force | Out-Null
Set-Item -Path $commandKey -Value ('"{0}" "%1"' -f $executable)
