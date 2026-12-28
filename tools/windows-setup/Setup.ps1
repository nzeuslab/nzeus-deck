param([switch]$SmokeTest)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()

$script:board = ''
$script:action = ''
$script:selected = $null
$script:pending = $null
$script:boardFile = ''
$script:includedBoard = $false
$actions = Join-Path $PSScriptRoot 'CardActions.ps1'
$local = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'NZEUS Deck'
$savedBoard = Join-Path $local 'Installer/HiChip/Bubbles.scr'
$games = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'NZEUS Deck/games'

$window = New-Object Windows.Forms.Form
$window.Text = 'NZEUS Deck Setup'
$window.ClientSize = [Drawing.Size]::new(680, 540)
$window.FormBorderStyle = 'FixedDialog'
$window.MaximizeBox = $false
$window.StartPosition = 'CenterScreen'
$window.BackColor = [Drawing.Color]::FromArgb(19, 29, 42)
$window.ForeColor = [Drawing.Color]::White
$window.Font = [Drawing.Font]::new('Segoe UI', 11)

function Add-Label([string]$Text, [int]$Y, [int]$Height = 55, [int]$Size = 11) {
    $label = New-Object Windows.Forms.Label
    $label.Text = $Text
    $label.SetBounds(28, $Y, 620, $Height)
    $label.Font = [Drawing.Font]::new('Segoe UI', $Size)
    $window.Controls.Add($label)
}

function Add-Button([string]$Text, [int]$Y, [scriptblock]$Click, [int]$Width = 620, [int]$X = 28) {
    $button = New-Object Windows.Forms.Button
    $button.Text = $Text
    $button.SetBounds($X, $Y, $Width, 42)
    $button.FlatStyle = 'Flat'
    $button.BackColor = [Drawing.Color]::FromArgb(30, 55, 74)
    $button.Add_Click($Click)
    $window.Controls.Add($button)
}

function Show-Page([string]$Title, [string]$Text) {
    $window.SuspendLayout()
    foreach ($control in @($window.Controls)) { $control.Dispose() }
    Add-Label 'NZEUS DECK SETUP' 18 28 12
    Add-Label $Title 53 45 22
    # An empty label here would cover the first lines of the result box.
    if ($Text) { Add-Label $Text 111 76 }
    $window.ResumeLayout()
}

function Show-Chips {
    Show-Page '1. Choose your chip' 'Check the chip or board marking on your console. Different R36S models use different installers.'
    Add-Button 'HiChip E3100  |  HC16E3100V20' 200 { Select-Board 'HiChip' }
    Add-Button 'Rockchip RK3326  |  R36S-V12 / XRE3326W' 255 { Select-Board 'Rockchip' }
    Add-Button 'I am not sure' 310 {
        Show-Page 'Identify your console' 'Case color and the R36S name can appear on different boards. Check a known board photo or the actual chip marking before proceeding.'
        Add-Button 'Back' 478 { Show-Chips } 150
    }
}

function Select-Board([string]$Board) {
    $script:board = $Board
    $script:release = Join-Path $PSScriptRoot "boards/$Board"
    Show-Actions
}

function Show-Actions {
    Show-Page '2. Choose what to do' "$($script:board) | Plug in only the card you intend to use. Cancel any Windows format prompt."
    Add-Button 'Update existing NZEUS card' 188 { Scan-Cards 'Update' }
    Add-Button 'Fresh install on a spare card' 243 {
        if ($script:board -eq 'HiChip') { Show-BoardSources }
        else { Open-RockchipWizard }
    }
    if ($script:board -eq 'HiChip') {
        Add-Button 'Add games' 298 { Show-Games }
        Add-Button 'Collect logs' 353 { Scan-Cards 'Logs' }
        Add-Button 'Restore stock / uninstall' 408 { Scan-Cards 'Uninstall' }
    } else {
        Add-Button 'Open Windows installer logs' 298 { Open-RockchipLogs }
    }
    Add-Button 'Back' 478 { Show-Chips } 150
}

function Open-RockchipLogs {
    $logFolder = Join-Path $local 'Installer'
    if (Test-Path -LiteralPath $logFolder -PathType Container) {
        Start-Process explorer.exe -ArgumentList ('"{0}"' -f $logFolder)
    } else {
        Show-Result 'Installer logs' 'There are no installer logs on this PC yet.'
    }
}

function Open-RockchipWizard {
    $wizard = Join-Path $script:release 'more/installer/gui-new-card.ps1'
    $window.Hide()
    try { & $wizard }
    catch { Show-Result 'Installer error' $_.Exception.Message }
    finally { $window.Show() }
}

function Show-BoardSources {
    Show-Page '3. Choose the board file' 'A fresh HiChip card needs the board file for your console. The original card is used to copy that file, then you switch to the spare.'
    Add-Button 'Read the original card' 200 { Scan-Cards 'ReadBoard' }
    Add-Button 'Use the included HC16E3100V20 board file' 255 {
        $script:boardFile = Join-Path $script:release 'more/installer/rescue-board.scr'
        $script:includedBoard = $true
        Show-Spare
    }
    if (Test-Path -LiteralPath $savedBoard -PathType Leaf) {
        Add-Button 'Use the board file previously copied to this PC' 310 {
            $script:boardFile = $savedBoard
            $script:includedBoard = $false
            Show-Spare
        }
    }
    Add-Button 'Back' 478 { Show-Actions } 150
}

function Show-Spare {
    Show-Page '4. Insert the spare card' 'Remove your original card. Insert the spare microSD (8 GB or larger). Fresh install erases the spare and creates a Deck-only card.'
    Add-Button 'Scan for the spare card' 200 { Scan-Cards 'Fresh' }
    Add-Button 'Back' 478 { Show-BoardSources } 150
}

function Show-Games {
    $systems = @('psx','snes','nes','gb','gbc','megadrive','mastersystem','gamegear','sg1000')
    foreach ($system in $systems) {
        New-Item -ItemType Directory -Force -Path (Join-Path $games $system) | Out-Null
    }
    Show-Page '3. Add your games' 'Put your game files in the matching system folders, then choose the card to copy them to.'
    Add-Button 'Open games folder' 200 { Start-Process explorer.exe -ArgumentList ('"{0}"' -f $games) }
    Add-Button 'Choose the card' 255 { Scan-Cards 'AddGames' }
    Add-Button 'Back' 478 { Show-Actions } 150
}

function Scan-Cards([string]$Action) {
    $script:action = $Action
    Run-Task 'Scan' @{ ScanMode = $Action } 'Looking for SD cards...' {
        param($results)
        Show-Cards @($results)
    }
}

function Show-Cards($Cards) {
    $meaning = switch ($script:action) {
        'Fresh' { 'Select the spare card. This card will be erased.' }
        'ReadBoard' { 'Select the original card to copy its board file.' }
        default { 'Select the card you want to use.' }
    }
    Show-Page 'Choose the SD card' $meaning
    $list = New-Object Windows.Forms.ListBox
    $list.BackColor = [Drawing.SystemColors]::Window
    $list.ForeColor = [Drawing.SystemColors]::WindowText
    $list.SetBounds(28, 193, 620, 190)
    $list.DisplayMember = 'Display'
    foreach ($card in $Cards) { [void]$list.Items.Add($card) }
    $window.Controls.Add($list)
    $script:cardList = $list
    if ($list.Items.Count -eq 0) { Add-Label 'No matching card found. Insert or reinsert the card and scan again.' 387 35 }
    Add-Button 'Continue' 430 {
        if ($script:cardList.SelectedItem) {
            $script:selected = $script:cardList.SelectedItem
            Show-Confirmation
        }
    } 150 498
    $script:next = $window.Controls[$window.Controls.Count - 1]
    $script:next.Enabled = $false
    $list.Add_SelectedIndexChanged({ $script:next.Enabled = $null -ne $script:cardList.SelectedItem })
    Add-Button 'Scan again' 430 { Scan-Cards $script:action } 150
    Add-Button 'Back' 478 { Show-Actions } 150
}

function Show-Confirmation {
    $title = switch ($script:action) {
        'Update' { 'Confirm update' }
        'Fresh' { 'Confirm erase and install' }
        'ReadBoard' { 'Copy the board file' }
        'AddGames' { 'Confirm game copy' }
        'Logs' { 'Confirm log collection' }
        'Uninstall' { 'Confirm stock restore' }
    }
    $note = switch ($script:action) {
        'Fresh' {
            if ($script:selected.IsR36s) { 'This card already has an R36S layout. If it is your original or working card, go back. Type ERASE to confirm the spare.' }
            else { 'Everything on this spare card will be deleted. Type ERASE to confirm.' }
        }
        'Update' { 'This updates the system on the selected card and keeps your files.' }
        'Uninstall' { 'Restore the original boot files if this card has a stock backup.' }
        default { 'Check the selected card before starting.' }
    }
    Show-Page $title "$($script:selected.Display)`n$note"
    $script:eraseBox = $null
    $script:deleteBox = $null
    if ($script:action -eq 'Fresh') {
        $script:eraseBox = New-Object Windows.Forms.TextBox
        $script:eraseBox.BackColor = [Drawing.SystemColors]::Window
        $script:eraseBox.ForeColor = [Drawing.SystemColors]::WindowText
        $script:eraseBox.SetBounds(28, 214, 250, 35)
        $window.Controls.Add($script:eraseBox)
    }
    if ($script:action -eq 'Uninstall') {
        $script:deleteBox = New-Object Windows.Forms.CheckBox
        $script:deleteBox.Text = 'Also delete saved NZEUS files and settings'
        $script:deleteBox.SetBounds(28, 213, 590, 34)
        $window.Controls.Add($script:deleteBox)
    }
    Add-Button 'Start' 276 { Start-SelectedAction } 150
    if ($script:eraseBox) {
        $script:start = $window.Controls[$window.Controls.Count - 1]
        $script:start.Enabled = $false
        $script:eraseBox.Add_TextChanged({ $script:start.Enabled = $script:eraseBox.Text -ceq 'ERASE' })
    }
    Add-Button 'Back' 478 { Scan-Cards $script:action } 150
}

function Start-SelectedAction {
    $parameters = @{ Card = $script:selected }
    if ($script:deleteBox -and $script:deleteBox.Checked) {
        $answer = [Windows.Forms.MessageBox]::Show($window, 'Permanently delete your NZEUS files and settings?', 'Confirm deletion', 'YesNo', 'Warning', 'Button2')
        if ($answer -ne 'Yes') { return }
        $parameters.DeleteData = $true
    }
    switch ($script:action) {
        'Fresh' {
            if ($script:eraseBox.Text -cne 'ERASE') { return }
            $parameters.Path = $script:boardFile
            $parameters.IncludedBoard = $script:includedBoard
        }
        'ReadBoard' { $parameters.Path = $savedBoard }
        'AddGames' { $parameters.Path = $games }
        'Logs' { $parameters.Path = Join-Path $local ('Logs/' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff')) }
    }
    Run-Task $script:action $parameters 'Working. Leave the SD card connected until this finishes.' {
        param($results)
        $message = $results -join "`n"
        if ($script:action -eq 'ReadBoard' -and $message.StartsWith('Saved the console') -and
            $message -notmatch 'taken out before it was finished') {
            $script:boardFile = $savedBoard
            $script:includedBoard = $false
            Show-Spare
        } else {
            Show-Result 'Result' $message
        }
    }
}

function Show-Result([string]$Title, [string]$Message) {
    if ([string]::IsNullOrWhiteSpace($Message)) {
        $Title = 'Result unavailable'
        $Message = 'Setup returned no details. Check the card and installer logs before trying again. Do not repeat Fresh install to check an update.'
    }
    Show-Page $Title ''
    $details = New-Object Windows.Forms.TextBox
    $details.Multiline = $true
    $details.ReadOnly = $true
    $details.ScrollBars = 'Vertical'
    $details.BackColor = [Drawing.SystemColors]::Window
    $details.ForeColor = [Drawing.SystemColors]::WindowText
    $details.Text = $Message -replace '\r?\n', "`r`n"
    $details.SetBounds(28, 113, 620, 340)
    $window.Controls.Add($details)
    $details.BringToFront()
    Add-Button 'Back to actions' 478 { Show-Actions } 180
}

# Card work runs on a separate PowerShell runspace so the window remains responsive.
$timer = New-Object Windows.Forms.Timer
$timer.Interval = 180
$timer.Add_Tick({
    if (-not $script:pending.Result.IsCompleted) { return }
    $timer.Stop()
    $task = $script:pending
    $script:pending = $null
    try {
        $result = @($task.Runner.EndInvoke($task.Result))
        if ($task.Runner.Streams.Error.Count) { throw $task.Runner.Streams.Error[0] }
        & $task.Completed $result
    } catch { Show-Result 'Could not finish' $_.Exception.Message }
    finally { $task.Runner.Dispose() }
})

function Run-Task([string]$Action, [hashtable]$Parameters, [string]$Message, [scriptblock]$Completed) {
    Show-Page 'Please wait' $Message
    $progress = New-Object Windows.Forms.ProgressBar
    $progress.Style = 'Marquee'
    $progress.SetBounds(28, 191, 620, 22)
    $window.Controls.Add($progress)
    $runner = [PowerShell]::Create()
    try {
        [void]$runner.AddCommand($actions).AddParameters($Parameters)
        [void]$runner.AddParameter('Action', $Action).AddParameter('Board', $script:board).AddParameter('Release', $script:release)
        $script:pending = @{ Runner = $runner; Result = $runner.BeginInvoke(); Completed = $Completed }
        $timer.Start()
    } catch {
        $runner.Dispose()
        Show-Result 'Could not start' $_.Exception.Message
    }
}

$window.Add_FormClosing({ param($sender, $event) if ($script:pending) { $event.Cancel = $true } })
Show-Chips
if ($SmokeTest) {
    if ($window.Controls.Text -notcontains 'HiChip E3100  |  HC16E3100V20' -or
        $window.Controls.Text -notcontains 'Rockchip RK3326  |  R36S-V12 / XRE3326W') { throw 'Chip screen is incomplete' }
    Select-Board 'HiChip'
    foreach ($button in @('Update existing NZEUS card','Fresh install on a spare card','Add games','Collect logs','Restore stock / uninstall')) {
        if ($window.Controls.Text -notcontains $button) { throw "Missing HiChip action $button" }
    }
    $script:action = 'Fresh'
    $script:selected = @{ Display = 'Disk 77 | Simulated SD | 16 GB'; IsR36s = $true }
    Show-Confirmation
    if ($script:start.Enabled) { throw 'Fresh install needs erase confirmation' }
    $script:eraseBox.Text = 'NO'
    if ($script:start.Enabled) { throw 'Invalid erase confirmation' }
    $script:eraseBox.Text = 'ERASE'
    if (-not $script:start.Enabled) { throw 'Correct erase confirmation was not recognized' }
    Select-Board 'Rockchip'
    foreach ($button in @('Update existing NZEUS card','Fresh install on a spare card','Open Windows installer logs')) {
        if ($window.Controls.Text -notcontains $button) { throw "Missing Rockchip action $button" }
    }
    foreach ($title in @('Result','Could not finish')) {
        Show-Result $title "First line`nSecond line"
        $box = $window.Controls[0]
        if ($box -isnot [Windows.Forms.TextBox] -or $box.Lines.Count -ne 2 -or
            $box.Lines[0] -cne 'First line' -or $box.ForeColor.ToArgb() -eq $box.BackColor.ToArgb()) {
            throw 'Setup result is missing or unreadable'
        }
        foreach ($other in $window.Controls) {
            if ($other -ne $box -and $box.Bounds.IntersectsWith($other.Bounds)) {
                throw 'A control overlaps the result'
            }
        }
    }
    Show-Result 'Result' '   '
    if ($window.Controls.Text -notcontains 'Result unavailable' -or
        $window.Controls[0].Text -notlike 'Setup returned no details*') { throw 'Missing empty-result warning' }
    $window.Dispose()
    'Both chip menus, erase confirmation, result, error and empty-result screens passed with no disk access.'
} else {
    [void]$window.ShowDialog()
    $window.Dispose()
}
$timer.Dispose()
