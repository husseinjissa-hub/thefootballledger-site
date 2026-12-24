use strict; use warnings; use JSON::PP;
my $site = 'C:/Users/husse/Documents/Claude/Projects/The Football Ledger/builds/2026-06-05/thefootballledger-site';
open my $fh, '<:raw', "$site/content/exchange.json" or die $!;
local $/; my $j = JSON::PP->new->utf8->decode(<$fh>); close $fh;
my @map;
for my $r (@{$j->{constituents}}) {
  next unless $r->{tradable};
  push @map, { slug=>$r->{slug}, sym=>$r->{providerSymbol}, cur=>$r->{currency}, ticker=>$r->{ticker}, bench=>JSON::PP::false };
}
my %bm = ('sp-500'=>'^GSPC','ftse-100'=>'^FTSE','eur-usd'=>'EURUSD=X');
for my $r (@{$j->{benchmarks}}) {
  next unless $bm{$r->{slug}};
  push @map, { slug=>$r->{slug}, sym=>$bm{$r->{slug}}, cur=>'USD', ticker=>$r->{ticker}, bench=>JSON::PP::true };
}
my $mapjson = JSON::PP->new->canonical->pretty->encode(\@map);
$mapjson =~ s/\s+$//;

my $js = <<'HEAD';
// api/quotes.js — real end-of-day quotes for The Exchange.
//
// Source: Yahoo Finance's public chart endpoint (free, no key). This is an
// UNOFFICIAL source not licensed for commercial redistribution — it is used
// here as the zero-cost launch feed, and the whole thing is swappable: to move
// to a paid, display-licensed provider later, only replace fetchOne() below.
// Nothing else (the page, the committed /quotes.json fallback) needs to change.
//
// The response is cached at the edge (s-maxage) so Yahoo is hit at most a few
// times a day, not on every visit. On any failure the client falls back to the
// committed /quotes.json snapshot, so the page never breaks.

const SYMBOLS =
HEAD

my $tail = <<'TAIL';
;

const UA = 'Mozilla/5.0 (compatible; TheFootballLedger/1.0; +https://thefootballledger.co)';

async function fetchOne(s) {
  const url = 'https://query1.finance.yahoo.com/v8/finance/chart/' +
    encodeURIComponent(s.sym) + '?interval=1d&range=1mo';
  const r = await fetch(url, { headers: { 'User-Agent': UA, 'accept': 'application/json' } });
  if (!r.ok) throw new Error('HTTP ' + r.status + ' for ' + s.sym);
  const j = await r.json();
  const res = j && j.chart && j.chart.result && j.chart.result[0];
  if (!res) throw new Error('no result for ' + s.sym);
  const closes = (res.indicators && res.indicators.quote && res.indicators.quote[0] && res.indicators.quote[0].close) || [];
  const ts = res.timestamp || [];
  const vals = [], tsv = [];
  for (let i = 0; i < closes.length; i++) if (closes[i] != null) { vals.push(closes[i]); tsv.push(ts[i]); }
  if (vals.length < 2) throw new Error('too few points for ' + s.sym);
  const price = vals[vals.length - 1], prev = vals[vals.length - 2];
  const weekAgo = vals[Math.max(0, vals.length - 6)], monthAgo = vals[0];
  const pct = prev ? ((price / prev) - 1) * 100 : 0;
  const asof = new Date(tsv[tsv.length - 1] * 1000).toISOString().slice(0, 10);
  const round = (n, d) => Math.round(n * Math.pow(10, d)) / Math.pow(10, d);
  return {
    slug: s.slug, ticker: s.ticker, bench: s.bench,
    price: round(price, 4), pct: round(pct, 2),
    prevClose: round(prev, 4), weekAgo: round(weekAgo, 4), monthAgo: round(monthAgo, 4),
    currency: s.cur, asof: asof, symbol: s.sym
  };
}

module.exports = async (req, res) => {
  try {
    const settled = await Promise.allSettled(SYMBOLS.map(fetchOne));
    const quotes = settled.filter(x => x.status === 'fulfilled').map(x => x.value);
    res.setHeader('Content-Type', 'application/json');
    // Cache ~6h at the edge; serve stale for a day while revalidating.
    res.setHeader('Cache-Control', 's-maxage=21600, stale-while-revalidate=86400');
    res.status(200).end(JSON.stringify({
      updated: new Date().toISOString(), source: 'yahoo-eod', quotes
    }));
  } catch (e) {
    res.status(502).json({ error: String(e && e.message || e) });
  }
};
TAIL

open my $out, '>:raw', "$site/api/quotes.js" or die $!;
print $out $js, $mapjson, $tail;
close $out;
print "wrote api/quotes.js with ", scalar(@map), " symbols\n";
