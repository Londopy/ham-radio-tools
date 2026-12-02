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
# inside Install-HamRadioToolset, which the analyzer can't see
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
    $actual = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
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

function Get-CommandPath {
    param([string]$Name)
    $cmd = Get-Command -Name $Name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { return $cmd.Path }
    return $null
}

function Test-ScoopManaged {
    param([string]$Command)
    $path = Get-CommandPath -Name $Command
    return [bool]($path -and $path -like '*\scoop\shims\*')
}

$TagCache = @{}

# reads the tag from the releases/latest redirect, which doesn't count against
# the GitHub API's 60 requests an hour
function Get-LatestTag {
    param([string]$Repo)
    if ($TagCache.ContainsKey($Repo)) { return $TagCache[$Repo] }
    $request = [System.Net.WebRequest]::Create("https://github.com/$Repo/releases/latest")
    $request.Method = 'HEAD'
    $request.AllowAutoRedirect = $false
    $request.Timeout = 60000
    $request.UserAgent = 'ham-radio-tools-installer'
    $response = $request.GetResponse()
    try { $location = $response.Headers['Location'] } finally { $response.Close() }
    if ($location -notmatch '/releases/tag/([A-Za-z0-9._-]+)$') { throw "$Repo has no published release." }
    $TagCache[$Repo] = $Matches[1]
    return $Matches[1]
}

function Get-ChecksumTable {
    param([string]$Repo, [string]$Tag)
    $url = "https://github.com/$Repo/releases/download/$Tag/SHA256SUMS.txt"
    try {
        $text = (Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 60).Content
    } catch {
        throw "Could not get SHA256SUMS.txt for $Repo $Tag, so nothing from it can be verified: $($_.Exception.Message)"
    }
    if ($text -is [byte[]]) { $text = [System.Text.Encoding]::UTF8.GetString($text) }
    return ConvertFrom-ChecksumText -Text $text
}

function Save-Verified {
    param([string]$Repo, [string]$Tag, [string]$Name, $Sums, [string]$Dir)
    $path = Join-Path $Dir $Name
    Write-Host "Downloading $Name ..."
    Invoke-WebRequest -Uri "https://github.com/$Repo/releases/download/$Tag/$Name" -OutFile $path -UseBasicParsing -TimeoutSec 60
    try {
        Assert-Checksum -Path $path -Name $Name -Sums $Sums
    } catch {
        Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
        throw
    }
    return $path
}

function Add-UserPath {
    param([string]$Folder)
    $current = [Environment]::GetEnvironmentVariable('Path', 'User')
    $parts = @()
    if ($current) { $parts = $current -split ';' | Where-Object { $_ } }
    if ($parts -contains $Folder) { return }
    [Environment]::SetEnvironmentVariable('Path', (($parts + $Folder) -join ';'), 'User')
}

# pipx prints its progress on stderr. Under 'Stop', Windows PowerShell 5.1
# turns that into a terminating error once the streams are captured (CI, the
# ISE, remoting), so these two read the exit code and stdout and nothing else.
function Invoke-Pipx {
    param([string[]]$Arguments)
    $ErrorActionPreference = 'Continue'
    & pipx @Arguments 2>&1 | ForEach-Object { "$_" } | Out-Host
    return $LASTEXITCODE
}

function Get-PipxBinDir {
    $ErrorActionPreference = 'Continue'
    & pipx environment --value PIPX_BIN_DIR 2>$null | Select-Object -First 1
}

# '' when this copy is the one PATH finds (or PATH finds none yet)
function Get-ShadowNote {
    param([string]$Command, [string]$Installed)
    $found = Get-CommandPath -Name $Command
    if ($found -and $found -ne $Installed) { return "another copy comes first on PATH: $found" }
    return ''
}

# the project's own script picks the download for this PC and verifies it.
# -Version pins it to the release whose install.ps1 was just verified.
function Install-ProjectScript {
    param([string]$Path, [string]$Tag)
    & ([scriptblock]::Create((Get-Content -Raw -LiteralPath $Path))) -Version $Tag.TrimStart('v') | Out-Null
    return ''
}

function Install-Zip {
    param($Tool, [string]$Path, [string]$Dir)
    $unzipped = Join-Path $Dir 'unzipped'
    Expand-Archive -LiteralPath $Path -DestinationPath $unzipped -Force
    $exeName = "$($Tool.Command).exe"
    $exe = Get-ChildItem -LiteralPath $unzipped -Recurse -Filter $exeName | Select-Object -First 1
    if (-not $exe) { throw "$(Split-Path -Leaf $Path) has no $exeName in it." }
    $target = Join-Path $env:LOCALAPPDATA "Programs\$($Tool.Name)"
    New-Item -ItemType Directory -Force -Path $target | Out-Null
    $dest = Join-Path $target $exeName
    Copy-Item -LiteralPath $exe.FullName -Destination $dest -Force
    Add-UserPath -Folder $target
    return Get-ShadowNote -Command $Tool.Command -Installed $dest
}

function Install-Wheel {
    param($Tool, [string]$Path)
    $code = Invoke-Pipx -Arguments @('install', '--force', $Path)
    if ($code -ne 0) { throw "pipx install exited with code $code." }
    if (-not (Get-CommandPath -Name $Tool.Command)) { return '' }
    $binDir = Get-PipxBinDir
    if (-not $binDir) { return '' }
    return Get-ShadowNote -Command $Tool.Command -Installed (Join-Path $binDir "$($Tool.Command).exe")
}

# never throws: one tool failing must not stop the others
function Install-Tool {
    param($Tool, [string]$Arch, [bool]$Named, [string]$Dir)
    $result = @{ Name = $Tool.Name; State = 'failed'; Version = ''; Note = '' }
    try {
        if (Test-ScoopManaged -Command $Tool.Command) {
            $result.State = 'skipped'
            $result.Note = "installed by Scoop, update it with scoop update $($Tool.Name)"
            return $result
        }
        $tag = Get-LatestTag -Repo $Tool.Repo
        $result.Version = $tag
        $asset = 'install.ps1'
        if ($Tool.Kind -ne 'project-script') {
            $asset = Resolve-Asset -Tool $Tool -Arch $Arch -Tag $tag
            if (-not $asset) {
                $result.State = Get-SkipOrFail -Named $Named
                $result.Note = "no build for $Arch"
                return $result
            }
        }
        if ($Tool.Kind -eq 'wheel' -and -not (Get-CommandPath -Name 'pipx')) {
            $result.State = Get-SkipOrFail -Named $Named
            $result.Note = 'needs pipx: python -m pip install --user pipx, then python -m pipx ensurepath'
            return $result
        }
        $toolDir = Join-Path $Dir $Tool.Name
        New-Item -ItemType Directory -Force -Path $toolDir | Out-Null
        $sums = Get-ChecksumTable -Repo $Tool.Repo -Tag $tag
        $file = Save-Verified -Repo $Tool.Repo -Tag $tag -Name $asset -Sums $sums -Dir $toolDir
        switch ($Tool.Kind) {
            'project-script' { $result.Note = Install-ProjectScript -Path $file -Tag $tag }
            'zip' { $result.Note = Install-Zip -Tool $Tool -Path $file -Dir $toolDir }
            'wheel' { $result.Note = Install-Wheel -Tool $Tool -Path $file }
        }
        $result.State = 'installed'
    } catch {
        $result.State = 'failed'
        $result.Note = $_.Exception.Message
    }
    return $result
}

# one line of the "about to install" list
function Get-PlanLine {
    param($Tool, [string]$Arch)
    try { $tag = Get-LatestTag -Repo $Tool.Repo } catch { return "latest release not found: $($_.Exception.Message)" }
    if ($Tool.Kind -eq 'project-script') { return "$tag  its own install.ps1" }
    $asset = Resolve-Asset -Tool $Tool -Arch $Arch -Tag $tag
    if (-not $asset) { return "$tag  no build for $Arch" }
    return "$tag  $asset"
}

function Confirm-Install {
    $noTerminal = 'No terminal to ask on. Run again with -Yes to install without asking.'
    try {
        $answer = Read-Host 'Install the tools listed above? [y/N]'
    } catch {
        throw $noTerminal
    }
    if ($null -eq $answer) { throw $noTerminal }
    return $answer -match '^\s*y'
}

function Write-Summary {
    param($Results)
    Write-Host ''
    Write-Host ('{0,-12} {1,-10} {2,-9} {3}' -f 'Tool', 'State', 'Version', 'Note')
    foreach ($r in $Results) {
        Write-Host ('{0,-12} {1,-10} {2,-9} {3}' -f $r.Name, $r.State, $r.Version, $r.Note)
    }
    $installed = @($Results | Where-Object { $_.State -eq 'installed' } | ForEach-Object { $_.Name })
    if (-not $installed) { return }
    Write-Host ''
    if ($installed -contains 'undervoice') {
        Write-Host 'undervoice is the window. For its command-line tools: pip install undervoice[live]'
    }
    Write-Host "These downloads are not code-signed, so Windows SmartScreen may warn on first run."
    Write-Host "Each one was checked against its release's SHA256SUMS.txt before it ran."
    Write-Host 'Open a new terminal to pick up PATH changes.'
}

function Install-HamRadioToolset {
    $ErrorActionPreference = 'Stop'
    # PowerShell 5.1 shows a very slow progress bar while downloading
    $ProgressPreference = 'SilentlyContinue'
    # PowerShell 5.1 on older .NET doesn't offer TLS 1.2 by default; GitHub needs it
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

    $selected = @(Select-Tool -Tools $Tools -Only $Only -Skip $Skip)
    if (-not $selected) { throw 'No tools selected. Check -Only and -Skip.' }
    if ($List) {
        foreach ($tool in $selected) { '{0,-12} {1,-15} {2}' -f $tool.Name, $tool.Kind, $tool.Repo }
        return
    }

    $arch = Get-NativeArch
    Write-Host "ham-radio-tools installer $ScriptVersion ($arch)"
    foreach ($tool in $selected) {
        Write-Host ('  {0,-12} {1}' -f $tool.Name, (Get-PlanLine -Tool $tool -Arch $arch))
    }
    if ($DryRun) { return }
    if (-not $Yes -and -not (Confirm-Install)) {
        Write-Host 'Nothing was installed.'
        return
    }

    $dir = Join-Path ([System.IO.Path]::GetTempPath()) ('ham-radio-tools-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    try {
        $results = @(foreach ($tool in $selected) {
                Install-Tool -Tool $tool -Arch $arch -Named ([bool]$Only) -Dir $dir
            })
    } finally {
        Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
    }
    Write-Summary -Results $results

    $failed = @($results | Where-Object { $_.State -eq 'failed' } | ForEach-Object { $_.Name })
    if ($failed) { throw "$($failed.Count) of $($selected.Count) tools failed: $($failed -join ', ')" }
}

if ($MyInvocation.InvocationName -ne '.') { Install-HamRadioToolset }
