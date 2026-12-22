[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$SitePath,
    [Parameter(Mandatory)][string]$StateDirectory,
    [Parameter(Mandatory)][uri]$HealthUrl
)

$ErrorActionPreference = 'Stop'
$repo = 'ViweCawe/CablewayTelemetry'
$packageName = 'CablewayTelemetry.Dashboard.zip'
$dashboardDll = 'CablewayTelemetry.Dashboard.dll'
$site = (Get-Item -LiteralPath $SitePath).FullName
$state = [IO.Path]::GetFullPath($StateDirectory)
$sitePrefix = $site.TrimEnd([char[]]@('/', '\')) + [IO.Path]::DirectorySeparatorChar
if ($state.Equals($site, [StringComparison]::OrdinalIgnoreCase) -or
    $state.StartsWith($sitePrefix, [StringComparison]::OrdinalIgnoreCase)) {
    throw 'The deployment state folder must be outside the IIS site.'
}
if ($HealthUrl.Scheme -notin @('http', 'https')) {
    throw 'The dashboard health URL must use HTTP or HTTPS.'
}
foreach ($required in @($dashboardDll, 'web.config')) {
    if (!(Test-Path -LiteralPath (Join-Path $site $required) -PathType Leaf)) {
        throw "The IIS folder must already contain $required."
    }
}

function Copy-DeploymentFile([string]$Source, [string]$Destination) {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Destination))
    for ($attempt = 1; $attempt -le 12; $attempt++) {
        try {
            [IO.File]::Copy($Source, $Destination, $true)
            return
        }
        catch {
            if ($attempt -eq 12) { throw }
            Start-Sleep -Seconds 2
        }
    }
}

function Wait-ForDashboard {
    for ($attempt = 1; $attempt -le 8; $attempt++) {
        try {
            $response = Invoke-WebRequest -Uri $HealthUrl -UseBasicParsing -MaximumRedirection 0 -TimeoutSec 5
            if ([int]$response.StatusCode -eq 200) { return }
        }
        catch {
            if ($attempt -eq 8) { throw }
        }
        Start-Sleep -Seconds 2
    }
    throw "The dashboard did not return HTTP 200 at $HealthUrl."
}

function Set-DashboardOffline {
    $marker = [IO.File]::Open($offlinePath, [IO.FileMode]::CreateNew)
    try {
        $message = [Text.Encoding]::UTF8.GetBytes('Dashboard update in progress.')
        $marker.Write($message, 0, $message.Length)
    }
    finally {
        $marker.Dispose()
    }
}

[void][IO.Directory]::CreateDirectory($state)
$lock = [IO.File]::Open((Join-Path $state 'deploy.lock'), [IO.FileMode]::OpenOrCreate,
    [IO.FileAccess]::Write, [IO.FileShare]::None)
$offlinePath = Join-Path $site 'app_offline.htm'
$versionPath = Join-Path $state 'installed-version.txt'
$work = $null
$keepBackup = $false

try {
    $releases = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/releases?per_page=100" -TimeoutSec 30
    $release = $releases |
        Where-Object { $_.prerelease -and !$_.draft -and $_.tag_name -match '^iis-dashboard-[0-9]+\.[0-9]+$' } |
        Sort-Object { [version]($_.tag_name.Substring('iis-dashboard-'.Length)) } -Descending |
        Select-Object -First 1
    if (!$release) { return }

    $version = [version]($release.tag_name.Substring('iis-dashboard-'.Length))
    if (Test-Path -LiteralPath $versionPath) {
        $installed = [version]((Get-Content -LiteralPath $versionPath -Raw).Trim())
        if ($installed -ge $version) { return }
    }
    if (Test-Path -LiteralPath $offlinePath) {
        throw 'The dashboard is already offline. Check the existing app_offline.htm before deploying.'
    }

    $asset = $release.assets | Where-Object { $_.name -eq $packageName -and $_.state -eq 'uploaded' } |
        Select-Object -First 1
    $download = "https://github.com/$repo/releases/download/$($release.tag_name)/$packageName"
    if (!$asset -or $asset.browser_download_url -ne $download -or $asset.digest -notmatch '^sha256:[a-fA-F0-9]{64}$') {
        throw "Release $($release.tag_name) has no verifiable dashboard package."
    }

    $work = Join-Path $state ([guid]::NewGuid().ToString())
    [void][IO.Directory]::CreateDirectory($work)
    $zip = Join-Path $work $packageName
    $staged = Join-Path $work 'staged'
    $backup = Join-Path $work 'backup'
    Invoke-WebRequest -Uri $download -UseBasicParsing -TimeoutSec 120 -OutFile $zip
    $actual = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash
    if ($actual -ne $asset.digest.Substring('sha256:'.Length)) {
        throw "Dashboard package checksum did not match release $($release.tag_name)."
    }
    Expand-Archive -LiteralPath $zip -DestinationPath $staged
    if (!(Test-Path -LiteralPath (Join-Path $staged $dashboardDll) -PathType Leaf)) {
        throw 'The package does not contain the dashboard executable.'
    }

    $files = @(Get-ChildItem -LiteralPath $staged -Recurse -File -Force)
    foreach ($file in $files) {
        $relative = $file.FullName.Substring($staged.Length + 1)
        if ($file.Name -like 'appsettings*.json' -or $file.Name -in @('web.config', 'app_offline.htm') -or
            $relative -match '^logs[/\\]') {
            throw "The package includes the protected file $relative."
        }
        $existing = Join-Path $site $relative
        if (Test-Path -LiteralPath $existing -PathType Leaf) {
            Copy-DeploymentFile $existing (Join-Path $backup $relative)
        }
        elseif (Test-Path -LiteralPath $existing) {
            throw "An IIS directory conflicts with the release file $relative."
        }
    }

    $touched = [System.Collections.Generic.List[string]]::new()
    Set-DashboardOffline
    $offline = $true
    try {
        foreach ($file in $files) {
            $relative = $file.FullName.Substring($staged.Length + 1)
            $touched.Add($relative)
            Copy-DeploymentFile $file.FullName (Join-Path $site $relative)
        }
        Remove-Item -LiteralPath $offlinePath
        $offline = $false
        Wait-ForDashboard
        $nextVersion = Join-Path $work 'installed-version.txt'
        Set-Content -LiteralPath $nextVersion -Value $version.ToString()
        Move-Item -LiteralPath $nextVersion -Destination $versionPath -Force
        Write-Output "Deployed $($release.tag_name)."
    }
    catch {
        try {
            if (!$offline) { Set-DashboardOffline }
            foreach ($relative in $touched) {
                $previous = Join-Path $backup $relative
                $current = Join-Path $site $relative
                if (Test-Path -LiteralPath $previous -PathType Leaf) {
                    Copy-DeploymentFile $previous $current
                }
                elseif (Test-Path -LiteralPath $current -PathType Leaf) {
                    Remove-Item -LiteralPath $current -Force
                }
            }
            Remove-Item -LiteralPath $offlinePath
            Write-Warning 'Deployment failed. The previous dashboard files were restored.'
        }
        catch {
            $keepBackup = $true
            Write-Warning "Recovery failed. The dashboard backup is in $work. $($_.Exception.Message)"
        }
        throw
    }
}
finally {
    $lock.Dispose()
    if ($work -and !$keepBackup -and (Test-Path -LiteralPath $work)) {
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction Continue
    }
}
