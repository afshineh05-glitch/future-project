$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$toolBin = 'C:\Program Files\Microsoft Visual Studio\18\Community\VC\Tools\MSVC\14.52.36520\bin\Hostx64\x64'
$env:PATH = "$toolBin;$env:PATH"
$env:VCToolsVersion = '14.52.36520'

Set-Location $project
flutter run -d windows --no-pub
