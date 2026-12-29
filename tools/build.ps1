# Rebuilds questions.js and img/ from the official data.gov.il files (ASCII only: PowerShell 5.1).
param([Parameter(Mandatory)][string]$SourceDir)  # folder holding fr.xlsx and he.xlsx
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$root = Split-Path $PSScriptRoot -Parent
$imgDir = Join-Path $root 'img'
New-Item -ItemType Directory -Force $imgDir | Out-Null

function Read-Sheet($path) {
  $zip = [IO.Compression.ZipFile]::OpenRead($path)
  try {
    $docs = foreach ($n in 'xl/sharedStrings.xml', 'xl/worksheets/sheet1.xml') {
      $r = New-Object IO.StreamReader($zip.GetEntry($n).Open(), [Text.Encoding]::UTF8)
      $d = New-Object Xml.XmlDocument; $d.PreserveWhitespace = $true; $d.LoadXml($r.ReadToEnd()); $r.Close(); $d
    }
  } finally { $zip.Dispose() }
  $strings = New-Object Collections.Generic.List[string]
  foreach ($si in $docs[0].DocumentElement.ChildNodes) { if ($si.LocalName -eq 'si') { $strings.Add($si.InnerText) } }
  $head = $null
  foreach ($row in $docs[1].GetElementsByTagName('row')) {
    $cells = @{}
    foreach ($c in $row.ChildNodes) {
      if ($c.LocalName -ne 'c') { continue }
      $v = $c.InnerText
      if ($c.GetAttribute('t') -eq 's') { $v = $strings[[int]$v] }
      $cells[($c.GetAttribute('r') -replace '\d', '')] = $v
    }
    if (-not $head) { $head = $cells; continue }
    $o = @{}
    foreach ($k in $cells.Keys) { if ($head[$k]) { $o[$head[$k]] = $cells[$k] } }
    $o
  }
}

function Format-Text($s) {
  $s = [Net.WebUtility]::HtmlDecode(($s -replace '<[^>]+>', ' '))
  ($s -replace '[\s\u00A0]+', ' ').Trim()
}

function ConvertTo-Question($row) {
  $t = Format-Text $row['title2']
  if ($t -notmatch '^(\d+)\.\s*(.*)$') { Write-Warning "bad title: $t"; return }
  $id = $Matches[1].PadLeft(4, '0'); $q = $Matches[2]
  $d = $row['description4']
  $answers = @(); $correct = @()
  foreach ($m in [regex]::Matches($d, '(?s)<li>(.*?)</li>')) {
    if ($m.Groups[1].Value -match 'correctAnswer') { $correct += $answers.Count }
    $answers += (Format-Text $m.Groups[1].Value)
  }
  $img = ''
  if ($d -match '<img[^>]*src="([^"]+)"') { $img = $Matches[1] }
  $lic = @([regex]::Matches($d, '\u00AB(.+?)\u00BB') | ForEach-Object { $_.Groups[1].Value.Trim().Replace([string][char]0x412, 'B') } | Select-Object -Unique)
  $lic = @($lic | Where-Object { $_ -in 'B', 'A', '1', 'C1', 'C', 'D' })
  $cat = Format-Text $row['category']
  # The source file double-encodes accents in category names.
  if ($cat.Contains([string][char]0xC3)) { $cat = [Text.Encoding]::UTF8.GetString([Text.Encoding]::GetEncoding(1252).GetBytes($cat)) }
  [pscustomobject]@{ id = $id; q = $q; a = $answers; c = $correct; img = $img; lic = $lic; cat = $cat }
}

$he = @{}
foreach ($r in Read-Sheet (Join-Path $SourceDir 'he.xlsx')) { $x = ConvertTo-Question $r; if ($x) { $he[$x.id] = $x } }

$seen = @{}; $out = @(); $noHe = 0; $imgDiff = @(); $licDiff = 0; $pairs = @{}
foreach ($r in Read-Sheet (Join-Path $SourceDir 'fr.xlsx')) {
  $x = ConvertTo-Question $r
  if (-not $x) { continue }
  if ($seen[$x.id]) { Write-Warning "duplicate $($x.id)"; continue }
  $seen[$x.id] = $true
  if ($x.a.Count -ne 4 -or $x.c.Count -ne 1 -or ($x.a -contains '') -or -not $x.q) { Write-Warning "malformed $($x.id): answers=$($x.a.Count) correct=$($x.c.Count)" }
  $file = ''
  if ($x.img) {
    $file = ($x.img -split '/')[-1]
    $dest = Join-Path $imgDir $file
    if (-not (Test-Path $dest)) {
      try {
        $resp = Invoke-WebRequest $x.img -UseBasicParsing -TimeoutSec 40 -UserAgent 'Mozilla/5.0'
        if ("$($resp.Headers['Content-Type'])" -notlike 'image/*') { throw 'not an image' }
        [IO.File]::WriteAllBytes($dest, $resp.Content)
      } catch { Write-Warning "image failed $($x.id) $($x.img): $($_.Exception.Message)" }
    }
  }
  $h = $he[$x.id]
  $o = [ordered]@{ id = $x.id; cat = $x.cat; q = $x.q; a = @($x.a); c = $x.c[0]; lic = @($x.lic); img = $file }
  if ($h) {
    $o.hq = $h.q
    if ($h.c.Count -eq 1) { $o.ha = $h.a[$h.c[0]] }
    $hf = if ($h.img) { ($h.img -split '/')[-1] } else { '' }
    if (($hf -replace '\D') -ne ($file -replace '\D')) { $imgDiff += $x.id }
    if ((($h.lic | Sort-Object) -join ',') -ne (($x.lic | Sort-Object) -join ',')) { $licDiff++ }
    $pairs["$($x.cat) / $($h.cat)"]++
  } else { $noHe++ }
  $out += [pscustomobject]$o
}
$json = ConvertTo-Json @($out) -Depth 5 -Compress
[IO.File]::WriteAllText((Join-Path $root 'questions.js'), "window.QUESTIONS=$json;", (New-Object Text.UTF8Encoding $false))

"questions: $($out.Count); without Hebrew: $noHe; image differs from Hebrew: $($imgDiff.Count) [$($imgDiff -join ' ')]; licence differs: $licDiff"
$pairs.GetEnumerator() | ForEach-Object { "  $($_.Value)  $($_.Key)" }
$out | ForEach-Object { $_.lic } | Group-Object | ForEach-Object { "  licence $($_.Name): $($_.Count)" }
"no licence: $(@($out | Where-Object { $_.lic.Count -eq 0 }).Count)"
"images on disk: $((Get-ChildItem $imgDir).Count)"
