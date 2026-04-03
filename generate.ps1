$ErrorActionPreference = "Stop"

$DIST_DIR = "./dist"
$WORK_DIR = "./work"

$originalDir = Get-Location
$LATEST_RELEASE = "unknown"

$SKIP_SETUP = $false
if ($args[0] -eq "--skip-setup") {
  $SKIP_SETUP = $true
}

if (-not $SKIP_SETUP) {
  Write-Host "Getting version manifest"
  $MANIFEST = Invoke-RestMethod "https://piston-meta.mojang.com/mc/game/version_manifest_v2.json"
  $LATEST_RELEASE = $MANIFEST.latest.release
  Write-Host "Latest release is $LATEST_RELEASE"

  $PACKAGE_URL = ($MANIFEST.versions | Where-Object { $_.id -eq $LATEST_RELEASE }).url

  Write-Host "Getting package metadata"
  $PACKAGE = Invoke-RestMethod $PACKAGE_URL
  $CLIENT_URL = $PACKAGE.downloads.client.url

  New-Item -ItemType Directory -Force -Path "$WORK_DIR/jar" | Out-Null
  Write-Host "Downloading client .jar"
  Invoke-WebRequest $CLIENT_URL -OutFile "$WORK_DIR/minecraft-client.jar"

  Write-Host "Extracting assets"
  New-Item -ItemType Directory -Force -Path "$WORK_DIR/extracted" | Out-Null
  py -c @"
import zipfile
with zipfile.ZipFile('$WORK_DIR/minecraft-client.jar') as z:
    assets = [f for f in z.namelist() if f.startswith('assets/')]
    z.extractall('$WORK_DIR/extracted', members=assets)
"@

  Write-Host "Clone renderchest"
  git clone --depth=1 https://github.com/aternosorg/renderchest.git "$WORK_DIR/renderchest"
  Set-Location "$WORK_DIR/renderchest"
  composer install --no-dev --no-interaction --prefer-dist
  Set-Location $originalDir
}

$ASSETS_PATH = "$WORK_DIR/extracted/assets"

Write-Host "Run renderchest"
New-Item -ItemType Directory -Force -Path "$WORK_DIR/output" | Out-Null
php "$WORK_DIR/renderchest/renderchest" `
  --assets $ASSETS_PATH `
  --output "$WORK_DIR/output" `
  --namespace minecraft `
  --size 64 `
  --prefix mci- `
  --format webp

Write-Host "Move to dist"
Remove-Item -Recurse -Force $DIST_DIR -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $DIST_DIR | Out-Null

$indexContent = Get-Content "$originalDir/index.html" -Raw
$indexContent = $indexContent -replace '\$META_MC_VERSION', $LATEST_RELEASE
$indexContent = $indexContent -replace '\$META_TIME_BUILT', (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
Set-Content "$WORK_DIR/output/index.html" $indexContent

Move-Item "$WORK_DIR/output/*" $DIST_DIR

Write-Host "OK output $DIST_DIR"
