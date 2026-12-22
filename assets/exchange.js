/* The Football Ledger — The Exchange (index page).
   The grouped tables are rendered server-side (build.pl) for SEO and
   no-JS robustness. This script adds the live layer: day-change pills,
   sparklines, the FL index cards, and — when /api/quotes is wired —
   real prices on top of the baked sample baselines. */
(function () {
  var root = document.querySelector('[data-x-index]');
  if (!root) return;

  function seededPct(str) {
    var h = 0; for (var i = 0; i < str.length; i++) { h = (h * 31 + str.charCodeAt(i)) | 0; }
    return ((h % 1000) / 1000 * 6.4 - 3.2);
  }
  function seededSeries(str, last, pct) {
    var prev = last / (1 + pct / 100), out = [], h = 0;
    for (var i = 0; i < str.length; i++) h = (h * 31 + str.charCodeAt(i)) | 0;
    for (var k = 0; k < 24; k++) {
      var t = k / 23;
      h = (h * 1103515245 + 12345) & 0x7fffffff;
      var noise = ((h % 1000) / 1000 - 0.5) * last * 0.012;
      out.push(prev + (last - prev) * t + noise);
    }
    out[out.length - 1] = last;
    return out;
  }
  function sparkSVG(series, up) {
    var w = 72, h = 22, min = Math.min.apply(null, series), max = Math.max.apply(null, series), r = (max - min) || 1;
    var d = series.map(function (v, i) {
      var x = (i / (series.length - 1)) * w, y = h - ((v - min) / r) * h;
      return (i ? 'L' : 'M') + x.toFixed(1) + ' ' + y.toFixed(1);
    }).join(' ');
    var c = up ? 'var(--x-up)' : 'var(--x-down)';
    return '<svg class="x-spark" width="' + w + '" height="' + h + '" viewBox="0 0 ' + w + ' ' + h + '" fill="none">'
      + '<path d="' + d + '" stroke="' + c + '" stroke-width="1.5" stroke-linejoin="round" stroke-linecap="round"/></svg>';
  }
  function money(cur, n) {
    var s = cur === 'USD' ? '$' : cur === 'EUR' ? '€' : cur === 'GBP' ? '£' : cur === 'TRY' ? '₺' : cur === 'AUD' ? 'A$' : '';
    var v = n >= 100 ? n.toFixed(2) : n >= 1 ? n.toFixed(2) : n.toFixed(3);
    return cur === 'GBX' ? v + 'p' : s + v;
  }

  var rows = Array.prototype.slice.call(root.querySelectorAll('tr.tradable'));
  var byScope = {}; // layer -> [pct]

  function hydrateRow(tr, quote) {
    var slug = tr.getAttribute('data-slug');
    var cur = tr.getAttribute('data-cur');
    var px = quote ? quote.price : parseFloat(tr.getAttribute('data-px'));
    var pct = quote ? quote.changePct : seededPct(slug);
    var up = pct >= 0;
    var prev = px / (1 + pct / 100);
    var abs = Math.abs(px - prev);
    var layer = tr.getAttribute('data-layer');
    (byScope[layer] = byScope[layer] || []).push(pct);
    (byScope.all = byScope.all || []).push(pct);

    var pxCell = tr.querySelector('.x-px'); if (pxCell) pxCell.textContent = money(cur, px);
    var absCell = tr.querySelector('.x-chgabs');
    if (absCell) { absCell.textContent = (up ? '+' : '−') + (abs >= 1 ? abs.toFixed(2) : abs.toFixed(3)); absCell.className = 'x-num x-chgabs ' + (up ? 'x-up' : 'x-down'); }
    var chg = tr.querySelector('.x-chg');
    if (chg) { chg.textContent = (up ? '+' : '−') + Math.abs(pct).toFixed(2) + '%'; chg.className = 'x-chg ' + (up ? 'up' : 'down'); }
    var sp = tr.querySelector('.x-spark-cell');
    if (sp) sp.innerHTML = sparkSVG(seededSeries(slug, px, pct), up);
  }

  function fillCards() {
    var cards = root.querySelectorAll('.x-card[data-scope]');
    Array.prototype.forEach.call(cards, function (card) {
      var scope = card.getAttribute('data-scope');
      var arr = byScope[scope] || [];
      if (!arr.length) return;
      var avg = arr.reduce(function (s, v) { return s + v; }, 0) / arr.length;
      var up = avg >= 0;
      var base = card.getAttribute('data-base') || '1000';
      var val = card.querySelector('.x-card-val'), chg = card.querySelector('.x-card-chg');
      if (val) val.textContent = (+base * (1 + avg / 100)).toFixed(2);
      if (chg) { chg.textContent = (up ? '▲ +' : '▼ −') + Math.abs(avg).toFixed(2) + '%'; chg.className = 'x-card-chg ' + (up ? 'x-up' : 'x-down'); }
    });
  }

  function run(quotes) {
    var map = {};
    (quotes || []).forEach(function (q) { map[q.slug] = q; });
    rows.forEach(function (tr) { hydrateRow(tr, map[tr.getAttribute('data-slug')]); });
    fillCards();
  }

  fetch('/api/quotes', { headers: { accept: 'application/json' } })
    .then(function (r) { if (!r.ok) throw 0; return r.json(); })
    .then(function (q) { run(q.quotes || []); })
    .catch(function () { run(null); });
})();
