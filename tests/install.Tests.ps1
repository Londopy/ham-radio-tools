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
