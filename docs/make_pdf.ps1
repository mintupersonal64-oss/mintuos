# make_pdf.ps1 - renders docs\guide.html to docs\mintuOS_Guide.pdf with Microsoft Edge (headless)
#   .\mintuOS\docs\make_pdf.ps1
$ErrorActionPreference = 'Stop'
$docs = $PSScriptRoot
$root = Split-Path $docs -Parent
$art  = Join-Path $root 'shared\includes.chroot\usr\share\mintuos'
$edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $edge) { throw 'Microsoft Edge not found' }

function DataUri($file) { 'data:image/svg+xml;base64,' + [Convert]::ToBase64String([IO.File]::ReadAllBytes($file)) }
$html = [IO.File]::ReadAllText((Join-Path $docs 'guide.html'))
$html = $html.Replace('{{WALL}}', (DataUri (Join-Path $art 'wallpaper.svg')))
$html = $html.Replace('{{LOGO}}', (DataUri (Join-Path $art 'logo.svg')))
$html = $html.Replace('{{DATE}}', (Get-Date -Format 'd MMMM yyyy'))

$tmp = Join-Path $env:TEMP 'mintuos_guide_render.html'
[IO.File]::WriteAllText($tmp, $html, (New-Object Text.UTF8Encoding($false)))
$pdf = Join-Path $docs 'mintuOS_Guide.pdf'
if (Test-Path $pdf) { Remove-Item $pdf -Force }
$prof = Join-Path $env:TEMP 'mintuos_edge_profile'
$p = Start-Process -FilePath $edge -WindowStyle Hidden -PassThru -ArgumentList @('--headless=new', '--disable-gpu', '--no-pdf-header-footer',
  "--user-data-dir=`"$prof`"", "--print-to-pdf=`"$pdf`"", ('"file:///' + $tmp.Replace('\', '/') + '"'))
if (-not $p.WaitForExit(120000)) { try { $p.Kill() } catch {} }
for ($i = 0; $i -lt 60 -and -not (Test-Path $pdf); $i++) { Start-Sleep -Milliseconds 500 }
Remove-Item $tmp -Force -ErrorAction SilentlyContinue
if (-not (Test-Path $pdf)) { throw 'PDF was not created' }
"{0}  {1:N0} KB" -f $pdf, ((Get-Item $pdf).Length / 1KB)
