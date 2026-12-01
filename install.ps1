<#
.SYNOPSIS
    Installs the ham-radio-tools projects from their latest GitHub releases.

.DESCRIPTION
    One-liner (PowerShell 5.1 or 7):
        irm https://github.com/Londopy/ham-radio-tools/releases/latest/download/install.ps1 | iex

    With options, run it as a script block:
        & ([scriptblock]::Create((irm https://github.com/Londopy/ham-radio-tools/releases/latest/download/install.ps1))) -Only ofm,hamzip

    What it does:
      - finds the latest release of each tool
      - verifies every download against that release's SHA256SUMS.txt and
        refuses on a mismatch
      - ofm, netcast, hamzip, undervoice: runs the project's own install.ps1
        (per-user, no admin prompt)
      - b2trace: puts the exe in %LOCALAPPDATA%\Programs\b2trace and on your PATH
      - gossipmesh, wsprpool, sitemon: installs the wheel with pipx

    Run it again to update everything.

.PARAMETER Only
    Install only these tools, for example -Only ofm,hamzip.
.PARAMETER Skip
    Leave these tools out.
.PARAMETER List
    Print the tools this script knows and stop.
.PARAMETER DryRun
    Show what would be downloaded, then stop.
.PARAMETER Yes
    Don't ask before installing.
#>
# Write-Host is right for an interactive installer; the parameters are read
# inside Install-HamRadioTools, which the analyzer can't see
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '')]
param(
    [string[]]$Only,
    [string[]]$Skip,
    [switch]$List,
    [switch]$DryRun,
    [switch]$Yes
)

# no `exit` anywhere: under `irm | iex` it would close the user's window

$ScriptVersion = '0.1.0'

# {tag} is the release tag (v0.2.0), {version} the tag without the v.
# install.sh has the same table; tests/tool-table.Tests.ps1 keeps them in step.
$Tools = @(
    @{ Name = 'ofm'; Repo = 'Londopy/ofm'; Kind = 'project-script'; Command = 'ofm' }
    @{ Name = 'netcast'; Repo = 'Londopy/netcast'; Kind = 'project-script'; Command = 'netcast' }
    @{ Name = 'hamzip'; Repo = 'Londopy/hamzip'; Kind = 'project-script'; Command = 'hamzip' }
    @{ Name = 'undervoice'; Repo = 'Londopy/undervoice'; Kind = 'project-script'; Command = 'undervoice' }
    @{
        Name = 'b2trace'; Repo = 'Londopy/b2trace'; Kind = 'zip'; Command = 'b2trace'
        Assets = @{
            x64 = 'b2trace-{tag}-windows-amd64.zip'
            arm64 = 'b2trace-{tag}-windows-arm64.zip'
        }
    }
    @{
        Name = 'gossipmesh'; Repo = 'Londopy/gossipmesh'; Kind = 'wheel'; Command = 'gossipmesh'
        Assets = @{ any = 'gossipmesh-{version}-py3-none-any.whl' }
    }
    @{
        Name = 'wsprpool'; Repo = 'Londopy/wsprpool'; Kind = 'wheel'; Command = 'wsprpool'
        Assets = @{ any = 'wsprpool-{version}-py3-none-any.whl' }
    }
    @{
        Name = 'sitemon'; Repo = 'Londopy/sitemon'; Kind = 'wheel'; Command = 'sitemon'
        Assets = @{ any = 'sitemon-{version}-py3-none-any.whl' }
    }
)

function Get-NativeArch {
    # the registry has the real CPU even when this PowerShell is emulated
    # (x64 PowerShell on an arm64 PC reports AMD64 in its own environment)
    $key = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment'
    $arch = $null
    try { $arch = (Get-ItemProperty -Path $key -Name PROCESSOR_ARCHITECTURE -ErrorAction Stop).PROCESSOR_ARCHITECTURE } catch { $arch = $null }
    if (-not $arch) { $arch = $env:PROCESSOR_ARCHITEW6432 }
    if (-not $arch) { $arch = $env:PROCESSOR_ARCHITECTURE }
    switch ($arch) {
        'ARM64' { return 'arm64' }
        'x86' { return 'x86' }
        default { return 'x64' }
    }
}

function ConvertFrom-ChecksumText {
    param([string]$Text)
    $sums = @{}
    foreach ($line in ($Text -split "`r?`n")) {
        $parts = $line.Trim() -split '\s+', 2
        if ($parts.Count -eq 2) { $sums[$parts[1].TrimStart('*')] = $parts[0].ToLowerInvariant() }
    }
    return $sums
}

function Select-Tool {
    param($Tools, [string[]]$Only, [string[]]$Skip)
    $names = @($Tools | ForEach-Object { $_.Name })
    foreach ($name in @($Only) + @($Skip)) {
        if ($name -and $names -notcontains $name) {
            throw "Unknown tool '$name'. Valid names: $($names -join ', ')"
        }
    }
    $Tools | Where-Object {
        (-not $Only -or $Only -contains $_.Name) -and ($Skip -notcontains $_.Name)
    }
}

# the file to download for this CPU; $null when the tool has no build for it
function Resolve-Asset {
    param($Tool, [string]$Arch, [string]$Tag)
    $pattern = $Tool.Assets[$Arch]
    if (-not $pattern) { $pattern = $Tool.Assets['any'] }
    if (-not $pattern) { return $null }
    $pattern.Replace('{tag}', $Tag).Replace('{version}', $Tag.TrimStart('v'))
}

function Assert-Checksum {
    param([string]$Path, [string]$Name, $Sums)
    if (-not $Sums.ContainsKey($Name)) { throw "SHA256SUMS.txt has no entry for $Name; not installing it." }
    $actual = (Get-FileHash -Path $Path -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actual -ne $Sums[$Name]) {
        throw "SHA-256 mismatch for $Name (expected $($Sums[$Name]), got $actual). Nothing was installed."
    }
}

# a tool this PC can't take is only an error when the user asked for it by name
function Get-SkipOrFail {
    param([bool]$Named)
    if ($Named) { return 'failed' }
    return 'skipped'
}

function Install-HamRadioTools {
    throw 'not implemented'
}

if ($MyInvocation.InvocationName -ne '.') { Install-HamRadioTools }
