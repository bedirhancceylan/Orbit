# rehearse.ps1 -From TAG
# Updates an older Orbit from inside the app on a disposable GitHub Windows
# computer. It clicks what a person would click and records the screen.
param([Parameter(Mandatory)][ValidatePattern('^orbit-mac-\d+$')][string]$From)
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or -not $env:ORBIT_REHEARSAL){throw 'Only for a disposable GitHub computer.'}
Add-Type -AssemblyName System.Windows.Forms,System.Drawing,System.IO.Compression.FileSystem
Add-Type -ReferencedAssemblies System.Drawing,System.Drawing.Common,System.Drawing.Primitives,System.Runtime.InteropServices @'
using System;using System.Drawing;using System.Drawing.Imaging;using System.Runtime.InteropServices;
public static class Hand{
    [DllImport("user32.dll")] static extern bool SetCursorPos(int x,int y);
    [DllImport("user32.dll")] static extern void mouse_event(uint flags,uint x,uint y,uint data,UIntPtr extra);
    public static void Move(int x,int y){SetCursorPos(x,y);}
    public static void Button(bool down){mouse_event(down?2u:4u,0,0,0,UIntPtr.Zero);}
    /// Left, top, right, bottom and number of the pixels of one color inside an area.
    public static int[] Find(Bitmap image,int rgb,Rectangle area){
        int left=int.MaxValue,top=int.MaxValue,right=-1,bottom=-1,count=0;
        var data=image.LockBits(area,ImageLockMode.ReadOnly,PixelFormat.Format32bppRgb);
        for(int y=0;y<area.Height;y++)for(int x=0;x<area.Width;x++)
            if((Marshal.ReadInt32(data.Scan0,y*data.Stride+x*4)&0xffffff)==rgb){
                count++;left=Math.Min(left,x);right=Math.Max(right,x);top=Math.Min(top,y);bottom=Math.Max(bottom,y);
            }
        image.UnlockBits(data);
        return count==0?null:new[]{left+area.X,top+area.Y,right+area.X,bottom+area.Y,count};
    }
}
'@
$out=$env:ORBIT_REHEARSAL;New-Item -ItemType Directory -Force $out|Out-Null
$work=Join-Path $env:RUNNER_TEMP 'rehearsal-work';New-Item -ItemType Directory $work|Out-Null
$root=Join-Path $env:USERPROFILE 'OrbitRehearsal';New-Item -ItemType Directory $root|Out-Null
$data=Join-Path $env:LOCALAPPDATA 'Orbit'
$app=Join-Path $root 'Orbit';$jar=Join-Path $app 'app\Orbit.jar'
$java=Join-Path $env:JAVA_HOME_21_X64 'bin'
$screen=[Windows.Forms.Screen]::PrimaryScreen.Bounds
$script:failed=0
function Click($x,$y){[Hand]::Move($x,$y);Start-Sleep -Milliseconds 200;[Hand]::Button($true);Start-Sleep -Milliseconds 80;[Hand]::Button($false)}
function Check($right,$text){if($right){"PASS $text"}else{"FAIL $text";$script:failed++}}
function Shot($name){
    $image=[Drawing.Bitmap]::new($screen.Width,$screen.Height,[Drawing.Imaging.PixelFormat]::Format32bppRgb)
    $canvas=[Drawing.Graphics]::FromImage($image);$canvas.CopyFromScreen(0,0,0,0,$image.Size);$canvas.Dispose()
    if($name){$image.Save((Join-Path $out "$name.png"))}
    $image
}
function Build{
    try{
        $zip=[IO.Compression.ZipFile]::OpenRead($jar)
        try{$reader=[IO.StreamReader]::new($zip.GetEntry('META-INF/orbit-update.properties').Open());([regex]'(?m)^build=(\d+)').Match($reader.ReadToEnd()).Groups[1].Value}finally{$zip.Dispose()}
    }catch{'moving'}
}
# The mint button of the notice stands in the corner beside the clock.
function Offer($name){
    $image=Shot $name
    $corner=[Drawing.Rectangle]::new($screen.Width-372,$screen.Height-420,372,420)
    # Builds up to 137 use the first of these two greens.
    try{foreach($mint in 0x91f5d2,0x7df1d5){$found=[Hand]::Find($image,$mint,$corner);if($found -and $found[4] -gt 400){return ,$found}}}finally{$image.Dispose()}
}
function Profile($jarFile,$folder){
    # Read a copy, the running Orbit holds the workspace.
    $copy=Join-Path $work $folder;New-Item -ItemType Directory $copy|Out-Null
    Copy-Item (Join-Path $data 'workspace.properties'),(Join-Path $data 'focus-history.tsv') $copy
    $classes=Join-Path $work "$folder-classes"
    & "$java\javac.exe" -encoding UTF-8 -cp $jarFile -d $classes (Join-Path $PSScriptRoot 'Profile.java') 2>&1|Out-Null
    & "$java\java.exe" '-Dfile.encoding=UTF-8' '-Dstdout.encoding=UTF-8' -cp "$classes;$jarFile" orbit.Profile dump $copy
}

$site='https://github.com/bedirhancceylan/Orbit/releases'
Invoke-WebRequest "$site/download/$From/Orbit-Windows.zip" -OutFile "$work\old.zip"
Expand-Archive "$work\old.zip" $root
$newest=([regex]'orbit-mac-(\d+)').Match((Invoke-WebRequest "$site/latest" -MaximumRedirection 5).BaseResponse.RequestMessage.RequestUri.AbsoluteUri).Groups[1].Value
$first=Build
"$([Environment]::OSVersion.VersionString), $($screen.Width)x$($screen.Height), build $first, newest release $newest"
Copy-Item $jar "$work\old.jar"
& "$java\javac.exe" -encoding UTF-8 -cp $jar -d "$work\seed" (Join-Path $PSScriptRoot 'Profile.java')
& "$java\java.exe" -cp "$work\seed;$jar" orbit.Profile seed $data
# This computer belongs to nobody, so it stays out of the count of active installations.
Set-Content (Join-Path $data 'active-count.txt') 'off'
# This build ran here before. Otherwise its greeting stands where the notice would appear.
Set-Content (Join-Path $data 'last-build') $first -NoNewline

Start-Process (Join-Path $app 'Orbit.exe')
$offer=$null
foreach($n in 1..15){Start-Sleep 2;$offer=Offer $null;if($offer){break}}
$offer=Offer '01-offer'
Check ($null -ne $offer) 'the notice appears in the corner'
if($offer){
    "button $($offer -join ' ')"
    $before=Profile "$work\old.jar" 'before'
    Click (($offer[0]+$offer[2])/2) (($offer[1]+$offer[3])/2)
    $start=Get-Date;$asked=$false;$gap=0
    foreach($n in 1..60){
        Start-Sleep 1
        $build=Build;$running=@(Get-Process Orbit -ErrorAction SilentlyContinue).Count
        if(Get-Process consent -ErrorAction SilentlyContinue){$asked=$true}
        "$([int]((Get-Date)-$start).TotalSeconds) s, build $build, Orbit $running, helpers $(@(Get-Process javaw -ErrorAction SilentlyContinue).Count)"|Add-Content "$out\timeline.txt"
        if($n%4 -eq 1){(Shot ('02-update-{0:d3}' -f $n)).Dispose()}
        if($build -eq $newest -and $running){if(++$gap -gt 8){break}}
    }
    Get-Content "$out\timeline.txt"|Select-Object -First 3
    "...";Get-Content "$out\timeline.txt"|Select-Object -Last 3
    Check ((Build) -eq $newest) 'the newest release is installed'
    Check (-not $asked) 'no question for administrator rights'
    Check (@(Get-Process Orbit -ErrorAction SilentlyContinue).Count -gt 0) 'Orbit opened again by itself'
    Start-Sleep 8
    Check ($null -eq (Offer '03-after')) 'the same version is not offered again'
    $after=Profile $jar 'after'
    $before|Set-Content "$out\before.txt" -Encoding utf8;$after|Set-Content "$out\after.txt" -Encoding utf8
    $lost=@($before|Where-Object{$_ -notin $after})
    "$(@($before).Count) lines of the workspace before, $(@($after).Count) after"
    $lost|ForEach-Object{"CHANGED $_"}
    Check ($lost.Count -eq 0 -and @($before).Count -gt 10) 'cards, places, counters, notes and history are the same'
    Get-Process Orbit|ForEach-Object{$_.CloseMainWindow()|Out-Null};Start-Sleep 2;Get-Process Orbit -ErrorAction SilentlyContinue|Stop-Process
    Start-Sleep 3;Start-Process (Join-Path $app 'Orbit.exe');Start-Sleep 16
    Check ($null -eq (Offer '04-restart')) 'nor after a new start'
    Get-ChildItem $root -Force|ForEach-Object{"left in the folder: $($_.Name)"}
}
"RESULT from $From, now build $(Build), failed $script:failed"|Tee-Object "$out\result.txt"
exit $script:failed
