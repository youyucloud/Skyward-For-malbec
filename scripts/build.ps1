param(
    [string]$SourceImage,
    [string]$StockRecovery,
    [string]$Out,
    [switch]$SkipHashCheck
)

$ErrorActionPreference = "Stop"

$repo = Split-Path -Parent $PSScriptRoot
$workspace = Split-Path -Parent $repo

# The version this build reports and the name of its artifact both come from
# VERSION, so an image cannot name itself something other than what it holds.
$version = (Get-Content -LiteralPath (Join-Path $repo "VERSION") -Raw).Trim()
$imageName = "skyward-malbec-$version.img"

if (-not $SourceImage) {
    $SourceImage = Join-Path $workspace "Skyward_yupei For TB376\skyward-v0.5.1-yupei.r1-yupei-OS4.0.12.0.XPZCNXM.img"
}
if (-not $StockRecovery) {
    $StockRecovery = Join-Path $workspace "images\recovery.img"
}
if (-not $Out) {
    $Out = Join-Path $repo "artifacts\$imageName"
}

$SourceImage = (Resolve-Path -LiteralPath $SourceImage).Path
$StockRecovery = (Resolve-Path -LiteralPath $StockRecovery).Path
$Out = [IO.Path]::GetFullPath($Out)

$build = Join-Path $repo "build"
New-Item -ItemType Directory -Force -Path $build | Out-Null
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Out) | Out-Null

function Get-Sha256([string]$Path) {
    (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

$srcSha = Get-Sha256 $SourceImage
$stockSha = Get-Sha256 $StockRecovery
$knownSource = "6811d3ccc348b952454ae2ea43aade2ff66c0fc80651c0e6b432936d0872ee4b"
$knownStock = "8f62b2fe78b5187fa42fa14ed750beab26f9fb7da7aa0fc3df31c2ee6049d152"

if (-not $SkipHashCheck) {
    if ($srcSha -ne $knownSource) {
        throw "source image SHA256 is $srcSha, expected $knownSource. Use -SkipHashCheck only for a deliberate different base."
    }
    if ($stockSha -ne $knownStock) {
        throw "stock recovery SHA256 is $stockSha, expected $knownStock. Use -SkipHashCheck only for a deliberate different base."
    }
}

Write-Host "source $SourceImage"
Write-Host "       $srcSha"
Write-Host "stock  $StockRecovery"
Write-Host "       $stockSha"

$tool = Join-Path $repo "tools\bin\skyward-pack-mini.exe"
if (-not (Test-Path -LiteralPath $tool)) {
    $tool = Join-Path $repo "tools\target\release\skyward-pack-mini.exe"
    if (-not (Test-Path -LiteralPath $tool)) {
        Write-Host "building skyward-pack-mini from tools ..."
        Push-Location (Join-Path $repo "tools")
        try {
            cargo build --release
            if ($LASTEXITCODE -ne 0) { throw "cargo build failed with $LASTEXITCODE" }
        } finally {
            Pop-Location
        }
        $tool = Join-Path $repo "tools\target\release\skyward-pack-mini.exe"
    }
}
if (-not (Test-Path -LiteralPath $tool)) { throw "packer not found: $tool" }

$recovery = Join-Path $build "skyward-recovery"
$sysinit = Join-Path $build "system-init"

& $tool extract --image $SourceImage --path "system/bin/recovery" --out $recovery
if ($LASTEXITCODE -ne 0) { throw "extract system/bin/recovery failed" }

# Skyward's release feed and its own version are constants in the binary, so
# they are rewritten here: the feed to this fork's releases, the version to
# the one in VERSION. Upstream's bytes are checked first by the patcher.
$python = Get-Command python -ErrorAction SilentlyContinue
if (-not $python) { throw "python is needed to point Skyward's update feed at this fork" }
& $python.Source (Join-Path $repo "scripts\patch-skyward.py") --binary $recovery --version $version
if ($LASTEXITCODE -ne 0) { throw "patching the recovery binary failed" }

& $tool extract --image $SourceImage --path "skyward/system-init" --out $sysinit
if ($LASTEXITCODE -ne 0) { throw "extract skyward/system-init failed" }

& $tool recovery --stock $StockRecovery --binary $recovery --system-init $sysinit --config (Join-Path $repo "devices\malbec.toml") --font (Join-Path $repo "resources\fonts\MiSansVF.ttf") --mono (Join-Path $repo "resources\fonts\KirkMono-Regular.ttf") --mono-license (Join-Path $repo "resources\fonts\KirkMono-OFL.txt") --overlay (Join-Path $repo "overlay") --out $Out
if ($LASTEXITCODE -ne 0) { throw "skyward-pack-mini recovery failed" }

$size = (Get-Item -LiteralPath $Out).Length
if ($size -ne 104857600) { throw "output size $size is not the 100 MiB recovery partition" }

$fs = [IO.File]::OpenRead($Out)
try {
    [void]$fs.Seek(-64, [IO.SeekOrigin]::End)
    $tail = New-Object byte[] 64
    [void]$fs.Read($tail, 0, 64)
} finally {
    $fs.Dispose()
}
if ([Text.Encoding]::ASCII.GetString($tail, 0, 4) -ne "AVBf") {
    throw "output does not end in an AVB footer"
}

$entries = & $tool list --image $Out
foreach ($name in @("system/bin/recovery", "system/bin/skyward", "skyward/system-init", "skyward/device.toml")) {
    if (-not ($entries -match [regex]::Escape($name))) {
        throw "output ramdisk lacks $name"
    }
}

$outSha = Get-Sha256 $Out
$sums = Join-Path (Split-Path -Parent $Out) "SHA256SUMS.txt"
Set-Content -LiteralPath $sums -Value ("{0}  {1}" -f $outSha, $imageName) -Encoding ascii

Write-Host ""
Write-Host "built  $Out"
Write-Host "size   $size"
Write-Host "sha256 $outSha"
