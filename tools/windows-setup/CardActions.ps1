param(
    [ValidateSet('HiChip','Rockchip')][string]$Board,
    [ValidateSet('Scan','Update','Fresh','ReadBoard','AddGames','Logs','Uninstall')][string]$Action,
    [string]$Release,
    [string]$ScanMode,
    $Card,
    [string]$Path,
    [bool]$IncludedBoard,
    [bool]$DeleteData
)

$ErrorActionPreference = 'Stop'
$installer = Join-Path $Release 'more/installer'
$module = if ($Board -eq 'HiChip') { 'NzeusCard.psm1' } else { 'NzeusRk3326.psm1' }
Import-Module (Join-Path $installer $module) -Force

function Get-EligibleCards([string]$Mode) {
    if ($Board -eq 'Rockchip') {
        Get-RkCardDisks | Where-Object { $_.Kind -eq 'nzeus' }
    } elseif ($Mode -eq 'Fresh') {
        Get-NewCardDisks | Where-Object { $_.SizeBytes -ge 7GB }
    } else {
        Get-R36sCards
    }
}

function Get-DiskIdentity($Disk) {
    @($Disk.Number, $Disk.Size, $Disk.UniqueId, $Disk.SerialNumber, $Disk.Path,
      $Disk.PartitionStyle, $Disk.Guid, $Disk.Signature) -join '|'
}

if ($Action -eq 'Scan') {
    foreach ($item in @(Get-EligibleCards $ScanMode)) {
        $disk = Get-Disk -Number $item.Number -ErrorAction SilentlyContinue
        if (-not $disk -or $disk.IsBoot -or $disk.IsSystem -or $disk.Size -ne $item.SizeBytes) { continue }
        [pscustomobject]@{
            Number = $item.Number
            Identity = Get-DiskIdentity $disk
            IsR36s = $item.IsR36s
            Display = ('Disk {0} | {1} | {2:N1} GB' -f $item.Number, $item.FriendlyName, ($item.SizeBytes / 1GB))
        }
    }
    return
}

# Repeat detection after confirmation so a changed drive cannot inherit a selection.
$match = Get-EligibleCards $Action | Where-Object { $_.Number -eq $Card.Number }
$disk = Get-Disk -Number $Card.Number -ErrorAction SilentlyContinue
if (-not $match -or -not $disk -or $disk.IsBoot -or $disk.IsSystem -or
    (Get-DiskIdentity $disk) -ne $Card.Identity) {
    throw 'The selected card changed. Scan again and confirm the correct card.'
}

if ($Board -eq 'Rockchip') {
    if ($Action -ne 'Update') { throw 'This action is unavailable for Rockchip cards.' }
    Write-RkSystem -Path $match.Path -Release $Release
    $root = Get-RkBootRoot $match.Number
    if (-not $root) {
        throw 'The system was written, but Windows did not mount the boot partition. Reinsert the card and run Update again.'
    }
    $version = Install-RkBootFiles -Root $root -Release $Release
    return "Done. NZEUS Deck $version is ready. Eject the card and boot the console."
}

# Translate legacy instructions in backend status messages to the same app's buttons.
$message = switch ($Action) {
    'Update' { Invoke-NzeusInstall -Number $Card.Number -Release $Release }
    'ReadBoard' { Invoke-NzeusSaveBoardFile -Number $Card.Number -Dest $Path }
    'Fresh' {
        if ($IncludedBoard) {
            $why = Test-RescueBoardFile $Path
            if ($why) { throw "The included board file failed verification. $why" }
        }
        $why = Test-BoardFile $Path
        if ($why) { throw "The board file cannot be used. $why" }
        Invoke-NzeusNewCard -Number $Card.Number -Release $Release -BoardFile $Path -Rescue:$IncludedBoard
    }
    'AddGames' { Invoke-NzeusAddGames -Number $Card.Number -Games $Path }
    'Logs' { Invoke-NzeusCollectLogs -Number $Card.Number -Dest $Path }
    'Uninstall' {
        $why = Get-NzeusNoStockReason -Number $Card.Number
        if ($why) { $why }
        else { Invoke-NzeusUninstall -Number $Card.Number -DeleteData:$DeleteData }
    }
}

($message -join [Environment]::NewLine) -replace 'install-new-card\.bat', 'Fresh install' `
    -replace 'uninstall\.bat', 'Restore stock' -replace 'collect-logs\.bat', 'Collect logs' `
    -replace 'add-games\.bat', 'Add games' -replace 'install\.bat', 'Update'
