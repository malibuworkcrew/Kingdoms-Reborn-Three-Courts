[CmdletBinding()]
param([string]$Preview,[switch]$ShowHost)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
Add-Type -Path "$PSScriptRoot\Courts.cs"
$window=[Windows.Markup.XamlReader]::Parse([IO.File]::ReadAllText("$PSScriptRoot\Window.xaml"))
foreach($name in ('Status','Go','Roster','Host','Cards','Players','Saves','Wild','Payout','Choice','Details','TabRoster','TabHost','Refresh')){
    Set-Variable -Name "c$name" -Value $window.FindName($name)
}
$game=Join-Path $env:LOCALAPPDATA 'PunCity\Saved'
$profile=Join-Path $game 'PlayerInfo.dat'
$root=Join-Path $game 'GameSaves'
$state=@{Id=-1;Page='';Meta=$null;Active=$null}
$labels=@('Brewing','Trade and oil','Timber and winter','Luxury goods','Agriculture','Research','Caravan cities','Forest settlements','River delta artisans')
$details=@(
    'The original classic economy with beer requirements and higher tool consumption.',
    'Keep the original Emirates. Lower trade fees, reduced timber yield and no court reward.',
    'Keep the original Norsemen. Cold resistance and extra timber without a court reward.',
    'Keep the original Shogunate with its luxury production bonus and no court reward.',
    'The original Tlatoa consume less food and face higher trading infrastructure costs.',
    'The Duchies research faster and can grow potatoes.',
    'Uses Emirates rules. Begin with a Trading Post and 350 coins, or 455 with Live a Little.',
    'Uses Norsemen rules. Begin with a Forester, an Industry Wild Card and a Wood Crate. Live a Little adds a second crate.',
    'Uses Shogunate rules. Begin with a Sustainability Book and two Food Wild Cards, or three with Live a Little.'
)
$tiles=@{}
function Set-Selection([int]$Id){
    $state.Id=$Id
    $cChoice.Text=[Courts]::Names[$Id]
    $cDetails.Text=$details[$Id]
    $cGo.IsEnabled=[IO.File]::Exists($profile)
}
foreach($i in 5,1,2,3,4,0,6,7,8) {
    $rb=New-Object Windows.Controls.RadioButton
    $rb.Tag=$i; $rb.GroupName='Faction'
    $rb.Background=if($i -ge 6){@('#8E4025','#205D72','#1F624C')[$i-6]}else{'#354E59'}
    $contents=New-Object Windows.Controls.StackPanel
    $title=New-Object Windows.Controls.TextBlock
    $title.FontFamily='Georgia';$title.FontSize=21;$title.Foreground='#FFFCF0'
    $title.Text=[Courts]::Names[$i]
    $sub=New-Object Windows.Controls.TextBlock
    $sub.Margin='0,5,0,0';$sub.FontSize=13;$sub.Foreground='#F2E9D7'
    $sub.Text=('{0:00}   /   {1}' -f ($tiles.Count+1),$labels[$i])
    [void]$contents.Children.Add($title);[void]$contents.Children.Add($sub)
    $rb.Content=$contents
    $rb.Add_Checked({param($sender,$evt) Set-Selection $sender.Tag})
    $tiles[$i]=$rb
    [void]$cCards.Children.Add($rb)
}
function Show-Rewards {
    if($cWild.IsChecked) {
        $cPayout.Text="Sogdians     455 coins and a Trading Post~Karelians     Forester, 2 Wood Crates and an Industry Wild Card~Nanyue        3 Food Wild Cards and a Sustainability Book".Replace('~',[char]10)
    } else {
        $cPayout.Text="Sogdians     350 coins and a Trading Post~Karelians     Forester, 1 Wood Crate and an Industry Wild Card~Nanyue        2 Food Wild Cards and a Sustainability Book".Replace('~',[char]10)
    }
}
function Read-Players {
    $cPlayers.Children.Clear();$cGo.IsEnabled=$false
    $state.Active=$null;$state.Meta=$null
    if(!$cSaves.SelectedItem){return}
    try{
        $dir=$cSaves.SelectedItem.Path
        $state.Meta=[IO.File]::ReadAllBytes("$dir\MetaData.dat")
        $state.Active=$dir
        $owners=[Courts]::Owners($dir)
        foreach($owner in $owners){
            $box=New-Object Windows.Controls.CheckBox
            $box.Tag=$owner.id;$box.FontSize=16;$box.Foreground='#163543';$box.Margin='2,7,0,7'
            $box.VerticalContentAlignment='Center'
            $box.Content=('{0}     /     {1}   to   {2}' -f $owner.name,[Courts]::Names[$owner.faction],[Courts]::Names[5+$owner.faction])
            $box.IsChecked=$owner.eligible
            [void]$cPlayers.Children.Add($box)
        }
        $cGo.IsEnabled=($owners.Length -gt 0)
        $cStatus.Text='Check the assignments before creating your copy. The original save stays in place.'
    }catch{$cStatus.Text=$_.Exception.GetBaseException().Message}
}
function Read-Saves {
    $cSaves.Items.Clear();$cPlayers.Children.Clear();$state.Active=$null;$cGo.IsEnabled=$false
    if([IO.Directory]::Exists($root)){
        foreach($d in Get-ChildItem -LiteralPath $root -Directory | Sort-Object LastWriteTime -Descending){
            try{
                if(([Courts]::Owners($d.FullName)).Length -gt 0){
                    $item=[pscustomobject]@{Label=($d.LastWriteTime.ToString('MMM d, h:mm tt')+'     /     '+[Courts]::Title($d.FullName));Path=$d.FullName}
                    [void]$cSaves.Items.Add($item)
                }
            } catch {continue}
        }
    }
    if($cSaves.Items.Count){ $cSaves.SelectedIndex=0 }
    else{$cStatus.Text='No matching saves. Found a town using Emirates, Norsemen or Shogunate rules, save and exit.'}
}
function Show-Page([string]$page) {
    $state.Page=$page
    if($page -eq 'Roster'){
        $cHost.Visibility='Collapsed'; $cRoster.Visibility='Visible'
        $cTabRoster.Background='#996024';$cTabHost.Background='#1A424F'
        $cGo.Content='Save choice'
        $cStatus.Text='Saving updates your local lobby profile and keeps a backup.'
        $id=6
        try { $id=[Courts]::Current($profile); if($id -gt 8){$id=6} } catch {$cStatus.Text='Open the game, choose a faction, confirm it and exit to create a supported profile.'}
        $tiles[$id].IsChecked=$true
        Set-Selection $id
    }else{
        $cHost.Visibility='Visible';$cRoster.Visibility='Collapsed'
        $cTabRoster.Background='#1A424F';$cTabHost.Background='#996024'
        $cGo.Content='Create save copy'
        Show-Rewards
        Read-Saves
    }
}
$cGo.Add_Click({
    try{
        $cGo.IsEnabled=$false
        if($state.Page -eq 'Roster'){
            $msg=[Courts]::SetProfile($profile,$state.Id)
            $cStatus.Text=([Courts]::Names[$state.Id]+' selected. '+$msg+' Start the game through Steam.')
            $cGo.IsEnabled=$true
        } else {
            [int[]]$seats=@(foreach($box in $cPlayers.Children){if($box.IsChecked){$box.Tag}})
            if(!$seats.Length){throw 'Check at least one town to receive a court bonus.'}
            $result=[Courts]::Run($state.Active,$null,$false,[bool]$cWild.IsChecked,$seats,$state.Meta)
            $cStatus.Text=$result.Split([char]10)[0]+'. Load that save in the game.'
            [void][Windows.MessageBox]::Show($window,$result,'Load your new save')
        }
    }catch{$cGo.IsEnabled=$true; $cStatus.Text=$_.Exception.GetBaseException().Message}
})
$cTabRoster.Add_Click({Show-Page 'Roster'})
$cTabHost.Add_Click({Show-Page 'Host'})
$cRefresh.Add_Click({Read-Saves})
$cSaves.Add_SelectionChanged({Read-Players})
$cWild.Add_Click({Show-Rewards})
if($ShowHost){Show-Page 'Host'}else{Show-Page 'Roster'}
if($Preview){
    $view=$window.Content
    $size=New-Object Windows.Size(868,663)
    $view.Measure($size);$view.Arrange([Windows.Rect]::new($size));$view.UpdateLayout()
    $target=[Windows.Media.Imaging.RenderTargetBitmap]::new(868,663,96,96,[Windows.Media.PixelFormats]::Pbgra32)
    $target.Render($view)
    $enc=[Windows.Media.Imaging.PngBitmapEncoder]::new()
    $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($target))
    $stream=[IO.File]::Open($Preview,[IO.FileMode]::CreateNew)
    try{$enc.Save($stream)}finally{$stream.Dispose()}
}else{[void]$window.ShowDialog()}
