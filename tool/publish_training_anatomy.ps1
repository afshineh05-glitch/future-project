$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$batchRoot = Join-Path $projectRoot 'anatomy_batches'
$productionRoot = Join-Path $projectRoot 'assets/exercises/anatomy/male'
$catalogPath = Join-Path $projectRoot 'assets/data/exercise_library/movekit_complete_catalog.json'
$excludedCanonicalNames = @(
  # The Edge cache contains two copies of this card. Keep it out of the
  # production publish set until a separately reviewed source is available.
  'mu_ex_stair_climber.png'
)

$acceptedByName = @{}
Get-ChildItem -LiteralPath $batchRoot -Recurse -File -Filter 'mu_ex_*.png' |
  Where-Object {
    $_.FullName -notmatch '[\\/]rejected[\\/]' -and
    $_.Name -notin $excludedCanonicalNames
  } |
  Sort-Object FullName |
  ForEach-Object { $acceptedByName[$_.Name] = $_.FullName }

New-Item -ItemType Directory -Path $productionRoot -Force | Out-Null
foreach ($name in $acceptedByName.Keys) {
  $destination = Join-Path $productionRoot $name
  Copy-Item -LiteralPath $acceptedByName[$name] -Destination $destination -Force
}

$catalog = Get-Content -LiteralPath $catalogPath -Raw | ConvertFrom-Json
$published = 0
foreach ($exercise in $catalog.exercises) {
  # Remove every legacy My Training anatomy mapping first. Only canonical
  # production artwork is republished below.
  $exercise.male_anatomy_asset = $null
  $exercise.male_anatomy_status = 'pending_generation'

  $canonicalPath = "assets/exercises/anatomy/male/$($exercise.canonical_id).png"
  $diskPath = Join-Path $projectRoot ($canonicalPath -replace '/', [IO.Path]::DirectorySeparatorChar)
  if (Test-Path -LiteralPath $diskPath -PathType Leaf) {
    $exercise.male_anatomy_asset = $canonicalPath
    $exercise.male_anatomy_status = 'approved'
    $published++
  }
}

$catalog | ConvertTo-Json -Depth 30 |
  Set-Content -LiteralPath $catalogPath -Encoding utf8

"Published $published canonical My Training anatomy assets from the 412-item catalog."
