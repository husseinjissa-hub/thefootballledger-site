$ErrorActionPreference = 'Stop'
# Repo root: GitHub Actions sets GITHUB_WORKSPACE; locally, fall back to the dev path.
$site = if ($env:GITHUB_WORKSPACE) { $env:GITHUB_WORKSPACE } else { 'C:\Users\husse\Documents\Claude\Projects\The Football Ledger\builds\2026-06-05\thefootballledger-site' }
$histDir = Join-Path $site 'data\hist'
New-Item -ItemType Directory -Force -Path $histDir | Out-Null
$j = Get-Content "$site\content\exchange.json" -Raw -Encoding UTF8 | ConvertFrom-Json
$ua = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120 Safari/537.36'

$stocks = @()
foreach ($r in $j.constituents) { if ($r.tradable) { $stocks += [pscustomobject]@{ slug=$r.slug; sym=$r.providerSymbol; cur=$r.currency; ticker=$r.ticker; bench=$false } } }
$bmap = @{ 'sp-500'='^GSPC'; 'ftse-100'='^FTSE'; 'eur-usd'='EURUSD=X' }
$benches = @()
foreach ($r in $j.benchmarks) { if ($bmap[$r.slug]) { $benches += [pscustomobject]@{ slug=$r.slug; sym=$bmap[$r.slug]; cur='USD'; ticker=$r.ticker; bench=$true } } }
$all = $stocks + $benches

function Get-Series([string]$sym, [string]$interval, [string]$range) {
  $u = "https://query1.finance.yahoo.com/v8/finance/chart/$([uri]::EscapeDataString($sym))?interval=$interval&range=$range"
  $resp = Invoke-RestMethod -Uri $u -Headers @{ 'User-Agent'=$ua } -TimeoutSec 25
  $res = $resp.chart.result[0]
  $c = $res.indicators.quote[0].close; $ts = $res.timestamp
  $out = New-Object System.Collections.Generic.List[object]
  for ($i=0; $i -lt $c.Count; $i++) { if ($null -ne $c[$i]) { $out.Add([pscustomobject]@{ t=[int64]$ts[$i]; c=[double]$c[$i] }) } }
  return $out
}
function Rets($series) { # arithmetic returns between consecutive closes
  $r = New-Object System.Collections.Generic.List[double]
  for ($i=1; $i -lt $series.Count; $i++) { $p=$series[$i-1].c; if ($p -ne 0) { $r.Add(($series[$i].c/$p)-1) } else { $r.Add(0) } }
  return $r
}
function Std($a) { if ($a.Count -lt 2) { return 0 } ; $m=($a | Measure-Object -Average).Average; $s=0; foreach($x in $a){ $s+=[Math]::Pow($x-$m,2) }; return [Math]::Sqrt($s/($a.Count-1)) }
# Splice/scale guard — see build_metrics.ps1 for the rationale. Yahoo sometimes
# splices a different instrument onto a ticker, giving a series whose closes range
# orders of magnitude (a real 1y daily series never ranges 100x). We refuse to
# write such a file at all, so the name renders price-only and never poisons the
# index. Returns $true when the series is plausibly one real instrument.
function SeriesOk($series, [double]$maxRatio) {
  if ($series.Count -lt 2) { return $false }
  $vals = @($series | ForEach-Object { $_.c })
  $mn = ($vals | Measure-Object -Minimum).Minimum
  $mx = ($vals | Measure-Object -Maximum).Maximum
  if ($mn -le 0) { return $false }
  return (($mx / $mn) -lt $maxRatio)
}

# ---- fetch all: daily 1y + weekly 5y ----
$daily=@{}; $weekly=@{}
foreach ($s in $all) {
  try {
    $d = Get-Series $s.sym '1d' '1y'; $w = Get-Series $s.sym '1wk' '5y'
    # Reject a mis-spliced / off-scale series outright: don't map it, don't write
    # a file, and clear any stale file so the name renders price-only everywhere.
    if (-not (SeriesOk $d 100)) {
      $stale = Join-Path $histDir "$($s.slug).json"
      if (Test-Path $stale) { Remove-Item -LiteralPath $stale -Force }
      Write-Host ("SKIP hist {0,-20} unusable series (scale/too-few points)" -f $s.slug)
    } else {
      if ($d.Count -ge 2) { $daily[$s.slug]=$d }
      if ((SeriesOk $w 300)) { $weekly[$s.slug]=$w } else { $w = New-Object System.Collections.Generic.List[object] }
      # per-stock history file (compact [t,c] pairs)
      $hist = [pscustomobject]@{
        slug=$s.slug; ticker=$s.ticker; currency=$s.cur;
        d = @($d | ForEach-Object { ,@($_.t, [Math]::Round($_.c,4)) })
        w = @($w | ForEach-Object { ,@($_.t, [Math]::Round($_.c,4)) })
      }
      [System.IO.File]::WriteAllText((Join-Path $histDir "$($s.slug).json"), ($hist | ConvertTo-Json -Depth 6 -Compress), (New-Object System.Text.UTF8Encoding($false)))
      Write-Host ("hist {0,-20} d={1,4} w={2,4}" -f $s.slug, $d.Count, $w.Count)
    }
  } catch { Write-Host "FAIL hist $($s.slug) ($($s.sym)): $($_.Exception.Message)" }
  Start-Sleep -Milliseconds 200
}

# ---- Build the Football Ledger Index (equal-weight, rebased) weekly + daily ----
function BuildIndex($seriesMap, $slugs) {
  # collect union of timestamps; for each ts, mean of (close/firstClose*100) over stocks present
  $firsts=@{}; foreach($sl in $slugs){ if($seriesMap[$sl]){ $firsts[$sl]=$seriesMap[$sl][0].c } }
  $tsset=@{}; foreach($sl in $slugs){ if($seriesMap[$sl]){ foreach($p in $seriesMap[$sl]){ $tsset[$p.t]=$true } } }
  $ts = $tsset.Keys | Sort-Object
  # build quick lookup per slug ts->c
  $lut=@{}; foreach($sl in $slugs){ if($seriesMap[$sl]){ $m=@{}; foreach($p in $seriesMap[$sl]){ $m[$p.t]=$p.c }; $lut[$sl]=$m } }
  $out=New-Object System.Collections.Generic.List[object]
  foreach($t in $ts){
    $sum=0.0;$n=0
    foreach($sl in $slugs){ if($lut[$sl] -and $lut[$sl].ContainsKey($t) -and $firsts[$sl]){ $sum += ($lut[$sl][$t]/$firsts[$sl])*100; $n++ } }
    if($n -gt 0){ $out.Add([pscustomobject]@{ t=$t; c=[Math]::Round(($sum/$n)*10,4) }) } # base ~1000
  }
  return $out
}
$stockSlugs = $stocks | ForEach-Object { $_.slug }
$idxW = BuildIndex $weekly $stockSlugs
$idxD = BuildIndex $daily $stockSlugs
$idxHist = [pscustomobject]@{ slug='fl-index'; ticker='FLX'; currency='';
  d=@($idxD | ForEach-Object { @($_.t,$_.c) }); w=@($idxW | ForEach-Object { @($_.t,$_.c) }) }
[System.IO.File]::WriteAllText((Join-Path $histDir 'fl-index.json'), ($idxHist | ConvertTo-Json -Depth 6 -Compress), (New-Object System.Text.UTF8Encoding($false)))
Write-Host ("INDEX built: d={0} w={1}" -f $idxD.Count, $idxW.Count)

# benchmark weekly returns for beta
$spW = $weekly['sp-500']
$spRet = if ($spW) { Rets $spW } else { $null }
$spTs  = if ($spW) { for($i=1;$i -lt $spW.Count;$i++){ $spW[$i].t } } else { @() }
$idxRet = Rets $idxW
$idxTs  = for($i=1;$i -lt $idxW.Count;$i++){ $idxW[$i].t }

function AlignedBeta($series, $benchSeries) {
  if (-not $series -or -not $benchSeries) { return $null }
  $bm=@{}; for($i=1;$i -lt $benchSeries.Count;$i++){ $p=$benchSeries[$i-1].c; if($p){ $bm[$benchSeries[$i].t]=(($benchSeries[$i].c/$p)-1) } }
  $xs=New-Object System.Collections.Generic.List[double]; $ys=New-Object System.Collections.Generic.List[double]
  for($i=1;$i -lt $series.Count;$i++){ $t=$series[$i].t; if($bm.ContainsKey($t)){ $p=$series[$i-1].c; if($p){ $ys.Add(($series[$i].c/$p)-1); $xs.Add($bm[$t]) } } }
  if ($xs.Count -lt 20) { return $null }
  $mx=($xs|Measure-Object -Average).Average; $my=($ys|Measure-Object -Average).Average
  $cov=0.0;$var=0.0; for($i=0;$i -lt $xs.Count;$i++){ $cov+=($xs[$i]-$mx)*($ys[$i]-$my); $var+=[Math]::Pow($xs[$i]-$mx,2) }
  if ($var -eq 0) { return $null }
  return [Math]::Round($cov/$var,2)
}

# ---- metrics per stock ----
$metrics=@()
foreach ($s in $stocks) {
  $d=$daily[$s.slug]; $w=$weekly[$s.slug]
  if (-not $d) { continue }
  $last=$d[$d.Count-1].c
  function RetBack($d,$n){ $i=$d.Count-1-$n; if($i -lt 0){$i=0}; $p=$d[$i].c; if($p){ return [Math]::Round(((($d[$d.Count-1].c)/$p)-1)*100,2) } return $null }
  $ret1w=RetBack $d 5; $ret1m=RetBack $d 21; $ret3m=RetBack $d 63; $ret6m=RetBack $d 126; $ret1y=RetBack $d ($d.Count-1)
  # YTD
  $yr=(Get-Date).Year; $ytdBase=$null; foreach($p in $d){ if(([DateTimeOffset]::FromUnixTimeSeconds($p.t)).Year -eq $yr){ $ytdBase=$p.c; break } }
  $retYtd = if($ytdBase){ [Math]::Round((($last/$ytdBase)-1)*100,2) } else { $null }
  # 52w high/low + drawdown over daily 1y
  $hi=($d | Measure-Object -Property c -Maximum).Maximum; $lo=($d | Measure-Object -Property c -Minimum).Minimum
  $peak=$d[0].c; $mdd=0.0; foreach($p in $d){ if($p.c -gt $peak){$peak=$p.c}; $dd=($p.c/$peak)-1; if($dd -lt $mdd){$mdd=$dd} }
  # volatility: weekly returns (last ~104) annualized
  $vol=$null
  if($w -and $w.Count -ge 10){ $wr=Rets $w; $tail = if($wr.Count -gt 104){ $wr[($wr.Count-104)..($wr.Count-1)] } else { $wr }; $vol=[Math]::Round((Std $tail)*[Math]::Sqrt(52)*100,1) }
  $betaSp  = AlignedBeta $w $spW
  $betaIdx = AlignedBeta $w $idxW
  $metrics += [pscustomobject]@{
    slug=$s.slug; ret1w=$ret1w; ret1m=$ret1m; ret3m=$ret3m; ret6m=$ret6m; ret1y=$ret1y; retYtd=$retYtd
    high52=[Math]::Round($hi,4); low52=[Math]::Round($lo,4); offHigh=[Math]::Round((($last/$hi)-1)*100,1)
    maxDrawdown=[Math]::Round($mdd*100,1); volatility=$vol; betaSp=$betaSp; betaIndex=$betaIdx
  }
  Write-Host ("metric {0,-20} 1y={1,7} vol={2,6} betaSP={3,5} betaIdx={4,5}" -f $s.slug, $ret1y, $vol, $betaSp, $betaIdx)
}
$doc=[pscustomobject]@{ updated=(Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ'); metrics=$metrics }
[System.IO.File]::WriteAllText((Join-Path $site 'metrics.json'), ($doc | ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding($false)))
Write-Host "WROTE metrics.json ($($metrics.Count)) + $((Get-ChildItem $histDir -Filter *.json).Count) history files"
