Write-Host "=====================================" -ForegroundColor Cyan
Write-Host "mozjpeg Android Build Tool" -ForegroundColor Cyan
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host ""

Write-Host "Checking Docker..." -ForegroundColor Yellow
try {
    $dockerVersion = docker --version
    Write-Host "OK: $dockerVersion" -ForegroundColor Green
} catch {
    Write-Host "ERROR: Docker not running. Please start Docker Desktop" -ForegroundColor Red
    exit 1
}

Write-Host ""
Write-Host "Cleaning old files..." -ForegroundColor Yellow
if (Test-Path "output") {
    Remove-Item -Recurse -Force output
}
New-Item -ItemType Directory -Force -Path output | Out-Null

Write-Host ""
Write-Host "Building Docker image (5-10 minutes for first time)..." -ForegroundColor Yellow
docker-compose build

if ($LASTEXITCODE -ne 0) {
    Write-Host "ERROR: Image build failed" -ForegroundColor Red
    exit 1
}

Write-Host ""
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host "Starting mozjpeg build" -ForegroundColor Cyan
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host ""

$startTime = Get-Date
docker-compose up

if ($LASTEXITCODE -ne 0) {
    Write-Host ""
    Write-Host "ERROR: Build failed" -ForegroundColor Red
    docker-compose down
    exit 1
}

$endTime = Get-Date
$duration = $endTime - $startTime

Write-Host ""
Write-Host "=====================================" -ForegroundColor Green
Write-Host "Build Success!" -ForegroundColor Green
Write-Host "=====================================" -ForegroundColor Green
Write-Host ""
Write-Host "Time: $($duration.ToString('mm\:ss'))" -ForegroundColor Cyan
Write-Host "Output: $(Get-Location)\output" -ForegroundColor Cyan
Write-Host ""

if (Test-Path "output\lib") {
    Write-Host "Build artifacts:" -ForegroundColor Yellow
    Get-ChildItem -Path "output\lib" -Recurse -Filter "*.so" | ForEach-Object {
        $size = [math]::Round($_.Length / 1KB, 2)
        Write-Host "  $($_.Name) - $size KB" -ForegroundColor White
    }
}

Write-Host ""
Write-Host "Done!" -ForegroundColor Green

docker-compose down