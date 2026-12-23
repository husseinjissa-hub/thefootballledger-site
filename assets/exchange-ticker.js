/* The Football Ledger — site-wide markets ticker.
   Hydrates the #flTicker strip on every page. Tries the live quotes
   endpoint (/api/quotes); if that is not wired yet, falls back to the
   sample baselines in /content/exchange.json so the bar always moves.
   Deliberately tiny and non-blocking. */
(function () {
  var el = document.getElementById('flTicker');
  if (!el) return;
  var track = document.getElementById('flTickerTrack');
  if (!track) return;

  function fmt(n) {
    if (n == null || isNaN(n)) return '—';
    n = +n;
    return n >= 1000 ? n.toLocaleString(undefined, { maximumFractionDigits: 0 })
         : n >= 100  ? n.toFixed(2)
         : n >= 1    ? n.toFixed(2)
                     : n.toFixed(4);
  }
  function sym(cur) {
    return cur === 'USD' ? '$' : cur === 'EUR' ? '€' : cur === 'GBP' ? '£'
         : cur === 'GBX' ? '' : cur === 'DKK' ? '' : cur === 'TRY' ? '₺'
         : cur === 'AUD' ? 'A$' : '';
  }
  function item(d) {
    var up = (d.pct || 0) >= 0;
    var cls = d.bench ? 'fl-ti bench' : 'fl-ti';
    var price = (d.cur === 'GBX' ? fmt(d.px) + 'p' : sym(d.cur) + fmt(d.px));
    var pct = (up ? '+' : '−') + Math.abs(d.pct || 0).toFixed(2) + '%';
    return '<span class="' + cls + '">'
      + '<span class="s">' + d.label + '</span>'
      + '<span class="p">' + price + '</span>'
      + '<span class="c ' + (up ? 'up' : 'down') + '"><span class="a">' + (up ? '▲' : '▼') + '</span> ' + pct + '</span>'
      + '</span>';
  }
  function render(list) {
    if (!list || !list.length) return;
    var html = list.map(item).join('');
    track.innerHTML = html + html; // duplicate for a seamless loop
    el.classList.add('run');
  }

  // Deterministic pseudo-random day % from a string, so the fallback looks
  // alive and stable (not all zeros) until real quotes arrive.
  function seededPct(str) {
    var h = 0; for (var i = 0; i < str.length; i++) { h = (h * 31 + str.charCodeAt(i)) | 0; }
    return ((h % 1000) / 1000 * 6.4 - 3.2);
  }

  function fromSample(cfg) {
    var out = [];
    (cfg.benchmarks || []).forEach(function (b) {
      out.push({ label: b.ticker, px: b.sample, pct: seededPct(b.slug), cur: 'USD', bench: true });
    });
    (cfg.constituents || []).forEach(function (c) {
      if (!c.tradable) return;
      out.push({ label: c.ticker, px: c.sample, pct: seededPct(c.slug), cur: c.currency });
    });
    return out;
  }

  function fromQuotes(q) {
    // Shape: { quotes: [ { ticker, price, pct, currency, bench } ] }
    return (q.quotes || []).map(function (r) {
      return { label: r.ticker, px: r.price, pct: (r.pct != null ? r.pct : r.changePct), cur: r.currency, bench: !!(r.bench || r.benchmark) };
    });
  }

  // Live feed → committed end-of-day snapshot → sample.
  fetch('/api/quotes', { headers: { 'accept': 'application/json' } })
    .then(function (r) { if (!r.ok) throw 0; return r.json(); })
    .catch(function () { return fetch('/quotes.json', { headers: { 'accept': 'application/json' } }).then(function (r) { if (!r.ok) throw 0; return r.json(); }); })
    .then(function (q) {
      var list = fromQuotes(q);
      if (list.length) { render(list); return; }
      throw 0;
    })
    .catch(function () {
      fetch('/content/exchange.json')
        .then(function (r) { return r.json(); })
        .then(function (cfg) { render(fromSample(cfg)); })
        .catch(function () { /* leave the strip empty rather than error */ });
    });
})();
