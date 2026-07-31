$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$required = @(
    "project.yml",
    "Config/Stoica.entitlements",
    "Config/Extensions.entitlements",
    "Config/Widget.entitlements",
    "Config/FamilyControls-Distribution.md",
    "Sources/StoicaCore/Models.swift",
    "Sources/StoicaApp/StoicaApp.swift",
    "Sources/Extensions/DeviceActivityMonitor/DeviceActivityMonitorExtension.swift",
    "Sources/Extensions/DeviceActivityReport/DeviceActivityReportExtension.swift",
    "Sources/Extensions/ShieldConfiguration/ShieldConfigurationExtension.swift",
    "Sources/Extensions/ShieldAction/ShieldActionExtension.swift",
    "Sources/Extensions/Widgets/StoicaWidgets.swift",
    "Tests/StoicaCoreTests/GateEngineTests.swift"
)
$missing = $required | Where-Object { -not (Test-Path -LiteralPath (Join-Path $root $_)) }
if ($missing.Count -gt 0) {
    throw "Required project files are missing: $($missing -join ', ')"
}

$swiftFiles = Get-ChildItem -LiteralPath (Join-Path $root "Sources") -Recurse -Filter "*.swift"
foreach ($file in $swiftFiles) {
    $text = Get-Content -LiteralPath $file.FullName -Raw
    if ($text.Contains("TODO") -or $text.Contains("fatalError(")) {
        throw "Unfinished implementation marker found in $($file.FullName)"
    }
}

$entitlements = Get-Content -LiteralPath (Join-Path $root "Config/Stoica.entitlements") -Raw
if (-not $entitlements.Contains("group.com.aegis.stoica") -or
    -not $entitlements.Contains("com.apple.developer.family-controls")) {
    throw "Required App Group or Family Controls entitlement is missing."
}

$screenTimeBundleIDs = @(
    "com.aegis.stoica",
    "com.aegis.stoica.device-activity-monitor",
    "com.aegis.stoica.device-activity-report",
    "com.aegis.stoica.shield-configuration",
    "com.aegis.stoica.shield-action"
)
$project = Get-Content -LiteralPath (Join-Path $root "project.yml") -Raw
$distributionGuide = Get-Content -LiteralPath (Join-Path $root "Config/FamilyControls-Distribution.md") -Raw
foreach ($bundleID in $screenTimeBundleIDs) {
    if (-not $project.Contains("PRODUCT_BUNDLE_IDENTIFIER: $bundleID") -or
        -not $distributionGuide.Contains($bundleID)) {
        throw "Family Controls target is not configured/documented: $bundleID"
    }
}

Write-Output "Project structure validation passed ($($swiftFiles.Count) Swift source files)."
