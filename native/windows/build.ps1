[CmdletBinding()]
param([switch]$NoPreset,[string]$ServerUrl='',[string]$OutputDir=(Join-Path $PSScriptRoot 'dist'))
$ErrorActionPreference='Stop'
if($NoPreset -and ![string]::IsNullOrEmpty($ServerUrl)){throw 'Choose only -NoPreset or -ServerUrl.'}
$u=''
if(!$NoPreset -and ![string]::IsNullOrEmpty($ServerUrl)){
$u=$null
if(-not [Uri]::TryCreate($ServerUrl,[UriKind]::Absolute,[ref]$u) -or ($ServerUrl -match '[^a-zA-Z0-9._:\[\]/%-]') -or $u.AbsolutePath -ne '/' -or $u.Query -or $u.Fragment -or $u.UserInfo -or ($u.Scheme -ne 'https' -and -not($u.Scheme -eq 'http' -and $u.Host -in @('localhost','127.0.0.1','[::1]')))){throw 'Use an HTTPS server root (only loopback may use HTTP).'}
$u=$u.GetLeftPart([UriPartial]::Authority)
}
$out=[IO.Path]::GetFullPath($OutputDir); [void][IO.Directory]::CreateDirectory($out)
$csc=@("$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe","$env:WINDIR\Microsoft.NET\Framework\v4.0.30319\csc.exe")|Where-Object{Test-Path -LiteralPath $_}|Select-Object -First 1
if(-not $csc){throw 'Windows .NET Framework 4.8 C# compiler is required.'}
$tmp=Join-Path ([IO.Path]::GetTempPath()) ('shore-native-'+[Guid]::NewGuid().ToString('N')+'.cs')
try{
 [IO.File]::WriteAllText($tmp,('namespace Shore {internal static class DefaultServer {internal const string Value="'+$u+'";}}'))
 $exe=Join-Path $out 'SignalShore.exe'
 & $csc /nologo /target:winexe /platform:anycpu /optimize+ /codepage:65001 "/out:$exe" "/win32icon:$(Join-Path $PSScriptRoot 'shore.ico')" /reference:System.dll /reference:System.Core.dll /reference:System.Drawing.dll /reference:System.Windows.Forms.dll /reference:System.Web.Extensions.dll /reference:System.Net.Http.dll (Join-Path $PSScriptRoot 'Transport.cs') (Join-Path $PSScriptRoot 'CloudPane.cs') (Join-Path $PSScriptRoot 'Desktop.cs') (Join-Path $PSScriptRoot 'Program.cs') $tmp
 if($LASTEXITCODE -ne 0){throw "Compilation failed ($LASTEXITCODE)"}
 Get-Item -LiteralPath $exe|Select-Object FullName,Length
 Get-FileHash -LiteralPath $exe -Algorithm SHA256
}finally{if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp}}
