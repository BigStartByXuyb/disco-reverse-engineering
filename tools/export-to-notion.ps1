# export-to-notion.ps1
# Bundle the repo docs into a zip that Notion can import directly
# (Notion: ... -> Import -> Markdown & CSV -> pick the zip)
#
# Usage:
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools\export-to-notion.ps1
#   powershell ... -File tools\export-to-notion.ps1 -OutFile D:\somewhere\bundle.zip

param(
    [string]$OutFile = ''
)

$ErrorActionPreference = 'Stop'

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot  = Split-Path -Parent $ScriptDir

if ([string]::IsNullOrWhiteSpace($OutFile)) {
    $OutFile = Join-Path $RepoRoot 'notion-import.zip'
}

$staging = Join-Path $env:TEMP ('disco-notion-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $staging -Force | Out-Null

try {
    $items = @(
        @{ Src = (Join-Path $RepoRoot 'AGENTS.md');                 Dst = 'AGENTS.md' },
        @{ Src = (Join-Path $RepoRoot 'README.md');                 Dst = 'README.md' },
        @{ Src = (Join-Path $RepoRoot 'docs\JOURNAL');              Dst = 'docs/JOURNAL' },
        @{ Src = (Join-Path $RepoRoot 'docs\SDF-ARCHITECTURE.md');  Dst = 'docs/SDF-ARCHITECTURE.md' },
        @{ Src = (Join-Path $RepoRoot 'docs\CONFIG-VS-CODE.md');    Dst = 'docs/CONFIG-VS-CODE.md' },
        @{ Src = (Join-Path $RepoRoot 'docs\NOTION-SETUP.md');      Dst = 'docs/NOTION-SETUP.md' },
        @{ Src = (Join-Path $RepoRoot 'docs\img');                  Dst = 'docs/img' }
    )

    foreach ($it in $items) {
        if (-not (Test-Path -LiteralPath $it.Src)) {
            Write-Warning ('skip (missing): ' + $it.Src)
            continue
        }
        $dst    = Join-Path $staging $it.Dst
        $dstDir = Split-Path -Parent $dst
        if (-not (Test-Path -LiteralPath $dstDir)) {
            New-Item -ItemType Directory -Path $dstDir -Force | Out-Null
        }
        Copy-Item -LiteralPath $it.Src -Destination $dst -Recurse -Force
    }

    if (Test-Path -LiteralPath $OutFile) {
        Remove-Item -LiteralPath $OutFile -Force
    }
    Compress-Archive -Path (Join-Path $staging '*') -DestinationPath $OutFile -CompressionLevel Optimal

    $size = (Get-Item -LiteralPath $OutFile).Length
    Write-Output ''
    Write-Output ('OK  ' + $OutFile)
    Write-Output ('    ' + [math]::Round($size / 1024, 1) + ' KB')
    Write-Output ''
    Write-Output 'Next: Notion -> top-right "..." -> Import -> Markdown & CSV -> pick this zip'
}
finally {
    if (Test-Path -LiteralPath $staging) {
        Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue
    }
}
