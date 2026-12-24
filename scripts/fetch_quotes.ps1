$ErrorActionPreference = 'Stop'
# Repo root: GitHub Actions sets GITHUB_WORKSPACE; locally, fall back to the dev path.
$site = if ($env:GITHUB_WORKSPACE) { $env:GITHUB_WORKSPACE } else { 'C:\Users\husse\Documents\Claude\Projects\The Football Ledger\builds\2026-06-05\thefootballledger-site' }
$j = Get-Content "$site\content\exchange.json" -Raw -Encoding UTF8 | ConvertFrom-Json

$pairs = @()
foreach ($r in $j.constituents) { if ($r.tradable) { $pairs += [pscustomobject]@{ slug = $r.slug; sym = $r.providerSymbol; cur = $r.currency; ticker = $r.ticker; bench = $false } } }
$bmap = @{ 'sp-500' = '^GSPC'; 'ftse-100' = '^FTSE'; 'eur-usd' = 'EURUSD=X' }
foreach ($r in $j.benchmarks) { $s = $bmap[$r.slug]; if ($s) { $pairs += [pscustomobject]@{ slug = $r.slug; sym = $s; cur = 'USD'; ticker = $r.ticker; bench = $true } } }

$ua = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120 Safari/537.36'
$out = @()
foreach ($p in $pairs) {
  try {
    $u = "https://query1.finance.yahoo.com/v8/finance/chart/$([uri]::EscapeDataString($p.sym))?interval=1d&range=1mo"
    $resp = Invoke-RestMethod -Uri $u -Headers @{ 'User-Agent' = $ua } -TimeoutSec 20
    $res = $resp.chart.result[0]
    $closes = $res.indicators.quote[0].close
    $ts = $res.timestamp
    $vals = @(); $tsv = @()
    for ($i = 0; $i -lt $closes.Count; $i++) { if ($null -ne $closes[$i]) { $vals += [double]$closes[$i]; $tsv += $ts[$i] } }
    if ($vals.Count -lt 2) { Write-Host "SKIP $($p.slug) ($($p.sym)) too few points"; continue }
    $price = $vals[-1]; $prev = $vals[-2]
    $wi = [Math]::Max(0, $vals.Count - 6); $weekAgo = $vals[$wi]
    $monthAgo = $vals[0]
    $pct = if ($prev -ne 0) { (($price / $prev) - 1) * 100 } else { 0 }
    $asof = ([DateTimeOffset]::FromUnixTimeSeconds([int64]$tsv[-1])).ToString('yyyy-MM-dd')
    $out += [pscustomobject]@{
      slug = $p.slug; ticker = $p.ticker; bench = $p.bench; price = [Math]::Round($price, 4); pct = [Math]::Round($pct, 2)
      prevClose = [Math]::Round($prev, 4); weekAgo = [Math]::Round($weekAgo, 4); monthAgo = [Math]::Round($monthAgo, 4)
      currency = $p.cur; asof = $asof; symbol = $p.sym
    }
    Write-Host ("OK   {0,-22} {1,-10} = {2} ({3}%)" -f $p.slug, $p.sym, $price, ([Math]::Round($pct, 2)))
  }
  catch {
    Write-Host "FAIL $($p.slug) ($($p.sym)): $($_.Exception.Message)"
  }
  Start-Sleep -Milliseconds 250
}
$doc = [pscustomobject]@{ updated = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ'); source = 'yahoo-eod'; quotes = $out }
$json = $doc | ConvertTo-Json -Depth 6
[System.IO.File]::WriteAllText("$site\quotes.json", $json, (New-Object System.Text.UTF8Encoding($false)))
Write-Host "WROTE quotes.json with $($out.Count) of $($pairs.Count) symbols"
