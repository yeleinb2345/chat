[CmdletBinding()]
param([string]$ServerUrl='http://127.0.0.1:8800',[switch]$IsolatedWrite)
$ErrorActionPreference='Stop';$dest=Join-Path ([IO.Path]::GetTempPath()) ('shore-qa-'+[Guid]::NewGuid().ToString('N'));[void][IO.Directory]::CreateDirectory($dest)
$csc=Join-Path $env:windir 'Microsoft.NET\Framework64\v4.0.30319\csc.exe';if(!(Test-Path $csc)){$csc=Join-Path $env:windir 'Microsoft.NET\Framework\v4.0.30319\csc.exe'}
$stub=Join-Path $dest 'DefaultServer.cs';[IO.File]::WriteAllText($stub,'namespace Shore{internal static class DefaultServer{internal const string Value="http://127.0.0.1:8800";}}')
$exe=Join-Path $dest 'test-native.exe'
try{
 & $csc /nologo /target:exe /main:Shore.Integration /codepage:65001 "/out:$exe" /r:System.dll /r:System.Core.dll /r:System.Drawing.dll /r:System.Windows.Forms.dll /r:System.Web.Extensions.dll /r:System.Net.Http.dll (Join-Path $PSScriptRoot 'Desktop.cs') (Join-Path $PSScriptRoot 'Program.cs') (Join-Path $PSScriptRoot 'CloudPane.cs') (Join-Path $PSScriptRoot 'Transport.cs') (Join-Path $PSScriptRoot 'CloudTests.cs') (Join-Path $PSScriptRoot 'IntegrationTest.cs') $stub
 if($LASTEXITCODE -ne 0){throw 'Test build failed.'};if($IsolatedWrite){& $exe $ServerUrl --isolated-write}else{& $exe $ServerUrl};if($LASTEXITCODE -ne 0){throw "Integration tests exited $LASTEXITCODE"}
}finally{foreach($p in @($exe,$stub)){if(Test-Path -LiteralPath $p){Remove-Item -LiteralPath $p}};if((Get-ChildItem -LiteralPath $dest -Force|Measure-Object).Count -eq 0){Remove-Item -LiteralPath $dest}}
