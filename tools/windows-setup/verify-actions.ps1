$ErrorActionPreference = 'Stop'
$workspace = Join-Path $PSScriptRoot ('test-disks-' + [Guid]::NewGuid().ToString('N'))
$actions = Join-Path $PSScriptRoot 'CardActions.ps1'
$fixtureDisk = @{ Size = 16GB; Serial = 'original' }

# This fixture replaces both engine modules and disk enumeration. It cannot write an SD card.
function Get-Disk {
    param([int]$Number)
    [pscustomobject]@{
        Number = $Number; Size = $fixtureDisk.Size; UniqueId = 'disk-id'; SerialNumber = $fixtureDisk.Serial
        Path = "fixture-$Number"; PartitionStyle = 'RAW'; IsBoot = $false; IsSystem = $false
    }
}

try {
    $hi = Join-Path $workspace 'HiChip'
    $rk = Join-Path $workspace 'Rockchip'
    New-Item -ItemType Directory (Join-Path $hi 'more/installer'), (Join-Path $rk 'more/installer') -Force | Out-Null
    @'
function Get-R36sCards { [pscustomobject]@{ Number = 7; SizeBytes = 16GB; FriendlyName = 'HiChip card' } }
function Get-NewCardDisks { [pscustomobject]@{ Number = 7; SizeBytes = 16GB; FriendlyName = 'HiChip card'; IsR36s = $false } }
function Invoke-NzeusInstall { param($Number,$Release) "HiChip update $Number" }
function Invoke-NzeusSaveBoardFile { param($Number,$Dest) "Saved the console board $Number to $Dest" }
function Test-BoardFile { param($Path) if ($Path -ne 'board.scr') { 'Invalid fixture' } }
function Test-RescueBoardFile { param($Path) Test-BoardFile $Path }
function Invoke-NzeusNewCard { param($Number,$Release,$BoardFile,[switch]$Rescue) "HiChip fresh $Number $BoardFile $Rescue" }
function Invoke-NzeusAddGames { param($Number,$Games) "HiChip games $Number to $Games" }
function Invoke-NzeusCollectLogs { param($Number,$Dest) "HiChip logs $Number to $Dest" }
function Get-NzeusNoStockReason { param($Number) if ($Number -eq 8) { 'No stock backup' } }
function Invoke-NzeusUninstall { param($Number,[switch]$DeleteData) "HiChip uninstall $Number $DeleteData" }
'@ | Set-Content -LiteralPath (Join-Path $hi 'more/installer/NzeusCard.psm1')
    @'
function Get-RkCardDisks {
    [pscustomobject]@{ Number = 8; SizeBytes = 16GB; FriendlyName = 'Rockchip card'; Kind = 'nzeus'; Path = 'mock' }
    [pscustomobject]@{ Number = 9; SizeBytes = 16GB; FriendlyName = 'Other card'; Kind = 'blank'; Path = 'mock-other' }
}
function Write-RkSystem { param($Path,$Release) if ($Path -ne 'mock') { throw 'Wrong Rockchip card' } }
function Get-RkBootRoot { param($Number) if ($Number -eq 8) { 'mock-boot' } }
function Install-RkBootFiles { param($Root,$Release) if ($Root -eq 'mock-boot') { 'fixture-rk' } }
'@ | Set-Content -LiteralPath (Join-Path $rk 'more/installer/NzeusRk3326.psm1')

    $hiCard = & $actions -Board HiChip -Release $hi -Action Scan -ScanMode Fresh
    $rkCards = @(& $actions -Board Rockchip -Release $rk -Action Scan -ScanMode Update)
    if ($hiCard.Number -ne 7 -or $rkCards.Count -ne 1 -or $rkCards[0].Number -ne 8) {
        throw 'Card routing or Rockchip filtering failed'
    }
    if ((& $actions -Board HiChip -Release $hi -Action Update -Card $hiCard) -ne 'HiChip update 7') {
        throw 'HiChip update routing failed'
    }
    if ((& $actions -Board HiChip -Release $hi -Action Fresh -Card $hiCard -Path board.scr -IncludedBoard $true) -ne 'HiChip fresh 7 board.scr True') {
        throw 'HiChip fresh routing failed'
    }
    foreach ($entry in @(
        @{ Action = 'ReadBoard'; Prefix = 'Saved the console board' },
        @{ Action = 'AddGames'; Prefix = 'HiChip games' },
        @{ Action = 'Logs'; Prefix = 'HiChip logs' },
        @{ Action = 'Uninstall'; Prefix = 'HiChip uninstall 7 False' }
    )) {
        $message = & $actions -Board HiChip -Release $hi -Action $entry.Action -Card $hiCard -Path fixture
        if (-not $message.StartsWith($entry.Prefix)) { throw "Routing failed for $($entry.Action)" }
    }
    if ((& $actions -Board Rockchip -Release $rk -Action Update -Card $rkCards[0]) -notmatch 'fixture-rk') {
        throw 'Rockchip update routing failed'
    }
    $fixtureDisk.Serial = 'swapped'
    $rejected = $false
    try { & $actions -Board HiChip -Release $hi -Action Fresh -Card $hiCard -Path board.scr }
    catch { $rejected = $_.Exception.Message -like 'The selected card changed.*' }
    if (-not $rejected) { throw 'A changed target was not blocked' }

    'Action routing, board separation, and changed-card rejection passed on simulated disks.'
} finally {
    if (Test-Path -LiteralPath $workspace) {
        # Only remove this test's generated two modules and empty fixture directories.
        foreach ($board in @('HiChip','Rockchip')) {
            $boardDir = Join-Path $workspace $board
            $legacy = Join-Path $boardDir 'more'
            $installer = Join-Path $legacy 'installer'
            $name = if ($board -eq 'HiChip') { 'NzeusCard.psm1' } else { 'NzeusRk3326.psm1' }
            foreach ($item in @((Join-Path $installer $name),$installer,$legacy,$boardDir)) {
                if (Test-Path -LiteralPath $item) { Remove-Item -LiteralPath $item }
            }
        }
        Remove-Item -LiteralPath $workspace
    }
}
