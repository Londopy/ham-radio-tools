Describe 'the tool table' {
    BeforeAll {
        $root = Split-Path $PSScriptRoot -Parent
        $ps = & (Join-Path $root 'install.ps1') -List | ForEach-Object { ($_ -split '\s+')[0] }
        Push-Location $root
        try { $sh = bash ./install.sh --list | ForEach-Object { ($_ -split '\s+')[0] } } finally { Pop-Location }
        $readme = Select-String -Path (Join-Path $root 'README.md') -Pattern '^\| \*\*\[(\w+)\]' |
            ForEach-Object { $_.Matches[0].Groups[1].Value }
    }
    It 'is the same eight tools in install.ps1, install.sh and the README' {
        $readme.Count | Should -Be 8
        ($ps | Sort-Object) | Should -Be ($readme | Sort-Object)
        ($sh | Sort-Object) | Should -Be ($readme | Sort-Object)
    }
    It 'has the same version in both scripts' {
        $psv = (Select-String -Path (Join-Path $root 'install.ps1') -Pattern "^\`$ScriptVersion = '(.+)'").Matches[0].Groups[1].Value
        $shv = (Select-String -Path (Join-Path $root 'install.sh') -Pattern '^VERSION="(.+)"').Matches[0].Groups[1].Value
        $psv | Should -Not -BeNullOrEmpty
        $psv | Should -Be $shv
    }
}
