# PowerShell script to test the SIP proxy

Write-Host "Starting SIP Proxy Test..." -ForegroundColor Green

# Start the proxy in background
Write-Host "Starting proxy server..." -ForegroundColor Yellow
$proxy = Start-Process -FilePath ".\sipproxy.exe" -ArgumentList "-listen", "127.0.0.1:5060", "-log-level", "debug" -PassThru -WindowStyle Normal

Start-Sleep -Seconds 2

# Check if proxy is running
if ($proxy.HasExited) {
    Write-Host "ERROR: Proxy failed to start!" -ForegroundColor Red
    exit 1
}

Write-Host "Proxy started with PID: $($proxy.Id)" -ForegroundColor Green

# Test health endpoint
Write-Host "Testing health endpoint..." -ForegroundColor Yellow
try {
    $response = Invoke-WebRequest -Uri "http://localhost:8080/health" -Method GET
    if ($response.Content -eq "Alive") {
        Write-Host "Health check passed: $($response.Content)" -ForegroundColor Green
    } else {
        Write-Host "Health check unexpected response: $($response.Content)" -ForegroundColor Red
    }
} catch {
    Write-Host "ERROR: Health check failed: $_" -ForegroundColor Red
}

# Test status endpoint
Write-Host "Testing status endpoint..." -ForegroundColor Yellow
try {
    $response = Invoke-WebRequest -Uri "http://localhost:8080/status" -Method GET
    $status = $response.Content | ConvertFrom-Json
    Write-Host "Status response: " -ForegroundColor Green
    Write-Host "  - Status: $($status.status)"
    Write-Host "  - Registered users: $($status.registered_users)"
} catch {
    Write-Host "ERROR: Status check failed: $_" -ForegroundColor Red
}

# Test registry endpoint
Write-Host "Testing registry endpoint..." -ForegroundColor Yellow
try {
    $response = Invoke-WebRequest -Uri "http://localhost:8080/registry" -Method GET
    $registry = $response.Content | ConvertFrom-Json
    Write-Host "Registry response: " -ForegroundColor Green
    Write-Host "  - User count: $($registry.count)"
} catch {
    Write-Host "ERROR: Registry check failed: $_" -ForegroundColor Red
}

Write-Host "`nProxy is running successfully!" -ForegroundColor Green
Write-Host "Press any key to stop the proxy..." -ForegroundColor Yellow
$null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")

# Stop the proxy
Stop-Process -Id $proxy.Id -Force
Write-Host "Proxy stopped." -ForegroundColor Yellow