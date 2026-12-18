param(
    [string]$SupabaseUrl = "https://rrvilnqmgqatbmarxlcq.supabase.co",
    [string]$SupabaseAnonKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InJydmlsbnFtZ3FhdGJtYXJ4bGNxIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTc1MDc3MzcsImV4cCI6MjExMzA4MzczN30.svh4yxXDMw3Ef0NZBm0CJClLk9idQYfG3oaZ-MpqsPY"
)

$ErrorActionPreference = "Stop"

$flutterCmd = Get-Command flutter -ErrorAction SilentlyContinue
$flutterBin = if ($flutterCmd) { $flutterCmd.Source } elseif (Test-Path "$env:USERPROFILE\flutter\bin\flutter.bat") { "$env:USERPROFILE\flutter\bin\flutter.bat" } else { $null }

if (-not $flutterBin) {
    Write-Error "Flutter SDK غير مثبت أو غير مضاف إلى PATH. ثبّت Flutter ثم أعد المحاولة."
    exit 1
}

& $flutterBin pub get
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

& $flutterBin build apk --release `
    --dart-define="SUPABASE_URL=$SupabaseUrl" `
    --dart-define="SUPABASE_ANON_KEY=$SupabaseAnonKey"

if ($LASTEXITCODE -eq 0) {
    Write-Host "`nتم بناء ملف APK بنجاح:" -ForegroundColor Green
    Write-Host "build\app\outputs\flutter-apk\app-release.apk" -ForegroundColor Cyan
}
