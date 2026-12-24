$ErrorActionPreference = 'Stop'
# Repo root: GitHub Actions sets GITHUB_WORKSPACE; locally, fall back to the dev path.
$site = if ($env:GITHUB_WORKSPACE) { $env:GITHUB_WORKSPACE } else { 'C:\Users\husse\Documents\Claude\Projects\The Football Ledger\builds\2026-06-05\thefootballledger-site' }
$histDir = Join-Path $site 'data\hist'
$j = Get-Content "$site\content\exchange.json" -Raw -Encoding UTF8 | ConvertFrom-Json
$stockSlugs = @(); foreach ($r in $j.constituents) { if ($r.tradable) { $stockSlugs += $r.slug } }

# +2 days before bucketing so exchanges whose Monday-00:00 local falls on Sunday UTC still key to the right Monday.
function WeekKey([double]$ts){ $dt=[DateTimeOffset]::FromUnixTimeSeconds([int64]$ts + 172800).UtcDateTime; $dow=([int]$dt.DayOfWeek+6)%7; return $dt.Date.AddDays(-$dow).ToString('yyyy-MM-dd') }
function DayKey([double]$ts){ return [DateTimeOffset]::FromUnixTimeSeconds([int64]$ts).UtcDateTime.ToString('yyyy-MM-dd') }
function Std($a){ if($a.Count -lt 2){return 0}; $m=($a|Measure-Object -Average).Average; $s=0.0; foreach($x in $a){$s+=[Math]::Pow($x-$m,2)}; return [Math]::Sqrt($s/($a.Count-1)) }

# Splice/scale guard: Yahoo occasionally splices a DIFFERENT instrument onto a
# ticker (e.g. after a merger / ticker reuse), leaving a series whose price range
# spans orders of magnitude — a real equity's 1y daily closes never range 100x,
# nor 5y weekly 300x. Such a series is not real data: it poisons the equal-weight
# index and produces nonsense metrics (fake -100% returns, impossible 52w highs),
# so we drop it. The name keeps its real live price (from quotes.json / api) and
# simply renders price-only, exactly like a listing with no feed history.
function SeriesOk($arr, [double]$maxRatio){
  if($arr.Count -lt 2){ return $false }
  $vals = @($arr | ForEach-Object { $_.c })
  $mn = ($vals | Measure-Object -Minimum).Minimum
  $mx = ($vals | Measure-Object -Maximum).Maximum
  if($mn -le 0){ return $false }
  return (($mx/$mn) -lt $maxRatio)
}

# load history files -> daily/weekly {t,c} lists
$daily=@{}; $weekly=@{}
foreach($f in Get-ChildItem $histDir -Filter *.json){
  if($f.BaseName -like 'fl-*index'){ continue }  # skip synthetic index files (fl-index, fl-clubs-index, fl-*-index segments)
  $h = Get-Content $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
  $d = @(); foreach($p in $h.d){ $d += [pscustomobject]@{t=[double]$p[0]; c=[double]$p[1]} }
  $w = @(); foreach($p in $h.w){ $w += [pscustomobject]@{t=[double]$p[0]; c=[double]$p[1]} }
  if(-not (SeriesOk $d 100)){ Write-Host "DROP unusable daily series (scale) $($h.slug)";  $d = @() }
  if(-not (SeriesOk $w 300)){ $w = @() }
  $daily[$h.slug]=$d; $weekly[$h.slug]=$w
}

# bucket a series by mode ('week'|'day') -> ordered hashtable key->last close
function Bucket($series,[string]$mode){
  $m=[ordered]@{}; foreach($p in ($series|Sort-Object t)){ $k= if($mode -eq 'week'){WeekKey $p.t}else{DayKey $p.t}; $m[$k]=$p.c }; return $m
}

# ---- Football Ledger Index: equal-weight RETURN index (chained), robust to
# members with different listing histories. Each period, level *= (1 + mean of
# the weekly returns of members present that period). Base 1000. ----
function BuildIndex($seriesMap,[string]$mode,$slugs){
  if(-not $slugs){ $slugs = $stockSlugs }
  $memRet=@{}; $keyset=@{}
  foreach($sl in $slugs){ if($seriesMap[$sl] -and $seriesMap[$sl].Count -ge 2){
    $b=Bucket $seriesMap[$sl] $mode; $ks=@($b.Keys); $r=@{}
    for($i=1;$i -lt $ks.Count;$i++){ $p=$b[$ks[$i-1]]; if($p){ $r[$ks[$i]]=(($b[$ks[$i]]/$p)-1) } }
    $memRet[$sl]=$r; foreach($k in $ks){ $keyset[$k]=$true } } }
  $keys=@($keyset.Keys|Sort-Object)
  $out=New-Object System.Collections.Generic.List[object]
  if($keys.Count -eq 0){ return $out }
  $level=100.0; $out.Add([pscustomobject]@{ k=$keys[0]; c=[Math]::Round($level*10,4) })
  for($i=1;$i -lt $keys.Count;$i++){ $k=$keys[$i]; $sum=0.0;$n=0
    foreach($sl in $memRet.Keys){ if($memRet[$sl].ContainsKey($k)){ $sum+=$memRet[$sl][$k]; $n++ } }
    if($n -gt 0){ $level*=(1+($sum/$n)) }
    $out.Add([pscustomobject]@{ k=$k; c=[Math]::Round($level*10,4) }) }
  return $out
}
# Anchor the daily series onto the weekly series' scale so the index has ONE base and
# ONE current level across every range (daily drives <=1Y views, weekly drives 5Y/Max).
# Without this each series was independently based at 1,000 over its own window, so the
# hero showed a different "latest" level on 1Y (~835) vs 5Y (~1030). Scale daily so its
# last value equals the weekly last value; % moves inside the daily window are ratios,
# so they are unchanged.
function AnchorDaily($d,$w){
  if(-not $d -or $d.Count -lt 1 -or -not $w -or $w.Count -lt 1){ return $d }
  $dl=$d[$d.Count-1].c; $wl=$w[$w.Count-1].c
  if($dl -le 0){ return $d }
  $f=$wl/$dl
  $o=New-Object System.Collections.Generic.List[object]
  foreach($row in $d){ $o.Add([pscustomobject]@{ k=$row.k; c=[Math]::Round($row.c*$f,4) }) }
  return $o
}
$idxW = BuildIndex $weekly 'week'
$idxD = AnchorDaily (BuildIndex $daily 'day') $idxW
# write index history (reuse last ts of each key via key->date midday epoch)
function KeyToEpoch($k){ return [int64]([DateTimeOffset]::new([datetime]::ParseExact($k,'yyyy-MM-dd',$null),[TimeSpan]::Zero)).ToUnixTimeSeconds() }
$idxHist=[pscustomobject]@{ slug='fl-index'; ticker='FLX'; currency='';
  d=@($idxD|ForEach-Object{ ,@((KeyToEpoch $_.k),$_.c) }); w=@($idxW|ForEach-Object{ ,@((KeyToEpoch $_.k),$_.c) }) }
[System.IO.File]::WriteAllText((Join-Path $histDir 'fl-index.json'), ($idxHist|ConvertTo-Json -Depth 6 -Compress), (New-Object System.Text.UTF8Encoding($false)))
Write-Host ("INDEX d={0} w={1}  latest weekly level={2}" -f $idxD.Count,$idxW.Count, $idxW[$idxW.Count-1].c)

# ---- FL Clubs Index: the same equal-weight return index, restricted to listed
# clubs (layer 3). A football-only cut of the market, benchmarkable in Compare
# and toggleable on the index hero. ----
$clubSlugs = @(); foreach($r in $j.constituents){ if($r.tradable -and $r.layer -eq 3){ $clubSlugs += $r.slug } }
$clubW = BuildIndex $weekly 'week' $clubSlugs
$clubD = AnchorDaily (BuildIndex $daily 'day' $clubSlugs) $clubW
$clubHist=[pscustomobject]@{ slug='fl-clubs-index'; ticker='FLC'; currency='';
  d=@($clubD|ForEach-Object{ ,@((KeyToEpoch $_.k),$_.c) }); w=@($clubW|ForEach-Object{ ,@((KeyToEpoch $_.k),$_.c) }) }
[System.IO.File]::WriteAllText((Join-Path $histDir 'fl-clubs-index.json'), ($clubHist|ConvertTo-Json -Depth 6 -Compress), (New-Object System.Text.UTF8Encoding($false)))
Write-Host ("CLUBS INDEX members={0} d={1} w={2}  latest weekly level={3}" -f $clubSlugs.Count,$clubD.Count,$clubW.Count, $clubW[$clubW.Count-1].c)

# ---- Industry / segment indices: one equal-weight return index per listed layer,
# built by the same engine as the Clubs index. Lets Compare line industries up
# against each other and against the market. (Clubs = layer 3 is already built above.)
$segments = @(
  @{ slug='fl-commercial-index'; ticker='FLCM'; layer=7 },
  @{ slug='fl-media-index';      ticker='FLMD'; layer=6 },
  @{ slug='fl-ftech-index';      ticker='FLFT'; layer=8 },
  @{ slug='fl-venues-index';     ticker='FLTV'; layer=9 }
)
foreach($seg in $segments){
  $segSlugs=@(); foreach($r in $j.constituents){ if($r.tradable -and $r.layer -eq $seg.layer){ $segSlugs += $r.slug } }
  $segW = BuildIndex $weekly 'week' $segSlugs
  if($segW.Count -lt 1){ Write-Host "SKIP segment $($seg.slug) (no data)"; continue }
  $segD = AnchorDaily (BuildIndex $daily 'day' $segSlugs) $segW
  $segHist=[pscustomobject]@{ slug=$seg.slug; ticker=$seg.ticker; currency='';
    d=@($segD|ForEach-Object{ ,@((KeyToEpoch $_.k),$_.c) }); w=@($segW|ForEach-Object{ ,@((KeyToEpoch $_.k),$_.c) }) }
  [System.IO.File]::WriteAllText((Join-Path $histDir ($seg.slug + '.json')), ($segHist|ConvertTo-Json -Depth 6 -Compress), (New-Object System.Text.UTF8Encoding($false)))
  Write-Host ("SEGMENT {0,-22} members={1,2} d={2} w={3}  latest weekly level={4}" -f $seg.slug,$segSlugs.Count,$segD.Count,$segW.Count, $segW[$segW.Count-1].c)
}

# ---- Attribution: decompose each index's window move into its biggest +/- drivers,
# so the Compare "why" box can explain it straight from data (no guessing). fl-index
# -> by segment (layer); each segment/clubs index -> by constituent company. Computed
# per standard Compare window (matches the range buttons). An equal-weight simple-
# average attribution: contribution_i = weight_i x return_i; we present ranked drivers
# and their own returns, not an exact reconstruction of the chained index level.
$layerName = @{ 3='Clubs'; 4='Capital'; 6='Media & Broadcasting'; 7='Commercial & Kit'; 8='Football-Tech'; 9='Stadium / Fan Experience' }
$nameBySlug = @{}; foreach($r in $j.constituents){ $nameBySlug[$r.slug] = $r.name }
$byLayer = @{}
foreach($r in $j.constituents){ if($r.tradable){ $L=[int]$r.layer; if(-not $byLayer.ContainsKey($L)){ $byLayer[$L]=@() }; $byLayer[$L]+=$r.slug } }
$winDefs = @(
  @{k='1W'; mode='day';  bars=5},
  @{k='1M'; mode='day';  bars=21},
  @{k='3M'; mode='day';  bars=63},
  @{k='6M'; mode='day';  bars=126},
  @{k='1Y'; mode='day';  bars=-1},
  @{k='5Y'; mode='week'; bars=260},
  @{k='Max';mode='week'; bars=-1}
)
# Return over a window: end close vs the close `bars` points back (bars<0 = whole series).
function WinRet($series,[int]$bars){
  if(-not $series -or $series.Count -lt 2){ return $null }
  $s=@($series|Sort-Object t); $end=$s[$s.Count-1].c
  $i= if($bars -ge 0){ $s.Count-1-$bars } else { 0 }
  if($i -lt 0){ $i=0 }
  $start=$s[$i].c
  if(-not $start -or $start -le 0){ return $null }
  return (($end/$start)-1)
}
$attrib = [ordered]@{}
# fl-index -> by segment (every tradable layer, grouped)
$flSeg = [ordered]@{ by='segment' }
foreach($wd in $winDefs){
  $map = if($wd.mode -eq 'day'){ $daily } else { $weekly }
  $layerRets=@{}; $Ntot=0
  foreach($L in $byLayer.Keys){
    if(-not $layerName.ContainsKey($L)){ continue }
    $rs=@(); foreach($sl in $byLayer[$L]){ $rr=WinRet $map[$sl] $wd.bars; if($null -ne $rr){ $rs+=$rr } }
    if($rs.Count -gt 0){ $layerRets[$L]=$rs; $Ntot+=$rs.Count }
  }
  $items=New-Object System.Collections.Generic.List[object]
  if($Ntot -gt 0){ foreach($L in $layerRets.Keys){
    $n=$layerRets[$L].Count; $avg=(($layerRets[$L]|Measure-Object -Average).Average); $contrib=($n/$Ntot)*$avg
    $items.Add([pscustomobject]@{ n=$layerName[$L]; r=[Math]::Round($avg*100,1); c=[Math]::Round($contrib*100,2) }) } }
  $flSeg[$wd.k] = @($items | Sort-Object -Property c -Descending)
}
$attrib['fl-index']=$flSeg
# each segment/clubs index -> by constituent company
$segIndexLayers = [ordered]@{ 'fl-clubs-index'=3; 'fl-commercial-index'=7; 'fl-media-index'=6; 'fl-ftech-index'=8; 'fl-venues-index'=9 }
foreach($isl in $segIndexLayers.Keys){
  $L=$segIndexLayers[$isl]; $members=$byLayer[$L]; if(-not $members){ continue }
  $o=[ordered]@{ by='company' }
  foreach($wd in $winDefs){
    $map = if($wd.mode -eq 'day'){ $daily } else { $weekly }
    $rets=@{}; foreach($sl in $members){ $rr=WinRet $map[$sl] $wd.bars; if($null -ne $rr){ $rets[$sl]=$rr } }
    $n=$rets.Count; $items=New-Object System.Collections.Generic.List[object]
    if($n -gt 0){ foreach($sl in $rets.Keys){
      $nm = if($nameBySlug[$sl]){ $nameBySlug[$sl] } else { $sl }
      $items.Add([pscustomobject]@{ n=$nm; r=[Math]::Round($rets[$sl]*100,1); c=[Math]::Round(((1.0/$n)*$rets[$sl])*100,2) }) } }
    $o[$wd.k]=@($items | Sort-Object -Property c -Descending)
  }
  $attrib[$isl]=$o
}
$attribDoc=[pscustomobject]@{ generated=(Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ'); windows=@($winDefs|ForEach-Object{$_.k}); idx=$attrib }
[System.IO.File]::WriteAllText((Join-Path $site 'data\attribution.json'), ($attribDoc|ConvertTo-Json -Depth 8 -Compress), (New-Object System.Text.UTF8Encoding($false)))
Write-Host ("WROTE attribution.json (indices={0})" -f $attrib.Keys.Count)

# weekly return series on calendar-week grid, as key-ordered
function WeeklyRetByKey($series){
  $b=Bucket $series 'week'; $keys=@($b.Keys)
  $r=[ordered]@{}; for($i=1;$i -lt $keys.Count;$i++){ $p=$b[$keys[$i-1]]; if($p){ $r[$keys[$i]]=(($b[$keys[$i]]/$p)-1) } }
  return $r
}
$spRet  = WeeklyRetByKey $weekly['sp-500']
$idxB = [ordered]@{}; foreach($row in $idxW){ $idxB[$row.k]=$row.c }
$idxKeys=@($idxB.Keys); $idxRet=[ordered]@{}; for($i=1;$i -lt $idxKeys.Count;$i++){ $p=$idxB[$idxKeys[$i-1]]; if($p){ $idxRet[$idxKeys[$i]]=(($idxB[$idxKeys[$i]]/$p)-1) } }

function Beta($stockRet,$benchRet){
  $xs=New-Object System.Collections.Generic.List[double]; $ys=New-Object System.Collections.Generic.List[double]
  foreach($k in $stockRet.Keys){ if($benchRet.Contains($k)){ $ys.Add([double]$stockRet[$k]); $xs.Add([double]$benchRet[$k]) } }
  if($xs.Count -lt 24){ return $null }
  $mx=($xs|Measure-Object -Average).Average; $my=($ys|Measure-Object -Average).Average
  $cov=0.0;$var=0.0; for($i=0;$i -lt $xs.Count;$i++){ $cov+=($xs[$i]-$mx)*($ys[$i]-$my); $var+=[Math]::Pow($xs[$i]-$mx,2) }
  if($var -eq 0){return $null}; return [Math]::Round($cov/$var,2)
}

$metrics=@()
foreach($sl in $stockSlugs){
  $d=$daily[$sl]; if(-not $d -or $d.Count -lt 2){ continue }
  $d=@($d|Sort-Object t); $last=$d[$d.Count-1].c
  function RB($d,$n){ $i=$d.Count-1-$n; if($i -lt 0){$i=0}; $p=$d[$i].c; if($p){return [Math]::Round(((($d[$d.Count-1].c)/$p)-1)*100,2)}; return $null }
  $ret1w=RB $d 5; $ret1m=RB $d 21; $ret3m=RB $d 63; $ret6m=RB $d 126; $ret1y=RB $d ($d.Count-1)
  $yr=(Get-Date).Year; $ytdBase=$null; foreach($p in $d){ if(([DateTimeOffset]::FromUnixTimeSeconds([int64]$p.t)).Year -eq $yr){ $ytdBase=$p.c; break } }
  $retYtd= if($ytdBase){[Math]::Round((($last/$ytdBase)-1)*100,2)}else{$null}
  $hi=($d|Measure-Object -Property c -Maximum).Maximum; $lo=($d|Measure-Object -Property c -Minimum).Minimum
  $peak=$d[0].c; $mdd=0.0; foreach($p in $d){ if($p.c -gt $peak){$peak=$p.c}; $dd=($p.c/$peak)-1; if($dd -lt $mdd){$mdd=$dd} }
  $w=$weekly[$sl]; $vol=$null
  if($w -and $w.Count -ge 10){ $ws=@($w|Sort-Object t); $wr=@(); for($i=1;$i -lt $ws.Count;$i++){ $p=$ws[$i-1].c; if($p){$wr+=(($ws[$i].c/$p)-1)} }; $tail= if($wr.Count -gt 104){$wr[($wr.Count-104)..($wr.Count-1)]}else{$wr}; $vol=[Math]::Round((Std $tail)*[Math]::Sqrt(52)*100,1) }
  $sr = WeeklyRetByKey $w
  $betaSp  = Beta $sr $spRet
  $betaIdx = Beta $sr $idxRet
  $metrics += [pscustomobject]@{ slug=$sl; ret1w=$ret1w;ret1m=$ret1m;ret3m=$ret3m;ret6m=$ret6m;ret1y=$ret1y;retYtd=$retYtd
    high52=[Math]::Round($hi,4);low52=[Math]::Round($lo,4);offHigh=[Math]::Round((($last/$hi)-1)*100,1)
    maxDrawdown=[Math]::Round($mdd*100,1);volatility=$vol;betaSp=$betaSp;betaIndex=$betaIdx }
  Write-Host ("{0,-20} vol={1,6} betaSP={2,5} betaIdx={3,5}" -f $sl,$vol,$betaSp,$betaIdx)
}
$doc=[pscustomobject]@{ updated=(Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ'); metrics=$metrics }
[System.IO.File]::WriteAllText((Join-Path $site 'metrics.json'), ($doc|ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding($false)))
Write-Host "WROTE metrics.json ($($metrics.Count))"

# ---- Patch quotes.json: fill any tradable missing a live quote (Yahoo's quote
# endpoint is flaky for a few names) from its real daily history last close, so
# the movers/table never fall back to seeded sample numbers. ----
$qpath = Join-Path $site 'quotes.json'
if (Test-Path $qpath) {
  $q = Get-Content $qpath -Raw -Encoding UTF8 | ConvertFrom-Json
  $have = @{}; foreach($x in $q.quotes){ $have[$x.slug]=$true }
  $meta = @{}; foreach($r in $j.constituents){ if($r.tradable){ $meta[$r.slug]=$r } }
  $list = New-Object System.Collections.Generic.List[object]
  foreach($x in $q.quotes){ $list.Add($x) }
  $added = 0
  foreach($sl in $stockSlugs){
    if($have[$sl]){ continue }
    $d=$daily[$sl]; if(-not $d -or $d.Count -lt 1){ $d=$weekly[$sl] }
    if(-not $d -or $d.Count -lt 1){ continue }
    $d=@($d|Sort-Object t); $last=$d[$d.Count-1].c; if(-not $last){ continue }
    $m=$meta[$sl]; if(-not $m){ continue }
    $asof=([DateTimeOffset]::FromUnixTimeSeconds([int64]$d[$d.Count-1].t)).UtcDateTime.ToString('yyyy-MM-dd')
    $obj=[ordered]@{ slug=$sl; ticker=$m.ticker; bench=$false; price=[Math]::Round($last,4) }
    if($d.Count -ge 2 -and $d[$d.Count-2].c){
      $prev=$d[$d.Count-2].c
      $obj.pct=[Math]::Round((($last/$prev)-1)*100,2); $obj.prevClose=[Math]::Round($prev,4)
      $obj.weekAgo=[Math]::Round($d[[Math]::Max(0,$d.Count-6)].c,4); $obj.monthAgo=[Math]::Round($d[[Math]::Max(0,$d.Count-22)].c,4)
    } else {
      # single data point — real price but no series, so no day move
      $obj.pct=$null; $obj.prevClose=$null; $obj.weekAgo=$null; $obj.monthAgo=$null
    }
    $obj.currency=$m.currency; $obj.asof=$asof; $obj.symbol=$m.providerSymbol
    $list.Add([pscustomobject]$obj); $added++
  }
  if($added -gt 0){
    $q.quotes = $list
    [System.IO.File]::WriteAllText($qpath, ($q|ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding($false)))
    Write-Host "Patched quotes.json: +$added from history ($($list.Count) total)"
  }
}
