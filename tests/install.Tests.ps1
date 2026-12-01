BeforeAll {
    . (Join-Path $PSScriptRoot '..\install.ps1')
}

Describe 'ConvertFrom-ChecksumText' {
    It 'reads name and hash' {
        (ConvertFrom-ChecksumText -Text 'abc123  ofm.zip')['ofm.zip'] | Should -Be 'abc123'
    }
    It 'accepts CRLF, a star prefix and uppercase hex' {
        $s = ConvertFrom-ChecksumText -Text "ABC123 *a.zip`r`nDEF456  b.zip`r`n"
        $s['a.zip'] | Should -Be 'abc123'
        $s['b.zip'] | Should -Be 'def456'
    }
}

Describe 'Select-Tool' {
    It 'returns all eight by default' {
        (Select-Tool -Tools $Tools).Count | Should -Be 8
    }
    It 'keeps only named tools' {
        (Select-Tool -Tools $Tools -Only ofm, hamzip).Name | Should -Be @('ofm', 'hamzip')
    }
    It 'drops skipped tools' {
        (Select-Tool -Tools $Tools -Skip ofm).Name | Should -Not -Contain 'ofm'
    }
    It 'rejects a typo and lists valid names' {
        { Select-Tool -Tools $Tools -Only ofn } | Should -Throw '*ofn*ofm*'
    }
}

Describe 'Resolve-Asset' {
    BeforeAll {
        $b2 = $Tools | Where-Object { $_.Name -eq 'b2trace' }
        $gm = $Tools | Where-Object { $_.Name -eq 'gossipmesh' }
    }
    It 'fills the tag' {
        Resolve-Asset -Tool $b2 -Arch x64 -Tag v0.4.0 | Should -Be 'b2trace-v0.4.0-windows-amd64.zip'
    }
    It 'fills the version without the v' {
        Resolve-Asset -Tool $gm -Arch x64 -Tag v0.3.0 | Should -Be 'gossipmesh-0.3.0-py3-none-any.whl'
    }
    It 'returns null with no build' {
        Resolve-Asset -Tool $b2 -Arch x86 -Tag v0.4.0 | Should -BeNullOrEmpty
    }
}

Describe 'Assert-Checksum' {
    BeforeAll {
        $dir = Join-Path $TestDrive 'has space'
        New-Item -ItemType Directory $dir | Out-Null
        $file = Join-Path $dir 'a.txt'
        Set-Content -Path $file -Value 'hello' -NoNewline
        $good = (Get-FileHash $file -Algorithm SHA256).Hash.ToLowerInvariant()
    }
    It 'passes on a match' {
        { Assert-Checksum -Path $file -Name a.txt -Sums @{ 'a.txt' = $good } } | Should -Not -Throw
    }
    It 'throws on a mismatch' {
        { Assert-Checksum -Path $file -Name a.txt -Sums @{ 'a.txt' = ('0' * 64) } } | Should -Throw '*mismatch*'
    }
    It 'throws when the entry is missing' {
        { Assert-Checksum -Path $file -Name a.txt -Sums @{} } | Should -Throw '*no entry*'
    }
}

Describe 'Get-SkipOrFail' {
    It 'skips by default' {
        Get-SkipOrFail -Named $false | Should -Be 'skipped'
    }
    It 'fails a named tool' {
        Get-SkipOrFail -Named $true | Should -Be 'failed'
    }
}

Describe 'truncated download' {
    It 'runs nothing without its last line' {
        $lines = Get-Content (Join-Path $PSScriptRoot '..\install.ps1')
        $cut = ($lines | Select-Object -SkipLast 1) -join "`n"
        { & ([scriptblock]::Create($cut)) } | Should -Not -Throw
    }
}

Describe 'Install-Tool' {
    BeforeAll {
        $ofm = $Tools | Where-Object { $_.Name -eq 'ofm' }
        $b2 = $Tools | Where-Object { $_.Name -eq 'b2trace' }
        $gm = $Tools | Where-Object { $_.Name -eq 'gossipmesh' }
        $realLocalAppData = $env:LOCALAPPDATA

        function New-FakeZip {
            param([string]$Name)
            $src = Join-Path $TestDrive "$Name-src"
            New-Item -ItemType Directory $src | Out-Null
            Set-Content -Path (Join-Path $src 'b2trace.exe') -Value 'fake exe'
            $zip = Join-Path $TestDrive "$Name.zip"
            Compress-Archive -Path (Join-Path $src '*') -DestinationPath $zip
            $zip
        }
    }
    BeforeEach {
        Mock Test-ScoopManaged { $false }
        Mock Get-ChecksumTable { @{} }
        Mock Add-UserPath { }
        $env:LOCALAPPDATA = Join-Path $TestDrive 'local app data'
    }
    AfterEach {
        $env:LOCALAPPDATA = $realLocalAppData
    }

    It 'reports a network failure as failed and does not throw' {
        Mock Get-LatestTag { throw 'timed out' }
        $r = Install-Tool -Tool $b2 -Arch x64 -Named $false -Dir $TestDrive
        $r.State | Should -Be 'failed'
        $r.Note | Should -BeLike '*timed out*'
    }
    It 'skips a tool with no build' {
        Mock Get-LatestTag { 'v0.4.0' }
        (Install-Tool -Tool $b2 -Arch x86 -Named $false -Dir $TestDrive).State | Should -Be 'skipped'
    }
    It 'fails a named tool with no build' {
        Mock Get-LatestTag { 'v0.4.0' }
        (Install-Tool -Tool $b2 -Arch x86 -Named $true -Dir $TestDrive).State | Should -Be 'failed'
    }
    It 'skips a wheel when pipx is missing and says how to get it' {
        Mock Get-LatestTag { 'v0.3.0' }
        Mock Get-CommandPath { $null }
        $r = Install-Tool -Tool $gm -Arch x64 -Named $false -Dir $TestDrive
        $r.State | Should -Be 'skipped'
        $r.Note | Should -BeLike '*pipx*'
    }
    It 'leaves a Scoop-managed tool alone' {
        Mock Test-ScoopManaged { $true }
        $r = Install-Tool -Tool $b2 -Arch x64 -Named $false -Dir $TestDrive
        $r.State | Should -Be 'skipped'
        $r.Note | Should -BeLike '*scoop update b2trace*'
    }
    It 'fails on a checksum mismatch and installs nothing' {
        Mock Get-LatestTag { 'v0.4.0' }
        Mock Save-Verified { throw 'SHA-256 mismatch for b2trace-v0.4.0-windows-amd64.zip' }
        $r = Install-Tool -Tool $b2 -Arch x64 -Named $false -Dir $TestDrive
        $r.State | Should -Be 'failed'
        $r.Note | Should -BeLike '*mismatch*'
        Join-Path $env:LOCALAPPDATA 'Programs\b2trace\b2trace.exe' | Should -Not -Exist
    }
    It 'puts the exe from a verified zip under Programs, in a profile path with a space' {
        $zip = New-FakeZip -Name 'good'
        Mock Get-LatestTag { 'v0.4.0' }
        Mock Save-Verified { $zip }
        Mock Get-CommandPath { $null }
        $r = Install-Tool -Tool $b2 -Arch x64 -Named $false -Dir $TestDrive
        $r.State | Should -Be 'installed'
        $r.Version | Should -Be 'v0.4.0'
        Join-Path $env:LOCALAPPDATA 'Programs\b2trace\b2trace.exe' | Should -Exist
    }
    It 'says so when another copy comes first on PATH' {
        $zip = New-FakeZip -Name 'shadowed'
        Mock Get-LatestTag { 'v0.4.0' }
        Mock Save-Verified { $zip }
        Mock Get-CommandPath { 'C:\old\b2trace.exe' }
        $r = Install-Tool -Tool $b2 -Arch x64 -Named $false -Dir $TestDrive
        $r.State | Should -Be 'installed'
        $r.Note | Should -BeLike '*another copy comes first on PATH: C:\old\b2trace.exe*'
    }
    It 'runs a project installer pinned to the verified version' {
        $marker = Join-Path $TestDrive 'marker.txt'
        $fake = Join-Path $TestDrive 'install.ps1'
        Set-Content -Path $fake -Value "param([string]`$Version) Set-Content -Path '$marker' -Value `$Version"
        Mock Get-LatestTag { 'v0.2.0' }
        Mock Save-Verified { $fake }
        $r = Install-Tool -Tool $ofm -Arch x64 -Named $false -Dir $TestDrive
        $r.State | Should -Be 'installed'
        Get-Content $marker | Should -Be '0.2.0'
    }
    It 'fails when a project installer throws' {
        $fake = Join-Path $TestDrive 'bad-install.ps1'
        Set-Content -Path $fake -Value "throw 'Setup exited with code 5.'"
        Mock Get-LatestTag { 'v0.2.0' }
        Mock Save-Verified { $fake }
        $r = Install-Tool -Tool $ofm -Arch x64 -Named $false -Dir $TestDrive
        $r.State | Should -Be 'failed'
        $r.Note | Should -BeLike '*code 5*'
    }
    It 'installs a verified wheel with pipx' {
        Mock Get-LatestTag { 'v0.3.0' }
        Mock Get-CommandPath { $null }
        Mock Get-CommandPath { 'C:\bin\pipx.exe' } -ParameterFilter { $Name -eq 'pipx' }
        Mock Save-Verified { 'C:\tmp\gossipmesh-0.3.0-py3-none-any.whl' }
        Mock Invoke-Pipx { 0 }
        $r = Install-Tool -Tool $gm -Arch x64 -Named $false -Dir $TestDrive
        $r.State | Should -Be 'installed'
        Should -Invoke Invoke-Pipx -Times 1 -ParameterFilter {
            ($Arguments -join ' ') -eq 'install --force C:\tmp\gossipmesh-0.3.0-py3-none-any.whl'
        }
    }
    It 'fails when pipx returns an error' {
        Mock Get-LatestTag { 'v0.3.0' }
        Mock Get-CommandPath { 'C:\bin\pipx.exe' }
        Mock Save-Verified { 'C:\tmp\gossipmesh-0.3.0-py3-none-any.whl' }
        Mock Invoke-Pipx { 1 }
        (Install-Tool -Tool $gm -Arch x64 -Named $false -Dir $TestDrive).State | Should -Be 'failed'
    }
}

Describe 'Install-HamRadioToolset' {
    BeforeEach {
        Mock Test-ScoopManaged { $false }
        Mock Get-CommandPath { $null }
        Mock Write-Host { }
    }
    It 'keeps going after one tool fails, then reports the failure' {
        Mock Get-LatestTag { if ($Repo -eq 'Londopy/b2trace') { throw 'timed out' }; 'v0.3.0' }
        Mock Get-CommandPath { 'C:\bin\pipx.exe' } -ParameterFilter { $Name -eq 'pipx' }
        Mock Get-ChecksumTable { @{} }
        Mock Save-Verified { 'C:\tmp\gossipmesh-0.3.0-py3-none-any.whl' }
        Mock Invoke-Pipx { 0 }
        $Only = 'b2trace', 'gossipmesh'
        $Yes = $true
        { Install-HamRadioToolset } | Should -Throw '1 of 2 tools failed: b2trace'
        Should -Invoke Get-LatestTag -ParameterFilter { $Repo -eq 'Londopy/gossipmesh' }
    }
    It 'lists the eight tools, name first, and installs nothing' {
        Mock Get-LatestTag { throw 'should not be called' }
        $List = $true
        $lines = @(Install-HamRadioToolset)
        $lines.Count | Should -Be 8
        ($lines[0] -split '\s+')[0] | Should -Be 'ofm'
    }
    It 'stops with a message when it cannot ask' {
        Mock Get-LatestTag { 'v0.3.0' }
        Mock Read-Host { throw 'not interactive' }
        $Only = 'gossipmesh'
        { Install-HamRadioToolset } | Should -Throw '*-Yes*'
    }
    It 'installs nothing on a dry run' {
        Mock Get-LatestTag { 'v0.4.0' }
        Mock Save-Verified { throw 'should not download' }
        Mock Get-ChecksumTable { throw 'should not download' }
        $Only = 'b2trace'
        $DryRun = $true
        { Install-HamRadioToolset } | Should -Not -Throw
    }
}
