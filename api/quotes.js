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
[
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "manchester-united",
      "sym" : "MANU",
      "ticker" : "MANU"
   },
   {
      "bench" : false,
      "cur" : "EUR",
      "slug" : "juventus",
      "sym" : "JUVE.MI",
      "ticker" : "JUVE"
   },
   {
      "bench" : false,
      "cur" : "EUR",
      "slug" : "lazio",
      "sym" : "SSL.MI",
      "ticker" : "SSL"
   },
   {
      "bench" : false,
      "cur" : "EUR",
      "slug" : "borussia-dortmund",
      "sym" : "BVB.DE",
      "ticker" : "BVB"
   },
   {
      "bench" : false,
      "cur" : "EUR",
      "slug" : "ajax",
      "sym" : "AJAX.AS",
      "ticker" : "AJAX"
   },
   {
      "bench" : false,
      "cur" : "EUR",
      "slug" : "benfica",
      "sym" : "SLBEN.LS",
      "ticker" : "SLBEN"
   },
   {
      "bench" : false,
      "cur" : "EUR",
      "slug" : "sporting-cp",
      "sym" : "SCP.LS",
      "ticker" : "SCP"
   },
   {
      "bench" : false,
      "cur" : "EUR",
      "slug" : "fc-porto",
      "sym" : "FCP.LS",
      "ticker" : "FCP"
   },
   {
      "bench" : false,
      "cur" : "GBX",
      "slug" : "celtic",
      "sym" : "CCP.L",
      "ticker" : "CCP"
   },
   {
      "bench" : false,
      "cur" : "TRY",
      "slug" : "galatasaray",
      "sym" : "GSRAY.IS",
      "ticker" : "GSRAY"
   },
   {
      "bench" : false,
      "cur" : "TRY",
      "slug" : "fenerbahce",
      "sym" : "FENER.IS",
      "ticker" : "FENER"
   },
   {
      "bench" : false,
      "cur" : "TRY",
      "slug" : "besiktas",
      "sym" : "BJKAS.IS",
      "ticker" : "BJKAS"
   },
   {
      "bench" : false,
      "cur" : "TRY",
      "slug" : "trabzonspor",
      "sym" : "TSPOR.IS",
      "ticker" : "TSPOR"
   },
   {
      "bench" : false,
      "cur" : "DKK",
      "slug" : "fc-kobenhavn",
      "sym" : "PARKEN.CO",
      "ticker" : "PARKEN"
   },
   {
      "bench" : false,
      "cur" : "DKK",
      "slug" : "brondby",
      "sym" : "BIF.CO",
      "ticker" : "BIF"
   },
   {
      "bench" : false,
      "cur" : "DKK",
      "slug" : "aarhus-agf",
      "sym" : "AGF-B.CO",
      "ticker" : "AGF"
   },
   {
      "bench" : false,
      "cur" : "EUR",
      "slug" : "cvc-capital-partners",
      "sym" : "CVC.AS",
      "ticker" : "CVC"
   },
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "apollo-global",
      "sym" : "APO",
      "ticker" : "APO"
   },
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "ares-management",
      "sym" : "ARES",
      "ticker" : "ARES"
   },
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "netflix",
      "sym" : "NFLX",
      "ticker" : "NFLX"
   },
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "comcast",
      "sym" : "CMCSA",
      "ticker" : "CMCSA"
   },
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "warner-bros-discovery",
      "sym" : "WBD",
      "ticker" : "WBD"
   },
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "paramount",
      "sym" : "PARA",
      "ticker" : "PARA"
   },
   {
      "bench" : false,
      "cur" : "GBX",
      "slug" : "canal-plus",
      "sym" : "CAN.L",
      "ticker" : "CAN"
   },
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "fubotv",
      "sym" : "FUBO",
      "ticker" : "FUBO"
   },
   {
      "bench" : false,
      "cur" : "EUR",
      "slug" : "adidas",
      "sym" : "ADS.DE",
      "ticker" : "ADS"
   },
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "nike",
      "sym" : "NKE",
      "ticker" : "NKE"
   },
   {
      "bench" : false,
      "cur" : "EUR",
      "slug" : "puma",
      "sym" : "PUM.DE",
      "ticker" : "PUM"
   },
   {
      "bench" : false,
      "cur" : "GBX",
      "slug" : "jd-sports",
      "sym" : "JD.L",
      "ticker" : "JD"
   },
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "under-armour",
      "sym" : "UAA",
      "ticker" : "UAA"
   },
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "on-holding",
      "sym" : "ONON",
      "ticker" : "ONON"
   },
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "genius-sports",
      "sym" : "GENI",
      "ticker" : "GENI"
   },
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "sportradar",
      "sym" : "SRAD",
      "ticker" : "SRAD"
   },
   {
      "bench" : false,
      "cur" : "AUD",
      "slug" : "catapult",
      "sym" : "CAT.AX",
      "ticker" : "CAT"
   },
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "live-nation",
      "sym" : "LYV",
      "ticker" : "LYV"
   },
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "vivid-seats",
      "sym" : "SEAT",
      "ticker" : "SEAT"
   },
   {
      "bench" : false,
      "cur" : "DKK",
      "slug" : "aab-aalborg",
      "sym" : "AAB.CO",
      "ticker" : "AAB"
   },
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "walt-disney",
      "sym" : "DIS",
      "ticker" : "DIS"
   },
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "flutter",
      "sym" : "FLUT",
      "ticker" : "FLUT"
   },
   {
      "bench" : false,
      "cur" : "GBX",
      "slug" : "entain",
      "sym" : "ENT.L",
      "ticker" : "ENT"
   },
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "draftkings",
      "sym" : "DKNG",
      "ticker" : "DKNG"
   },
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "super-group",
      "sym" : "SGHC",
      "ticker" : "SGHC"
   },
   {
      "bench" : false,
      "cur" : "GBX",
      "slug" : "evoke",
      "sym" : "EVOK.L",
      "ticker" : "EVOK"
   },
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "electronic-arts",
      "sym" : "EA",
      "ticker" : "EA"
   },
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "spotify",
      "sym" : "SPOT",
      "ticker" : "SPOT"
   },
   {
      "bench" : false,
      "cur" : "GBX",
      "slug" : "playtech",
      "sym" : "PTEC.L",
      "ticker" : "PTEC"
   },
   {
      "bench" : false,
      "cur" : "EUR",
      "slug" : "fdj-united",
      "sym" : "FDJU.PA",
      "ticker" : "FDJU"
   },
   {
      "bench" : false,
      "cur" : "EUR",
      "slug" : "lottomatica",
      "sym" : "LTMC.MI",
      "ticker" : "LTMC"
   },
   {
      "bench" : false,
      "cur" : "SEK",
      "slug" : "betsson",
      "sym" : "BETS-B.ST",
      "ticker" : "BETS"
   },
   {
      "bench" : false,
      "cur" : "SEK",
      "slug" : "kambi",
      "sym" : "KAMBI.ST",
      "ticker" : "KAMBI"
   },
   {
      "bench" : false,
      "cur" : "SEK",
      "slug" : "better-collective",
      "sym" : "BETCO.ST",
      "ticker" : "BETCO"
   },
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "gambling-com",
      "sym" : "GAMB",
      "ticker" : "GAMB"
   },
   {
      "bench" : false,
      "cur" : "EUR",
      "slug" : "allwyn",
      "sym" : "ALWN.AT",
      "ticker" : "ALWN"
   },
   {
      "bench" : false,
      "cur" : "SEK",
      "slug" : "catena-media",
      "sym" : "CTM.ST",
      "ticker" : "CTM"
   },
   {
      "bench" : false,
      "cur" : "SEK",
      "slug" : "raketech",
      "sym" : "RAKE.ST",
      "ticker" : "RAKE"
   },
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "codere-online",
      "sym" : "CDRO",
      "ticker" : "CDRO"
   },
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "rush-street",
      "sym" : "RSI",
      "ticker" : "RSI"
   },
   {
      "bench" : false,
      "cur" : "EUR",
      "slug" : "basicnet",
      "sym" : "BAN.MI",
      "ticker" : "BAN"
   },
   {
      "bench" : false,
      "cur" : "JPY",
      "slug" : "konami",
      "sym" : "9766.T",
      "ticker" : "9766"
   },
   {
      "bench" : false,
      "cur" : "USD",
      "slug" : "stubhub",
      "sym" : "STUB",
      "ticker" : "STUB"
   },
   {
      "bench" : false,
      "cur" : "EUR",
      "slug" : "cts-eventim",
      "sym" : "EVD.DE",
      "ticker" : "EVD"
   },
   {
      "bench" : true,
      "cur" : "USD",
      "slug" : "sp-500",
      "sym" : "^GSPC",
      "ticker" : "S&P 500"
   },
   {
      "bench" : true,
      "cur" : "USD",
      "slug" : "ftse-100",
      "sym" : "^FTSE",
      "ticker" : "FTSE 100"
   },
   {
      "bench" : true,
      "cur" : "USD",
      "slug" : "eur-usd",
      "sym" : "EURUSD=X",
      "ticker" : "EUR/USD"
   }
];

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
