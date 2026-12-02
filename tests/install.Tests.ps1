BeforeAll {
    . (Join-Path $PSScriptRoot '..\install.ps1')
}

Describe 'ConvertFrom-ChecksumText' {
    It 'reads name and hash' {
        (ConvertFrom-ChecksumText -Text 'abc123  ofm.zip')['ofm.zip'] | Should -Be 'abc123'
    }
    It 'accepts CRLF, a star prefix and uppercase hex' {
        $s = ConvertFrom-ChecksumText -Text "ABC123 *a.zip`r`nDEF456  b.zip`r`n"
        $s['a.zip'] | Should -BeExactly 'abc123'
        $s['b.zip'] | Should -BeExactly 'def456'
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
    It 'has one statement that starts the installer, and it is the last line' {
        $path = Join-Path $PSScriptRoot '..\install.ps1'
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$null, [ref]$null)
        $running = @($ast.EndBlock.Statements | Where-Object {
                $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] -and
                $_ -isnot [System.Management.Automation.Language.AssignmentStatementAst]
            })
        $running.Count | Should -Be 1
        $running[0].Extent.Text | Should -Be $ast.EndBlock.Statements[-1].Extent.Text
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

Describe 'Save-Verified (the real function, only the download is replaced)' {
    BeforeAll {
        $payload = [Text.Encoding]::ASCII.GetBytes('payload')
        $good = (Get-FileHash -InputStream ([IO.MemoryStream]::new($payload)) -Algorithm SHA256).Hash.ToLowerInvariant()
        $dir = Join-Path $TestDrive 'has space'
        New-Item -ItemType Directory $dir | Out-Null
    }
    BeforeEach {
        Mock Invoke-WebRequest { [IO.File]::WriteAllBytes($OutFile, $payload) }
        Mock Write-Host { }
    }
    It 'returns the path of a file whose hash matches' {
        $p = Save-Verified -Repo Londopy/x -Tag v1.0.0 -Name a.bin -Sums @{ 'a.bin' = $good } -Dir $dir
        $p | Should -Exist
        Remove-Item -LiteralPath $p
    }
    It 'throws and leaves no file when the hash differs' {
        { Save-Verified -Repo Londopy/x -Tag v1.0.0 -Name a.bin -Sums @{ 'a.bin' = ('0' * 64) } -Dir $dir } | Should -Throw '*mismatch*'
        Join-Path $dir 'a.bin' | Should -Not -Exist
    }
    It 'throws and leaves no file when the sums file has no entry' {
        { Save-Verified -Repo Londopy/x -Tag v1.0.0 -Name a.bin -Sums @{ 'b.bin' = $good } -Dir $dir } | Should -Throw '*no entry*'
        Join-Path $dir 'a.bin' | Should -Not -Exist
    }
    It 'downloads from the tag it was given' {
        $p = Save-Verified -Repo Londopy/x -Tag v1.2.3 -Name a.bin -Sums @{ 'a.bin' = $good } -Dir $dir
        $p | Should -Exist
        Should -Invoke Invoke-WebRequest -Times 1 -ParameterFilter { $Uri -eq 'https://github.com/Londopy/x/releases/download/v1.2.3/a.bin' }
        Remove-Item -LiteralPath $p
    }
}

Describe 'Confirm-Install' {
    It 'is yes only for an answer that starts with y' {
        Mock Read-Host { 'Y' }
        Confirm-Install | Should -BeTrue
        Mock Read-Host { 'n' }
        Confirm-Install | Should -BeFalse
        Mock Read-Host { '' }
        Confirm-Install | Should -BeFalse
    }
    It 'stops with the -Yes message when there is no input at all' {
        Mock Read-Host { $null }
        { Confirm-Install } | Should -Throw '*-Yes*'
    }
}

Describe 'Install-HamRadioToolset, wiring the unit tests do not reach' {
    BeforeEach {
        Mock Test-ScoopManaged { $false }
        Mock Get-CommandPath { $null }
        Mock Write-Host { }
        Mock Get-NativeArch { 'x86' }
        Mock Get-LatestTag { 'v0.4.0' }
    }
    It 'fails a tool named with -Only that has no build for this CPU' {
        $Only = 'b2trace'
        $Yes = $true
        { Install-HamRadioToolset } | Should -Throw '1 of 1 tools failed: b2trace'
    }
    It 'only skips the same tool when nobody named it' {
        $Skip = 'ofm', 'netcast', 'hamzip', 'undervoice', 'gossipmesh', 'wsprpool', 'sitemon'
        $Yes = $true
        { Install-HamRadioToolset } | Should -Not -Throw
    }
    It 'stops on a typo in -Skip as well' {
        $Skip = 'ofn'
        { Install-HamRadioToolset } | Should -Throw '*ofn*ofm*'
    }
    It 'does not ask anything on a dry run' {
        Mock Confirm-Install { $true }
        Mock Install-Tool { }
        $DryRun = $true
        Install-HamRadioToolset
        Should -Invoke Confirm-Install -Times 0
        Should -Invoke Install-Tool -Times 0
    }
    It 'says so, and fails, when -Only and -Skip leave nothing to install' {
        $Only = 'ofm'
        $Skip = 'ofm'
        $Yes = $true
        { Install-HamRadioToolset } | Should -Throw '*No tools selected*'
    }
}

Describe 'Install-Zip puts the folder on PATH' {
    It 'calls Add-UserPath with the install folder' {
        $b2 = $Tools | Where-Object { $_.Name -eq 'b2trace' }
        $src = Join-Path $TestDrive 'zsrc'
        New-Item -ItemType Directory $src | Out-Null
        Set-Content -Path (Join-Path $src 'b2trace.exe') -Value 'x'
        $zip = Join-Path $TestDrive 'b.zip'
        Compress-Archive -Path (Join-Path $src '*') -DestinationPath $zip
        $real = $env:LOCALAPPDATA
        $env:LOCALAPPDATA = Join-Path $TestDrive 'lad'
        try {
            Mock Add-UserPath { }
            Mock Get-CommandPath { $null }
            Install-Zip -Tool $b2 -Path $zip -Dir (Join-Path $TestDrive 'work') | Out-Null
            Join-Path $env:LOCALAPPDATA 'Programs\b2trace\b2trace.exe' | Should -Exist
            Should -Invoke Add-UserPath -Times 1 -ParameterFilter { $Folder -eq (Join-Path $env:LOCALAPPDATA 'Programs\b2trace') }
        } finally { $env:LOCALAPPDATA = $real }
    }
}

Describe 'a temp folder with [ ] in its name' {
    It 'still verifies a file' {
        $dir = Join-Path $TestDrive 'tmp[1]'
        New-Item -ItemType Directory $dir | Out-Null
        $f = Join-Path $dir 'a.txt'
        [IO.File]::WriteAllText($f, 'hello')
        $good = (Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash.ToLowerInvariant()
        { Assert-Checksum -Path $f -Name a.txt -Sums @{ 'a.txt' = $good } } | Should -Not -Throw
    }
}

# pipx prints its progress on stderr. Windows PowerShell 5.1 turns a native
# command's stderr into errors once the streams are captured, which is how
# CI, the ISE and remoting run things.
Describe 'pipx that writes to stderr, with the streams captured' {
    BeforeAll {
        function New-FakePipx {
            param([string]$Body)
            $bin = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
            New-Item -ItemType Directory $bin | Out-Null
            Set-Content -Path (Join-Path $bin 'pipx.cmd') -Value "@echo off`r`necho creating virtual environment... 1>&2`r`n$Body"
            $bin
        }
        $realPath = $env:Path
    }
    AfterEach {
        $env:Path = $realPath
    }
    It 'returns exit code 0, not an error' {
        $env:Path = (New-FakePipx -Body 'exit /b 0') + ';' + $realPath
        $ErrorActionPreference = 'Stop'
        $out = & { Invoke-Pipx -Arguments 'install', 'x.whl' } 2>&1
        @($out)[-1] | Should -Be 0
    }
    It 'still returns a failing exit code' {
        $env:Path = (New-FakePipx -Body 'exit /b 3') + ';' + $realPath
        $ErrorActionPreference = 'Stop'
        $out = & { Invoke-Pipx -Arguments 'install', 'x.whl' } 2>&1
        @($out)[-1] | Should -Be 3
    }
    It 'reads the bin folder from pipx environment' {
        $env:Path = (New-FakePipx -Body 'echo C:\pipx\bin') + ';' + $realPath
        $ErrorActionPreference = 'Stop'
        $out = & { Get-PipxBinDir } 2>&1
        @($out)[-1] | Should -Be 'C:\pipx\bin'
    }
}
