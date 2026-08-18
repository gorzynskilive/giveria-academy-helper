$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$Compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'

if (-not (Test-Path -LiteralPath $Compiler)) {
    throw 'Nie znaleziono kompilatora .NET Framework csc.exe.'
}

& $Compiler /nologo /target:winexe /platform:anycpu /optimize+ `
    /reference:System.dll `
    /reference:System.Drawing.dll `
    /reference:System.Windows.Forms.dll `
    "/out:$Root\GiveriaAcademyHelper.exe" `
    "$Root\src\GiveriaHelperLauncher.cs"

if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Write-Host 'Zbudowano GiveriaAcademyHelper.exe' -ForegroundColor Green
