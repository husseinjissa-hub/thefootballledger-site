/* The Football Ledger — The Exchange (index page).
   The grouped tables are rendered server-side (build.pl) for SEO and
   no-JS robustness. This script adds the live layer: day-change pills,
   sparklines, the FL index cards, and — when /api/quotes is wired —
   real prices on top of the baked sample baselines. */

/* Shared live-quotes loader — runs on every Exchange page (index, detail,
   compare) so each controller can overlay real end-of-day data. Tries the
   serverless feed first (fresh daily on Vercel), then the committed
   /quotes.json snapshot. Resolves to { quotes: [...] } or rejects. */
window.__xQuotes = fetch('/api/quotes', { headers: { accept: 'application/json' } })
  .then(function (r) { if (!r.ok) throw 0; return r.json(); })
  .catch(function () { return fetch('/quotes.json', { headers: { accept: 'application/json' } }).then(function (r) { if (!r.ok) throw 0; return r.json(); }); });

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
  var movers = []; // {slug,name,ticker,pct,badge}

  function hydrateRow(tr, quote) {
    var slug = tr.getAttribute('data-slug');
    var cur = tr.getAttribute('data-cur');
    var hasPx = quote && quote.price != null;
    var px = hasPx ? quote.price : parseFloat(tr.getAttribute('data-px'));
    var pct = (quote && quote.pct != null) ? quote.pct : null;
    var layer = tr.getAttribute('data-layer');

    var pxCell = tr.querySelector('.x-px'); if (pxCell) pxCell.textContent = money(cur, px);

    // No real day move (price-only name, or quotes unavailable): show the price
    // but a neutral "—" change, and keep it out of movers and the scope averages.
    if (pct == null) {
      var absN = tr.querySelector('.x-chgabs'); if (absN) { absN.textContent = '—'; absN.className = 'x-num x-chgabs'; }
      var chgN = tr.querySelector('.x-chg'); if (chgN) { chgN.textContent = '—'; chgN.className = 'x-chg'; }
      var spN = tr.querySelector('.x-spark-cell'); if (spN) spN.innerHTML = '';
      return;
    }

    var up = pct >= 0;
    var prev = px / (1 + pct / 100);
    var abs = Math.abs(px - prev);
    (byScope[layer] = byScope[layer] || []).push(pct);
    (byScope.all = byScope.all || []).push(pct);

    var absCell = tr.querySelector('.x-chgabs');
    if (absCell) { absCell.textContent = (up ? '+' : '−') + (abs >= 1 ? abs.toFixed(2) : abs.toFixed(3)); absCell.className = 'x-num x-chgabs ' + (up ? 'x-up' : 'x-down'); }
    var chg = tr.querySelector('.x-chg');
    if (chg) { chg.textContent = (up ? '+' : '−') + Math.abs(pct).toFixed(2) + '%'; chg.className = 'x-chg ' + (up ? 'up' : 'down'); }
    var sp = tr.querySelector('.x-spark-cell');
    if (sp) sp.innerHTML = sparkSVG(seededSeries(slug, px, pct), up);
    var nmEl = tr.querySelector('.x-co-name'), tkEl = tr.querySelector('.x-tkr'), bg = tr.querySelector('.x-logo, .x-mono');
    movers.push({ slug: slug, name: nmEl ? nmEl.textContent : slug, ticker: tkEl ? tkEl.textContent : '', pct: pct, badge: bg ? bg.outerHTML : '' });
  }

  function buildMovers() {
    var host = document.getElementById('xMovers'); if (!host || !movers.length) return;
    var sorted = movers.slice().sort(function (a, b) { return b.pct - a.pct; });
    var gain = sorted.slice(0, 5), lose = sorted.slice(-5).reverse();
    function rowHtml(m) {
      var up = m.pct >= 0;
      return '<a class="x-mover" href="/exchange/' + m.slug + '">' + m.badge
        + '<span class="x-mover-nm">' + m.name + '<em>' + m.ticker + '</em></span>'
        + '<span class="x-chg ' + (up ? 'up' : 'down') + '">' + (up ? '+' : '−') + Math.abs(m.pct).toFixed(2) + '%</span></a>';
    }
    host.innerHTML = '<div class="x-movers-grid">'
      + '<div class="x-movers-col"><h3 class="x-movers-h">Biggest gainers</h3>' + gain.map(rowHtml).join('') + '</div>'
      + '<div class="x-movers-col"><h3 class="x-movers-h">Biggest fallers</h3>' + lose.map(rowHtml).join('') + '</div></div>';
  }

  function fillCards() {
    var cards = root.querySelectorAll('.x-card[data-scope]');
    Array.prototype.forEach.call(cards, function (card) {
      var scope = card.getAttribute('data-scope');
      var arr = byScope[scope] || [];
      if (!arr.length) return;
      var avg = arr.reduce(function (s, v) { return s + v; }, 0) / arr.length;
      var up = avg >= 0;
      var val = card.querySelector('.x-card-val'), chg = card.querySelector('.x-card-chg');
      // Cards show TODAY's move for each segment (a daily snapshot) — NOT the running
      // index level the hero shows. Showing a plain % avoids any clash with the index.
      if (val) { val.textContent = (up ? '+' : '−') + Math.abs(avg).toFixed(2) + '%'; val.className = 'x-card-val x-num ' + (up ? 'x-up' : 'x-down'); }
      if (chg) { chg.textContent = 'today'; chg.className = 'x-card-chg x-card-today'; }
    });
    // Index-backed cards (All listed, Clubs) read their OWN index's last daily step
    // (fl-index / fl-clubs-index .json) — the same source and calc as the hero's 1D —
    // so each card's 'today' always equals the hero when that index is selected.
    // The other segment cards keep the live equal-weight quote average above.
    var idxCards = root.querySelectorAll('.x-card[data-index]');
    Array.prototype.forEach.call(idxCards, function (card) {
      var slug = card.getAttribute('data-index');
      fetch('/data/hist/' + encodeURIComponent(slug) + '.json', { headers: { accept: 'application/json' } })
        .then(function (r) { return r.ok ? r.json() : null; })
        .then(function (doc) {
          if (!doc || !doc.d || doc.d.length < 2) return;
          var d = doc.d, a = d[d.length - 2][1], b = d[d.length - 1][1];
          if (!(a > 0)) return;
          var pc = (b / a - 1) * 100, up = pc >= 0;
          var val = card.querySelector('.x-card-val'), chg = card.querySelector('.x-card-chg');
          if (val) { val.textContent = (up ? '+' : '−') + Math.abs(pc).toFixed(2) + '%'; val.className = 'x-card-val x-num ' + (up ? 'x-up' : 'x-down'); }
          if (chg) { chg.textContent = 'today'; chg.className = 'x-card-chg x-card-today'; }
        })
        .catch(function () {});
    });
  }

  function run(quotes) {
    var map = {};
    (quotes || []).forEach(function (q) { map[q.slug] = q; });
    movers.length = 0;
    rows.forEach(function (tr) { hydrateRow(tr, map[tr.getAttribute('data-slug')]); });
    fillCards();
    buildMovers();
  }

  // Consume the shared live-quotes loader; fall back to sample on failure.
  window.__xQuotes.then(function (q) { run(q.quotes || []); }).catch(function () { run(null); });
})();

/* ===========================================================================
   Shared chart engine (dependency-free SVG) + detail & compare controllers.
   Draws a line/area chart with a hover crosshair that reads out the point
   under the cursor. Uses sample series until /api/history is wired.
   =========================================================================== */
(function () {
  var SVGNS = 'http://www.w3.org/2000/svg';
  var RANGE_PTS = { '1D': 27, '1W': 35, '1M': 22, '3M': 66, '6M': 130, '1Y': 252, '5Y': 260, 'Max': 300 };
  var RANGE_DAYS = { '1D': 1, '1W': 7, '1M': 30, '3M': 91, '6M': 182, '1Y': 365, '5Y': 1825, 'Max': 3650 };
  var PALETTE = ['#0C3028', '#2563A8', '#C2772A', '#6D4C9F', '#1E7A4D', '#B23B30'];

  function hash(str) { var h = 0; for (var i = 0; i < str.length; i++) h = (h * 31 + str.charCodeAt(i)) | 0; return h; }
  function money(cur, n) {
    var s = cur === 'USD' ? '$' : cur === 'EUR' ? '€' : cur === 'GBP' ? '£' : cur === 'TRY' ? '₺' : cur === 'AUD' ? 'A$' : '';
    var v = n >= 100 ? n.toFixed(2) : n >= 1 ? n.toFixed(2) : n.toFixed(3);
    return cur === 'GBX' ? v + 'p' : s + v;
  }
  // Deterministic daily series ending at `last`, over `days`, with `n` points.
  function series(slug, last, rangeKey) {
    var n = RANGE_PTS[rangeKey] || 120, days = RANGE_DAYS[rangeKey] || 365;
    if (rangeKey === 'YTD') days = Math.max(14, Math.round((Date.now() - new Date(new Date().getFullYear(), 0, 1).getTime()) / 864e5));
    var h = hash(slug + rangeKey) & 0x7fffffff;
    function rnd() { h = (h * 1103515245 + 12345) & 0x7fffffff; return h / 0x7fffffff; }
    var vals = [0], drift = (rnd() - 0.45) * 0.0015;
    for (var i = 1; i < n; i++) vals.push(vals[i - 1] + drift + (rnd() - 0.5) * 0.028);
    // normalise so the last cumulative return maps to `last`, scale around it
    var endLog = vals[n - 1];
    var now = Date.now(), msPer = days * 864e5 / (n - 1), out = [];
    for (var k = 0; k < n; k++) {
      var price = last * Math.exp(vals[k] - endLog);
      out.push({ t: now - (n - 1 - k) * msPer, v: price });
    }
    out[n - 1].v = last;
    return out;
  }
  function fmtDate(ms, rangeKey) {
    var d = new Date(ms);
    var mon = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'][d.getMonth()];
    // 1D on real end-of-day data lands on UTC-midnight stamps — show the date, not a clock time.
    // Synthetic intraday points (no history) fall on other times, so keep HH:MM for them.
    if (rangeKey === '1D') return (d.getUTCHours() === 0 && d.getUTCMinutes() === 0) ? (d.getUTCDate() + ' ' + ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'][d.getUTCMonth()]) : (('0' + d.getHours()).slice(-2) + ':' + ('0' + d.getMinutes()).slice(-2));
    if (rangeKey === '5Y' || rangeKey === 'Max') return mon + ' ’' + String(d.getFullYear()).slice(2);
    return d.getDate() + ' ' + mon;
  }
  function el(name, attrs) { var e = document.createElementNS(SVGNS, name); for (var k in attrs) e.setAttribute(k, attrs[k]); return e; }

  // ---- Real price history (data/hist/<slug>.json: {d:[[ts_s,close]…] 1y daily, w:[…] 5y weekly}) ----
  var histCache = {};
  function loadHist(slug) {
    if (histCache[slug]) return histCache[slug];
    var p = fetch('/data/hist/' + encodeURIComponent(slug) + '.json', { headers: { accept: 'application/json' } })
      .then(function (r) { if (!r.ok) throw 0; return r.json(); })
      .catch(function () { return null; });
    histCache[slug] = p; return p;
  }
  // Points [{t:ms,v}] for a range from a history doc. Daily for ≤1Y, weekly for 5Y/Max.
  function histPoints(doc, rangeKey) {
    if (!doc) return null;
    var useWeekly = (rangeKey === '5Y' || rangeKey === 'Max');
    var arr = useWeekly ? doc.w : doc.d;
    if ((!arr || arr.length < 2)) arr = (doc.w && doc.w.length >= 2) ? doc.w : doc.d;
    if (!arr || arr.length < 2) return null;
    var pts = arr.map(function (p) { return { t: p[0] * 1000, v: p[1] }; });
    if (useWeekly) return pts;
    if (rangeKey === '1D') return pts.slice(-2);
    if (rangeKey === 'YTD') {
      var lp = pts[pts.length - 1].t, jan1 = new Date(new Date(lp).getFullYear(), 0, 1).getTime();
      var y = pts.filter(function (p) { return p.t >= jan1; });
      return y.length >= 2 ? y : pts.slice(-2);
    }
    var days = RANGE_DAYS[rangeKey] || 365;
    var cutoff = pts[pts.length - 1].t - days * 864e5;
    var out = pts.filter(function (p) { return p.t >= cutoff; });
    if (out.length < 2) out = pts.slice(-Math.max(2, Math.round(days / 7)));
    return out;
  }
  // Resample a {t,v} series onto N evenly-spaced points over [t0,t1] (linear interp).
  function resampleTo(pts, t0, t1, n) {
    if (!pts || pts.length < 2 || t1 <= t0) return pts;
    var out = [], j = 0;
    for (var i = 0; i < n; i++) {
      var t = t0 + (t1 - t0) * i / (n - 1);
      while (j < pts.length - 2 && pts[j + 1].t < t) j++;
      var a = pts[j], b = pts[j + 1] || a;
      var f = (b.t === a.t) ? 0 : (t - a.t) / (b.t - a.t);
      if (f < 0) f = 0; if (f > 1) f = 1;
      out.push({ t: t, v: a.v + (b.v - a.v) * f });
    }
    return out;
  }

  // Draw one or more series into `svg`. seriesList: [{label,color,points,cur}].
  // `rebase` true → index each series to 1,000 at its first point (compare view).
  function Chart(container, opts) {
    this.container = container;
    this.svg = container.querySelector('.x-chart-svg');
    this.label = container.querySelector('.x-cross-label');
    this.opts = opts || {};
    this.pad = { l: 10, r: 52, t: 12, b: 22 };
    var self = this;
    container.addEventListener('pointermove', function (e) { self.onMove(e); });
    container.addEventListener('pointerleave', function () { self.onLeave(); });
    window.addEventListener('resize', function () { self.redraw(); });
  }
  Chart.prototype.set = function (seriesList, rangeKey) { this.data = seriesList; this.rangeKey = rangeKey; this.redraw(); };
  Chart.prototype.redraw = function () {
    var svg = this.svg, data = this.data; if (!data || !data.length) return;
    var W = this.container.clientWidth, H = this.container.clientHeight;
    if (!W || !H) return;
    svg.setAttribute('viewBox', '0 0 ' + W + ' ' + H);
    while (svg.firstChild) svg.removeChild(svg.firstChild);
    var pad = this.pad, rebase = this.opts.rebase;
    var plotW = W - pad.l - pad.r, plotH = H - pad.t - pad.b;
    var N = data[0].points.length;
    // transform values (rebase for compare)
    var tf = data.map(function (s) {
      var base = rebase ? s.points[0].v : 1;
      // Compare rebases every line to 1,000 at the start of the range — the SAME base
      // as the Football Ledger Index, so the whole Exchange speaks one language.
      return s.points.map(function (p) { return rebase ? (p.v / base) * 1000 : p.v; });
    });
    var min = Infinity, max = -Infinity;
    tf.forEach(function (arr) { arr.forEach(function (v) { if (v < min) min = v; if (v > max) max = v; }); });
    var span = (max - min) || 1; min -= span * 0.08; max += span * 0.08; span = max - min;
    var X = function (i) { return pad.l + (i / (N - 1)) * plotW; };
    var Y = function (v) { return pad.t + (1 - (v - min) / span) * plotH; };
    this._X = X; this._Y = Y; this._tf = tf; this._min = min; this._span = span;
    // gridlines + price axis
    for (var g = 0; g <= 4; g++) {
      var gv = min + (span * g / 4), gy = Y(gv);
      svg.appendChild(el('line', { class: 'ax', x1: pad.l, y1: gy, x2: pad.l + plotW, y2: gy }));
      var t = el('text', { class: 'axlab', x: pad.l + plotW + 6, y: gy + 3 });
      t.textContent = rebase ? gv.toFixed(0) : (gv >= 100 ? gv.toFixed(0) : gv.toFixed(2));
      svg.appendChild(t);
    }
    // date axis (up to 3 labels; dedupe when a short range has few points, e.g. 1D = 2 pts)
    var lastIdx = -1;
    for (var dI = 0; dI <= 2; dI++) {
      var idx = Math.round(dI / 2 * (N - 1));
      if (idx === lastIdx) continue; lastIdx = idx;
      var anc = idx === 0 ? 'start' : idx === N - 1 ? 'end' : 'middle';
      var dt = el('text', { class: 'axlab', x: X(idx), y: H - 6, 'text-anchor': anc });
      dt.textContent = fmtDate(data[0].points[idx].t, this.rangeKey);
      svg.appendChild(dt);
    }
    // series paths
    data.forEach(function (s, si) {
      var d = tf[si].map(function (v, i) { return (i ? 'L' : 'M') + X(i).toFixed(1) + ' ' + Y(v).toFixed(1); }).join(' ');
      if (data.length === 1) {
        var area = d + ' L' + X(N - 1).toFixed(1) + ' ' + (pad.t + plotH) + ' L' + X(0).toFixed(1) + ' ' + (pad.t + plotH) + ' Z';
        var grad = 'xg' + Math.abs(hash(s.label)) % 9999;
        var defs = el('defs', {}); var lg = el('linearGradient', { id: grad, x1: 0, y1: 0, x2: 0, y2: 1 });
        lg.appendChild(el('stop', { offset: 0, 'stop-color': s.color, 'stop-opacity': 0.16 }));
        lg.appendChild(el('stop', { offset: 1, 'stop-color': s.color, 'stop-opacity': 0 }));
        defs.appendChild(lg); svg.appendChild(defs);
        svg.appendChild(el('path', { d: area, fill: 'url(#' + grad + ')', stroke: 'none' }));
      }
      svg.appendChild(el('path', { d: d, fill: 'none', stroke: s.color, 'stroke-width': 1.6, 'stroke-linejoin': 'round', 'stroke-linecap': 'round' }));
    });
    // crosshair holders
    this._cline = el('line', { class: 'crossline', x1: 0, y1: pad.t, x2: 0, y2: pad.t + plotH, opacity: 0 });
    svg.appendChild(this._cline);
    this._dots = data.map(function (s) { var c = el('circle', { class: 'crossdot', r: 3.5, fill: s.color, opacity: 0 }); svg.appendChild(c); return c; });
  };
  Chart.prototype.onMove = function (e) {
    if (!this.data) return;
    var rect = this.container.getBoundingClientRect();
    var x = e.clientX - rect.left, pad = this.pad;
    var plotW = this.container.clientWidth - pad.l - pad.r, N = this.data[0].points.length;
    var i = Math.round(((x - pad.l) / plotW) * (N - 1));
    if (i < 0) i = 0; if (i > N - 1) i = N - 1;
    var X = this._X(i);
    this._cline.setAttribute('x1', X); this._cline.setAttribute('x2', X); this._cline.setAttribute('opacity', 1);
    var self = this, html = '<span class="d">' + fmtDate(this.data[0].points[i].t, this.rangeKey) + '</span>';
    this.data.forEach(function (s, si) {
      var v = self._tf[si][i], y = self._Y(v);
      self._dots[si].setAttribute('cx', X); self._dots[si].setAttribute('cy', y); self._dots[si].setAttribute('opacity', 1);
      var shown = self.opts.rebase ? (v.toFixed(1)) : money(s.cur, s.points[i].v);
      html += '<span style="color:' + s.color + '">' + (self.data.length > 1 ? s.label + ' ' : '') + shown + '</span>' + (si < self.data.length - 1 ? '  ' : '');
    });
    this.label.innerHTML = html; this.label.classList.add('on');
  };
  Chart.prototype.onLeave = function () {
    if (this._cline) this._cline.setAttribute('opacity', 0);
    if (this._dots) this._dots.forEach(function (d) { d.setAttribute('opacity', 0); });
    if (this.label) this.label.classList.remove('on');
  };

  function wireRanges(container, cb) {
    var btns = container.querySelectorAll('.x-range');
    Array.prototype.forEach.call(btns, function (b) {
      b.addEventListener('click', function () {
        Array.prototype.forEach.call(btns, function (x) { x.classList.remove('active'); });
        b.classList.add('active'); cb(b.getAttribute('data-range'));
      });
    });
  }
  // Expose the chart engine for the standalone Fan Tokens module (separate IIFE).
  try { window.__xChart = Chart; window.__xResample = resampleTo; window.__xPalette = PALETTE; } catch (e) {}

  // ---------------- Ledger Football Index hero (on the index page) ----------------
  (function () {
    var host = document.querySelector('[data-x-index-hero]'); if (!host) return;
    var trs = document.querySelectorAll('[data-x-index] tr.tradable'); if (!trs.length) return;
    var members = Array.prototype.map.call(trs, function (tr) { return { slug: tr.getAttribute('data-slug'), px: parseFloat(tr.getAttribute('data-px')), layer: tr.getAttribute('data-layer') }; });
    var idxSlug = 'fl-index';
    // Members behind the currently-selected index (all listed, or clubs-only).
    function memberSet() {
      if (idxSlug === 'fl-clubs-index') { var c = members.filter(function (m) { return m.layer === '3'; }); if (c.length) return c; }
      return members;
    }
    function indexSeries(rangeKey) {
      var mem = memberSet();
      var per = mem.map(function (m) { var s = series(m.slug, m.px, rangeKey), b = s[0].v; return s.map(function (p) { return p.v / b * 100; }); });
      var t0 = series(mem[0].slug, mem[0].px, rangeKey), N = per[0].length, out = [];
      for (var i = 0; i < N; i++) { var sum = 0; for (var k = 0; k < per.length; k++) sum += per[k][i]; out.push({ t: t0[i].t, v: sum / per.length * 10 }); }
      return out;
    }
    // Line (and its area fill) is coloured by direction: green when the window is up,
    // red when it is down — matches the up/down tokens in exchange.css.
    function lineColor(up){ var dark = document.documentElement.getAttribute('data-theme')==='dark'; return up ? (dark?'#3FDC7E':'#13A54B') : (dark?'#FF6B5B':'#E23A2B'); }
    var chart = new Chart(document.getElementById('xIndexChart'), {});
    var val = host.querySelector('.x-ih-val'), chg = host.querySelector('.x-ih-chg');
    var labelEl = host.querySelector('.x-ih-label'), subEl = host.querySelector('.x-ih-sub');
    var idxDoc = null;
    function pointsFor(rk) { if (idxDoc) { var rp = histPoints(idxDoc, rk); if (rp) return rp; } return indexSeries(rk); }
    function render(rk) {
      var points = pointsFor(rk);
      var last = points[points.length - 1].v, first = points[0].v, pc = (last / first - 1) * 100, up = pc >= 0;
      chart.set([{ label: 'FL', color: lineColor(up), cur: '', points: points }], rk);
      if (val) val.textContent = last.toFixed(1);
      if (chg) { chg.textContent = (up ? '▲ +' : '▼ −') + Math.abs(pc).toFixed(2) + '%  ' + rk; chg.classList.remove('x-up', 'x-down'); chg.classList.add(up ? 'x-up' : 'x-down'); }
    }
    function curRK() { var on = host.querySelector('.x-range.active'); return on ? on.getAttribute('data-range') : '1Y'; }
    wireRanges(host, render);
    render('1Y'); // instant synthetic baseline; replaced by real data below
    loadHist(idxSlug).then(function (doc) { idxDoc = doc; render(curRK()); });

    // Toggle the hero between the all-listed index and the clubs-only index.
    var tabs = host.querySelectorAll('.x-ih-tab');
    Array.prototype.forEach.call(tabs, function (tab) {
      tab.addEventListener('click', function () {
        if (tab.classList.contains('active')) return;
        Array.prototype.forEach.call(tabs, function (t) { t.classList.remove('active'); });
        tab.classList.add('active');
        idxSlug = tab.getAttribute('data-index');
        if (labelEl) labelEl.innerHTML = tab.getAttribute('data-label');
        if (subEl) subEl.innerHTML = tab.getAttribute('data-sub');
        idxDoc = null;
        render(curRK()); // layer-filtered synthetic baseline while the real series loads
        loadHist(idxSlug).then(function (doc) { idxDoc = doc; render(curRK()); });
      });
    });
  })();

  // ---------------- Detail page ----------------
  (function () {
    var root = document.querySelector('[data-x-detail]'); if (!root) return;
    var slug = root.getAttribute('data-slug'), cur = root.getAttribute('data-cur');
    var px = parseFloat(root.getAttribute('data-px'));
    var chart = new Chart(document.getElementById('xChart'), {});
    // Line colour follows the window's direction: green up, red down.
    function lineColor(up){ var dark = document.documentElement.getAttribute('data-theme')==='dark'; return up ? (dark?'#3FDC7E':'#13A54B') : (dark?'#FF6B5B':'#E23A2B'); }
    var histDoc = null;
    function pointsFor(rangeKey) { if (histDoc) { var rp = histPoints(histDoc, rangeKey); if (rp) return rp; } return series(slug, px, rangeKey); }
    function curRange() { var on = root.querySelector('.x-range.active'); return on ? on.getAttribute('data-range') : '1Y'; }
    function draw(rangeKey) { var pts = pointsFor(rangeKey); var up = pts.length ? pts[pts.length-1].v >= pts[0].v : true; chart.set([{ label: root.getAttribute('data-ticker'), color: lineColor(up), cur: cur, points: pts }], rangeKey); }
    wireRanges(root, draw); draw('1Y');

    // quote change + stats (sample: deterministic day move)
    function seededPct(s) { var h = hash(s); return ((h % 1000) / 1000 * 6.4 - 3.2); }
    var pct = seededPct(slug), up = pct >= 0, prev = px / (1 + pct / 100), abs = Math.abs(px - prev);
    var chg = root.querySelector('.x-d-chg');
    if (chg) { chg.textContent = (up ? '▲ +' : '▼ −') + Math.abs(abs).toFixed(2) + '  (' + (up ? '+' : '−') + Math.abs(pct).toFixed(2) + '%)'; chg.classList.add(up ? 'x-up' : 'x-down'); }
    var yr = series(slug, px, '1Y').map(function (p) { return p.v; });
    var lo = Math.min.apply(null, yr), hi = Math.max.apply(null, yr);
    function setStat(cls, val) { var n = root.querySelector('.' + cls); if (n) n.textContent = val; }
    setStat('x-st-prev', money(cur, prev));
    setStat('x-st-open', money(cur, prev * (1 + (seededPct(slug + 'o') / 400))));
    setStat('x-st-range', money(cur, Math.min(px, prev)) + ' – ' + money(cur, Math.max(px, prev)));
    setStat('x-st-52', money(cur, lo) + ' – ' + money(cur, hi));

    // Real price history: redraw the chart from actual closes and set a real
    // 52-week range from the daily series.
    loadHist(slug).then(function (doc) {
      // No history file at all (404), or only a single close, means there is no
      // real series — hide the chart and range buttons rather than drawing an
      // indicative (synthetic) curve. (A name whose feed history is unreliable is
      // served with no history file, so it lands here and shows price-only.)
      var enough = doc && ((doc.d && doc.d.length >= 2) || (doc.w && doc.w.length >= 2));
      if (!enough) {
        var cEl = document.getElementById('xChart'); if (cEl) cEl.style.display = 'none';
        var rEl = root.querySelector('.x-ranges'); if (rEl) rEl.style.display = 'none';
        setStat('x-st-52', '—');
        return;
      }
      histDoc = doc;
      if (doc.d && doc.d.length) {
        var lo2 = Infinity, hi2 = -Infinity, cut = doc.d[doc.d.length - 1][0] - 365 * 86400;
        doc.d.forEach(function (p) { if (p[0] >= cut) { if (p[1] < lo2) lo2 = p[1]; if (p[1] > hi2) hi2 = p[1]; } });
        if (isFinite(lo2) && isFinite(hi2)) setStat('x-st-52', money(cur, lo2) + ' – ' + money(cur, hi2));
      }
      draw(curRange());
    });

    // Overlay the live end-of-day quote (shared promise): real last close, day
    // move, previous close and as-of date. The chart itself is drawn from the
    // real history file above; this just keeps the headline quote in step with
    // the latest snapshot.
    if (window.__xQuotes) window.__xQuotes.then(function (doc) {
      var q = (doc.quotes || []).filter(function (x) { return x.slug === slug; })[0];
      if (!q || q.price == null) return;
      px = q.price;
      var pxEl = root.querySelector('.x-d-px'); if (pxEl) pxEl.textContent = money(cur, px);
      if (q.pct == null) {
        // real price but no series — no day move to show
        if (chg) { chg.textContent = '—'; chg.classList.remove('x-up', 'x-down'); }
        setStat('x-st-prev', '—');
      } else {
        var rpct = q.pct, rup = rpct >= 0;
        var rprev = (q.prevClose != null ? q.prevClose : px / (1 + rpct / 100)), rabs = Math.abs(px - rprev);
        if (chg) { chg.textContent = (rup ? '▲ +' : '▼ −') + rabs.toFixed(2) + '  (' + (rup ? '+' : '−') + Math.abs(rpct).toFixed(2) + '%)'; chg.classList.remove('x-up', 'x-down'); chg.classList.add(rup ? 'x-up' : 'x-down'); }
        setStat('x-st-prev', money(cur, rprev));
      }
      var asofEl = root.querySelector('.x-d-asof'); if (asofEl && q.asof) asofEl.textContent = 'Close ' + q.asof;
      var on = root.querySelector('.x-range.active');
      draw(on ? on.getAttribute('data-range') : '1Y');
    });
  })();

  // ---------------- Compare page ----------------
  (function () {
    var root = document.querySelector('[data-x-compare]'); if (!root) return;
    var chartEl = document.getElementById('xCmpChart'), legend = document.getElementById('xCmpLegend');
    var input = document.getElementById('xCmpSearch'), results = document.getElementById('xCmpResults');
    var uni = []; try { uni = JSON.parse(document.getElementById('xCmpUniverse').textContent); } catch (e) {}
    var byslug = {}; uni.forEach(function (u) { byslug[u.slug] = u; });
    var chart = new Chart(chartEl, { rebase: true });
    var picked = [], rangeKey = '1Y', MAX = 6, buildSeq = 0;
    // Attribution data (biggest +/- drivers per index per window), computed nightly
    // in build_metrics.ps1. Loaded once; the why-box uses it to explain an index move.
    var ATTRIB = null, lastWhyArgs = null;
    fetch('/data/attribution.json', { headers: { accept: 'application/json' } })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (d) { ATTRIB = d; if (lastWhyArgs) renderWhy(lastWhyArgs.sl, lastWhyArgs.snap, lastWhyArgs.rk); })
      .catch(function () {});

    // ---- Soft email-gate: first two names free, email to unlock the rest ----
    var FREE = 2, LOCK_KEY = 'fl_x_unlocked_v1', pendingQueue = [];
    function unlocked() { try { return localStorage.getItem(LOCK_KEY) === '1'; } catch (e) { return true; } }
    // Indices (the FL Index + the segment indices) are a showcase, not premium
    // per-company data, so they never count toward the free limit. Only individual
    // company/club overlays do — so "Compare by segment" (all indices) is free,
    // while a 3rd company still prompts for email.
    function billable(u) { return !(u && u.kind === 'index'); }
    function usedFree() { return picked.filter(billable).length; }
    var gate = document.getElementById('xGate');

    function build() {
      updateURL();
      var whyEl = document.getElementById('xCmpWhy');
      if (!picked.length) {
        chartEl.querySelector('.x-chart-svg').innerHTML = '';
        legend.innerHTML = '<span class="x-stat-k">Search a name above, or pick a quick compare.</span>';
        if (whyEl) whyEl.innerHTML = '';
        return;
      }
      var snap = picked.slice(), rk = rangeKey, myseq = ++buildSeq;
      Promise.all(snap.map(function (p) { return loadHist(p.slug); })).then(function (docs) {
        if (myseq !== buildSeq) return; // a newer build superseded this one
        // Real closes where we have them, synthetic fallback otherwise.
        var raws = snap.map(function (p, i) { return (docs[i] && histPoints(docs[i], rk)) || series(p.slug, p.px, rk); });
        // Align every series onto one grid so the chart (which zips by index)
        // and the rebase-to-100 compare over a shared window.
        var t0 = Math.max.apply(null, raws.map(function (r) { return r[0].t; }));
        var t1 = Math.min.apply(null, raws.map(function (r) { return r[r.length - 1].t; }));
        var aligned = (t1 > t0)
          ? raws.map(function (r) { return resampleTo(r, t0, t1, 120); })
          : raws.map(function (r) { return resampleTo(r, r[0].t, r[r.length - 1].t, 120); });
        var sl = snap.map(function (p, i) { return { label: p.ticker, color: PALETTE[i % PALETTE.length], cur: p.cur, points: aligned[i] }; });
        chart.set(sl, rk);
        legend.innerHTML = sl.map(function (s, i) {
          var pts = s.points, change = (pts[pts.length - 1].v / pts[0].v - 1) * 100;
          return '<span class="x-cmp-leg"><span class="sw" style="background:' + s.color + '"></span>' + snap[i].name
            + ' <span class="v ' + (change >= 0 ? 'x-up' : 'x-down') + '">' + (change >= 0 ? '+' : '−') + Math.abs(change).toFixed(1) + '%</span>'
            + '<span class="x" data-rm="' + i + '" title="Remove">×</span></span>';
        }).join('');
        renderWhy(sl, snap, rk);
      });
    }
    // Data-driven read of the comparison — who led, who trailed, the spread, and
    // when the gap was widest. Straight from the rebased series; states facts, never
    // guesses causes. Built to extend later (pre-written notes / live AI).
    function rangeWord(rk) {
      return { '1W': 'the past week', '1M': 'the past month', '3M': 'the past 3 months', '6M': 'the past 6 months', '1Y': 'the past year', '5Y': 'the past 5 years', 'Max': 'the full history' }[rk] || ('the ' + rk + ' window');
    }
    function fmtPc(x) { return (x >= 0 ? '+' : '−') + Math.abs(x).toFixed(1) + '%'; }
    function fmtPts(x) { return (x >= 0 ? '+' : '−') + Math.abs(x).toFixed(1) + ' pts'; }
    // Of the picked series, the "most parent" index with attribution data: the whole
    // FL index if present, else the first segment/clubs index on the chart.
    function pickAttribSlug(snap) {
      if (!ATTRIB || !ATTRIB.idx) return null;
      var has = function (s) { for (var i = 0; i < snap.length; i++) if (snap[i].slug === s) return true; return false; };
      if (ATTRIB.idx['fl-index'] && has('fl-index')) return 'fl-index';
      for (var i = 0; i < snap.length; i++) if (ATTRIB.idx[snap[i].slug]) return snap[i].slug;
      return null;
    }
    // One data-grounded sentence on what drove the index: its biggest contributors
    // (weight x return) up and down over the window. "pts" = points of the move.
    function renderAttrib(slug, name, rk) {
      var a = ATTRIB && ATTRIB.idx && ATTRIB.idx[slug]; if (!a || !a[rk] || !a[rk].length) return null;
      var items = a[rk]; // sorted by contribution, most positive first
      var ups = items.filter(function (x) { return x.c > 0; }).slice(0, 2);
      var downs = items.filter(function (x) { return x.c < 0; });
      downs = downs.slice(Math.max(0, downs.length - 2)).reverse(); // most negative first
      function fmt(x) { return '<strong>' + x.n + '</strong> (' + fmtPc(x.r) + ', ' + fmtPts(x.c) + ')'; }
      var parts = [];
      if (ups.length) parts.push('lifted most by ' + ups.map(fmt).join(' and '));
      if (downs.length) parts.push((ups.length ? 'and ' : '') + 'weighed down by ' + downs.map(fmt).join(' and '));
      if (!parts.length) return null;
      // "the <name>", but avoid "the The …" when the name already leads with The.
      var disp = /^the\s/i.test(name) ? ('the <strong>' + name.slice(4) + '</strong>') : ('the <strong>' + name + '</strong>');
      return 'Over ' + rangeWord(rk) + ', ' + disp + ' was ' + parts.join(', ') + '.';
    }
    function renderWhy(sl, snap, rk) {
      var whyEl = document.getElementById('xCmpWhy'); if (!whyEl) return;
      if (!sl || sl.length < 2) { whyEl.innerHTML = ''; lastWhyArgs = null; return; }
      lastWhyArgs = { sl: sl, snap: snap, rk: rk };
      var rows = sl.map(function (s, i) {
        var p = s.points; return { name: snap[i].name, color: s.color, chg: (p[p.length - 1].v / p[0].v - 1) * 100 };
      });
      var lead = rows[0], lag = rows[0];
      rows.forEach(function (r) { if (r.chg > lead.chg) lead = r; if (r.chg < lag.chg) lag = r; });
      var spread = lead.chg - lag.chg;
      // Rebase each series to its own start so the "widest gap" reflects performance
      // divergence, not the different absolute levels the indices begin the window at.
      var based = sl.map(function (s) { var b = s.points[0].v || 1; return s.points.map(function (p) { return p.v / b; }); });
      var N = based[0].length, wIdx = 0, wGap = -1;
      for (var k = 0; k < N; k++) {
        var mn = Infinity, mx = -Infinity;
        for (var j = 0; j < based.length; j++) { var v = based[j][k]; if (v < mn) mn = v; if (v > mx) mx = v; }
        if (mx - mn > wGap) { wGap = mx - mn; wIdx = k; }
      }
      var when = fmtDate(sl[0].points[wIdx].t, rk);
      var body;
      if (sl.length === 2) {
        var a = rows[0], b = rows[1], ahead = a.chg >= b.chg ? a : b, behind = a.chg >= b.chg ? b : a;
        body = '<strong>' + ahead.name + '</strong> ' + fmtPc(ahead.chg) + ' vs <strong>' + behind.name + '</strong> ' + fmtPc(behind.chg)
          + ' over ' + rangeWord(rk) + ' — ' + ahead.name + ' ahead by <strong>' + spread.toFixed(1) + ' points</strong>. '
          + 'The two moved closest early on and diverged most around <strong>' + when + '</strong>.';
      } else {
        body = 'Over ' + rangeWord(rk) + ', <strong>' + lead.name + '</strong> leads (' + fmtPc(lead.chg) + ') and <strong>'
          + lag.name + '</strong> trails (' + fmtPc(lag.chg) + ') — a <strong>' + spread.toFixed(0) + '-point</strong> spread across the group. '
          + 'The gap between best and worst was widest around <strong>' + when + '</strong>.';
      }
      // Lead with the data-driven attribution (what drove the index's move), then
      // the head-to-head/leaderboard summary of the picked lines.
      var attribSlug = pickAttribSlug(snap);
      var attribHtml = attribSlug ? renderAttrib(attribSlug, nameForAttrib(attribSlug, snap), rk) : null;
      whyEl.innerHTML = '<div class="x-cmp-why-h">What the data shows</div>'
        + (attribHtml ? '<p class="x-cmp-why-b">' + attribHtml + '</p>' : '')
        + '<p class="x-cmp-why-b">' + body + '</p>';
    }
    function nameForAttrib(slug, snap) {
      for (var i = 0; i < snap.length; i++) if (snap[i].slug === slug) return snap[i].name;
      return slug;
    }
    function updateURL() {
      var q = picked.map(function (p) { return p.slug; }).join(',');
      try { history.replaceState(null, '', q ? (location.pathname + '?p=' + q) : location.pathname); } catch (e) {}
    }
    function add(slug) {
      var u = byslug[slug]; if (!u) return;
      if (picked.some(function (p) { return p.slug === slug; })) return;
      if (picked.length >= MAX) return;
      if (billable(u) && usedFree() >= FREE && !unlocked()) { pendingQueue = [slug]; openGate(); return; }
      picked.push(u); build();
    }
    // Add several at once (presets, shared ?p= links): fill the free slots, then
    // queue the overflow and open the gate. 'silent' loads only the free slots
    // without prompting — used for the default preset on first paint.
    function addMany(slugs, silent) {
      var over = [];
      slugs.forEach(function (s) {
        var u = byslug[s]; if (!u) return;
        if (picked.some(function (p) { return p.slug === s; })) return;
        if (picked.length < MAX && (!billable(u) || usedFree() < FREE || unlocked())) picked.push(u);
        else if (!unlocked()) over.push(s);
      });
      build();
      if (over.length && !unlocked() && !silent) { pendingQueue = over; openGate(); }
    }
    function flushQueue() {
      var q = pendingQueue.slice(); pendingQueue = [];
      q.forEach(function (s) {
        var u = byslug[s];
        if (u && !picked.some(function (p) { return p.slug === s; }) && picked.length < MAX) picked.push(u);
      });
      build();
    }
    function remove(slug) { picked = picked.filter(function (p) { return p.slug !== slug; }); build(); }

    // type-ahead search
    function renderResults(q) {
      q = (q || '').trim().toLowerCase();
      if (!q) { results.classList.remove('on'); results.innerHTML = ''; return; }
      var hits = uni.filter(function (u) {
        return !picked.some(function (p) { return p.slug === u.slug; }) &&
          (u.name.toLowerCase().indexOf(q) >= 0 || u.ticker.toLowerCase().indexOf(q) >= 0);
      }).slice(0, 8);
      if (!hits.length) { results.innerHTML = '<div class="x-cmp-nores">No match</div>'; results.classList.add('on'); return; }
      results.innerHTML = hits.map(function (u) {
        return '<div class="x-cmp-opt" data-slug="' + u.slug + '"><span class="n">' + u.name + '</span><span class="t">' + u.ticker + (u.kind === 'index' ? '' : ' · ' + u.ex) + '</span></div>';
      }).join('');
      results.classList.add('on');
    }
    input.addEventListener('input', function () { renderResults(input.value); });
    input.addEventListener('keydown', function (e) {
      if (e.key === 'Enter') { var first = results.querySelector('.x-cmp-opt'); if (first) { add(first.getAttribute('data-slug')); input.value = ''; renderResults(''); } }
      else if (e.key === 'Escape') { input.value = ''; renderResults(''); }
    });
    results.addEventListener('mousedown', function (e) {
      var opt = e.target.closest ? e.target.closest('.x-cmp-opt') : null; if (!opt) return;
      e.preventDefault(); add(opt.getAttribute('data-slug')); input.value = ''; renderResults('');
    });
    document.addEventListener('click', function (e) { if (!root.querySelector('.x-cmp-searchbar').contains(e.target)) { results.classList.remove('on'); } });

    // presets
    root.querySelectorAll('.x-preset').forEach(function (btn) {
      btn.addEventListener('click', function () {
        root.querySelectorAll('.x-preset').forEach(function (b) { b.classList.remove('on'); });
        btn.classList.add('on');
        picked = []; addMany(btn.getAttribute('data-preset').split(','));
      });
    });
    // remove via legend ×
    legend.addEventListener('click', function (e) {
      var rm = e.target.getAttribute && e.target.getAttribute('data-rm'); if (rm == null) return;
      var p = picked[+rm]; if (p) remove(p.slug);
      root.querySelectorAll('.x-preset').forEach(function (b) { b.classList.remove('on'); });
    });

    wireRanges(root, function (r) { rangeKey = r; build(); });

    // preselect from ?p=slug,slug (shareable), ?a=slug, else a quick-compare
    var mp = location.search.match(/[?&]p=([^&]+)/), ma = location.search.match(/[?&]a=([^&]+)/);
    if (mp) { addMany(decodeURIComponent(mp[1]).split(',')); }
    else if (ma) { add(decodeURIComponent(ma[1])); }
    else { var def = root.querySelector('.x-preset'); if (def) def.click(); }
    build();

    // ---- Gate modal wiring ----
    function openGate() {
      if (!gate) return;
      var m = document.getElementById('xGateMsg'); if (m) { m.textContent = ''; m.className = 'x-gate-msg'; }
      gate.classList.add('on');
      setTimeout(function () { var el = document.getElementById('xGateEmail'); if (el) try { el.focus(); } catch (e) {} }, 30);
    }
    function closeGate() { if (gate) gate.classList.remove('on'); }
    if (gate) {
      var gateForm = document.getElementById('xGateForm'),
          gateEmail = document.getElementById('xGateEmail'),
          gateBtn = document.getElementById('xGateBtn'),
          gateMsg = document.getElementById('xGateMsg'),
          gateHp = document.getElementById('xGateHp'),
          gateX = document.getElementById('xGateX');
      if (gateX) gateX.addEventListener('click', closeGate);
      gate.addEventListener('mousedown', function (e) { if (e.target === gate) closeGate(); });
      document.addEventListener('keydown', function (e) { if (e.key === 'Escape' && gate.classList.contains('on')) closeGate(); });
      if (gateForm) gateForm.addEventListener('submit', function (e) {
        e.preventDefault();
        var email = (gateEmail.value || '').trim();
        if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) {
          gateMsg.className = 'x-gate-msg err'; gateMsg.textContent = 'Please enter a valid email address.'; return;
        }
        // Turnstile token, when the widget is present (the global footer script
        // injects it into .x-gate-form once a site key is configured).
        var gateTw = gateForm.querySelector('.cf-turnstile'), gateToken = '';
        if (gateTw && window.turnstile) {
          gateToken = window.turnstile.getResponse(gateTw) || '';
          if (!gateToken) { gateMsg.className = 'x-gate-msg err'; gateMsg.textContent = 'Please complete the verification, then try again.'; return; }
        }
        gateBtn.disabled = true; gateMsg.className = 'x-gate-msg'; gateMsg.textContent = 'One moment\u2026';
        fetch('/api/subscribe', {
          method: 'POST', headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ email: email, company: (gateHp && gateHp.value) || '', turnstileToken: gateToken })
        }).then(function (r) {
          return r.json().catch(function () { return {}; });
        }).then(function (d) {
          if (d && d.ok) {
            try { localStorage.setItem(LOCK_KEY, '1'); } catch (e) {}
            gateMsg.className = 'x-gate-msg ok';
            gateMsg.textContent = d.subscribed
              ? 'You\u2019re in \u2014 full access unlocked. The Record lands every Monday.'
              : 'You\u2019re in. Check your inbox to confirm your spot on The Record.';
            flushQueue();
            setTimeout(closeGate, 1600);
          } else {
            gateBtn.disabled = false; gateMsg.className = 'x-gate-msg err';
            if (gateTw && window.turnstile) { try { window.turnstile.reset(gateTw); } catch (e) {} }
            gateMsg.textContent = (d && d.error === 'invalid_email')
              ? 'Please enter a valid email address.'
              : (d && d.error === 'turnstile_failed')
              ? 'Verification failed. Please try again.'
              : 'Could not reach the sign-up just now. Please try again in a moment.';
          }
        }).catch(function () {
          gateBtn.disabled = false; gateMsg.className = 'x-gate-msg err';
          gateMsg.textContent = 'Could not reach the sign-up just now. Please try again in a moment.';
        });
      });
    }
  })();
})();

/* ===========================================================================
   Fan Tokens — LIVE via CoinGecko's free public API (display-licensed with
   attribution). Unlike the equities, this needs no paid feed. Client-side
   fetch; graceful fallback if the API is unreachable.
   =========================================================================== */
(function () {
  var root = document.querySelector('[data-x-fantokens]'); if (!root) return;
  var statusEl = document.getElementById('xFtStatus'), table = document.getElementById('xFtTable');
  var tbody = table ? table.querySelector('tbody') : null; if (!tbody) return;
  var ids = []; try { ids = JSON.parse(document.getElementById('xFtIds').textContent); } catch (e) {}
  var Chart = window.__xChart, resampleTo = window.__xResample;
  var PALETTE = window.__xPalette || ['#0C3028', '#2563A8', '#C2772A', '#6D4C9F', '#1E7A4D', '#B23B30'];
  var color = document.documentElement.getAttribute('data-theme') === 'dark' ? '#84B090' : '#0C3028';
  function px(n) { n = +n; return '$' + (n >= 1 ? n.toFixed(2) : n.toFixed(4)); }
  function cap(n) { n = +n || 0; return n >= 1e9 ? '$' + (n / 1e9).toFixed(2) + 'bn' : n >= 1e6 ? '$' + (n / 1e6).toFixed(1) + 'm' : n >= 1e3 ? '$' + (n / 1e3).toFixed(0) + 'k' : '$' + Math.round(n); }
  // A few CoinGecko token images are generic (the Chiliz mark rather than the
  // club crest) — prefer the club's own crest where we have a cleaner source.
  var LOGO_OVERRIDE = {
    'ac-milan-fan-token': 'acmilan.com', 'inter-milan-fan-token': 'inter.it',
    'juventus-fan-token': 'juventus.com', 'napoli-fan-token': 'sscnapoli.it'
  };
  function fav(d) { return 'https://icons.duckduckgo.com/ip3/' + d + '.ico'; }
  function nameOf(c) { return (c.name || '').replace(/ Fan Token$/, '').replace(/ Token$/, ''); }

  // Football grouping for the token list. Any id not listed here falls into
  // 'row' (Rest of the world), so a token added to build.pl never disappears.
  var CAT = {
    europe: ['fc-barcelona-fan-token', 'paris-saint-germain-fan-token', 'juventus-fan-token', 'manchester-city-fan-token', 'ac-milan-fan-token', 'inter-milan-fan-token', 'arsenal-fan-token', 'atletico-madrid', 'as-roma-fan-token', 'lazio-fan-token', 'napoli-fan-token', 'tottenham-hotspur-fc-fan-token', 'aston-villa-fan-token', 'everton-fan-token', 'sevilla-fan-token', 'valencia-cf-fan-token', 'as-monaco-fan-token', 'olympique-de-marseille-fan-token', 'sl-benfica-fan-token', 'fc-porto', 'legia-warsaw-fan-token', 'young-boys-fan-token', 'sint-truidense-voetbalvereniging-fan-token'],
    turkiye: ['galatasaray-fan-token', 'fenerbahce-token', 'trabzonspor-fan-token', 'samsunspor-fan-token', 'alanyaspor-fan-token', 'goztepe-s-k-fan-token', 'istanbul-basaksehir-fan-token'],
    brazil: ['flamengo-fan-token', 's-c-corinthians-fan-token', 'palmeiras-fan-token', 'sao-paulo-fc-fan-token', 'vasco-da-gama-fan-token', 'fluminense-fc-fan-token', 'sc-internacional-fan-token', 'clube-atletico-mineiro-fan-token', 'esporte-clube-bahia-fan-token'],
    national: ['argentine-football-association-fan-token', 'portugal-national-team-fan-token', 'spain-national-fan-token', 'italian-national-football-team-fan-token', 'belgium-fan-token', 'scotland-fan-token', 'croatian-ff-fan-token'],
    platform: ['chiliz']
  };
  var CAT_OF = {}; Object.keys(CAT).forEach(function (k) { CAT[k].forEach(function (id) { CAT_OF[id] = k; }); });
  function catOf(id) { return CAT_OF[id] || 'row'; }
  var CAT_ORDER = ['europe', 'turkiye', 'brazil', 'national', 'row', 'platform'];
  var CAT_META = {
    europe: ['European clubs', 'Socios &amp; Chiliz club tokens across Europe'],
    turkiye: ['T\u00fcrkiye', 'The S\u00fcper Lig &mdash; the deepest fan-token market'],
    brazil: ['Brazil', 'Brasileir\u00e3o clubs on Socios'],
    national: ['National teams', 'Federation tokens &mdash; a stake in the national side'],
    row: ['Rest of the world', 'Clubs and tokens beyond Europe and Brazil'],
    platform: ['The platform', 'Chiliz &mdash; the chain every token above trades on']
  };

  // On-demand price history for a token (CoinGecko market_chart), cached per range.
  var histCache = {};
  function tokenHist(id, days) {
    var key = id + ':' + days; if (histCache[key]) return histCache[key];
    var u = 'https://api.coingecko.com/api/v3/coins/' + encodeURIComponent(id) + '/market_chart?vs_currency=usd&days=' + days + (days > 90 ? '&interval=daily' : '');
    var p = fetch(u, { headers: { accept: 'application/json' } })
      .then(function (r) { if (!r.ok) throw 0; return r.json(); })
      .then(function (d) { return (d && d.prices && d.prices.length) ? d.prices.map(function (q) { return { t: q[0], v: q[1] }; }) : null; })
      .catch(function () { return null; });
    histCache[key] = p; return p;
  }

  var openRow = null;
  function closeExp(tr) {
    var e = tr.nextSibling;
    if (e && e.classList && e.classList.contains('x-ft-exp')) e.parentNode.removeChild(e);
    tr.classList.remove('x-open');
  }
  function toggle(tr) {
    var id = tr.getAttribute('data-id'), name = tr.getAttribute('data-name');
    if (openRow === tr) { closeExp(tr); openRow = null; return; }
    if (openRow) closeExp(openRow);
    openRow = tr; tr.classList.add('x-open');
    var exp = document.createElement('tr'); exp.className = 'x-ft-exp';
    exp.innerHTML = '<td colspan="4"><div class="x-ft-panel">'
      + '<div class="x-ft-head"><span class="x-ft-exp-name">' + name + '</span><span class="x-ft-chg x-num"></span></div>'
      + '<div class="x-ft-chart x-chart x-chart-sm"><svg class="x-chart-svg" width="100%" height="100%" preserveAspectRatio="none"></svg><div class="x-cross-label"></div></div>'
      + '<div class="x-ft-ranges x-ranges">' + [['30', '1M'], ['90', '3M'], ['365', '1Y']].map(function (r) { return '<button class="x-range' + (r[1] === '1Y' ? ' active' : '') + '" data-days="' + r[0] + '">' + r[1] + '</button>'; }).join('') + '</div>'
      + '</div></td>';
    tr.parentNode.insertBefore(exp, tr.nextSibling);
    var chartEl = exp.querySelector('.x-ft-chart'), chg = exp.querySelector('.x-ft-chg');
    var chart = Chart ? new Chart(chartEl, {}) : null;
    function draw(days, label) {
      chg.textContent = '…'; chg.className = 'x-ft-chg x-num';
      tokenHist(id, days).then(function (pts) {
        if (!pts || pts.length < 2) { chg.textContent = 'History unavailable'; if (chartEl) chartEl.querySelector('.x-chart-svg').innerHTML = ''; return; }
        if (chart) chart.set([{ label: name, color: color, cur: 'USD', points: pts }], label);
        var pc = (pts[pts.length - 1].v / pts[0].v - 1) * 100, up = pc >= 0;
        chg.textContent = (up ? '▲ +' : '▼ −') + Math.abs(pc).toFixed(1) + '%  ' + label;
        chg.className = 'x-ft-chg x-num ' + (up ? 'x-up' : 'x-down');
      });
    }
    exp.querySelectorAll('.x-range').forEach(function (b) {
      b.addEventListener('click', function () {
        exp.querySelectorAll('.x-range').forEach(function (x) { x.classList.remove('active'); });
        b.classList.add('active'); draw(b.getAttribute('data-days'), b.textContent);
      });
    });
    draw('365', '1Y');
  }

  /* ---- compare tray: tick tokens -> overlay their history, rebased to 100 ---- */
  var cmp = document.getElementById('xFtCompare'), cmpLegend = document.getElementById('xFtcLegend'), cmpChartEl = document.getElementById('xFtcChart');
  var picked = [], cmpDays = 365, cmpLabel = '1Y', cmpChart = null, cmpSeq = 0, CMAX = 5;
  function syncRow(id, on) {
    var cb = tbody.querySelector('.x-ft-pick input[data-id="' + id + '"]'); if (cb) cb.checked = on;
    var row = tbody.querySelector('.x-ft-row[data-id="' + id + '"]'); if (row) row.classList.toggle('x-ft-picked', on);
  }
  function cmpBuild() {
    if (!cmp) return;
    if (!picked.length) { cmp.hidden = true; return; }
    cmp.hidden = false;
    if (!cmpChart && Chart) cmpChart = new Chart(cmpChartEl, { rebase: true });
    var snap = picked.slice(), myseq = ++cmpSeq, days = cmpDays, label = cmpLabel;
    cmpLegend.innerHTML = '<span class="x-stat-k">Loading price history&hellip;</span>';
    Promise.all(snap.map(function (p) { return tokenHist(p.id, days); })).then(function (raws) {
      if (myseq !== cmpSeq) return;
      var keep = [], kr = [];
      snap.forEach(function (p, i) { if (raws[i] && raws[i].length >= 2) { keep.push(p); kr.push(raws[i]); } });
      if (!keep.length) { if (cmpChartEl) cmpChartEl.querySelector('.x-chart-svg').innerHTML = ''; cmpLegend.innerHTML = '<span class="x-stat-k">Price history is unavailable for the selected tokens.</span>'; return; }
      var t0 = Math.max.apply(null, kr.map(function (r) { return r[0].t; }));
      var t1 = Math.min.apply(null, kr.map(function (r) { return r[r.length - 1].t; }));
      var aligned = (t1 > t0) ? kr.map(function (r) { return resampleTo(r, t0, t1, 120); }) : kr.map(function (r) { return resampleTo(r, r[0].t, r[r.length - 1].t, 120); });
      var sl = keep.map(function (p, i) { return { label: p.name, color: PALETTE[i % PALETTE.length], cur: 'USD', points: aligned[i] }; });
      if (cmpChart) cmpChart.set(sl, label);
      cmpLegend.innerHTML = sl.map(function (s, i) {
        var pts = s.points, change = (pts[pts.length - 1].v / pts[0].v - 1) * 100;
        return '<span class="x-cmp-leg"><span class="sw" style="background:' + s.color + '"></span>' + keep[i].name
          + ' <span class="v ' + (change >= 0 ? 'x-up' : 'x-down') + '">' + (change >= 0 ? '+' : '−') + Math.abs(change).toFixed(1) + '%</span>'
          + '<span class="x" data-rm="' + keep[i].id + '" title="Remove">×</span></span>';
      }).join('');
    });
  }
  function setPick(id, name, on) {
    var i = picked.map(function (p) { return p.id; }).indexOf(id);
    if (on) { if (i >= 0) return true; if (picked.length >= CMAX) return false; picked.push({ id: id, name: name }); }
    else { if (i >= 0) picked.splice(i, 1); }
    syncRow(id, on); cmpBuild(); return true;
  }

  function rowHTML(c) {
    var chg = (c.price_change_percentage_24h == null ? 0 : c.price_change_percentage_24h), up = chg >= 0;
    var name = nameOf(c), nm = name.replace(/"/g, '&quot;');
    var ov = LOGO_OVERRIDE[c.id], src = ov ? fav(ov) : c.image;
    var logo = src ? '<img class="x-logo" src="' + src + '" alt="" width="30" height="30" loading="lazy" referrerpolicy="no-referrer">' : '<span class="x-mono">' + (c.symbol || '').slice(0, 3).toUpperCase() + '</span>';
    return '<tr class="x-ft-row" data-id="' + c.id + '" data-name="' + nm + '" tabindex="0" role="button" aria-expanded="false">'
      + '<td class="l"><div class="x-co">'
        + '<label class="x-ft-pick" title="Add to compare"><input type="checkbox" data-id="' + c.id + '" data-name="' + nm + '" aria-label="Compare ' + nm + '"></label>'
        + logo + '<span><span class="x-co-name">' + name + '</span><span class="x-co-sub">' + (c.symbol || '').toUpperCase() + '</span></span></div></td>'
      + '<td class="x-num x-px">' + px(c.current_price) + '</td>'
      + '<td><span class="x-chg ' + (up ? 'up' : 'down') + '">' + (up ? '+' : '−') + Math.abs(chg).toFixed(2) + '%</span></td>'
      + '<td class="x-num hide-sm">' + cap(c.market_cap) + '<span class="x-ft-caret" aria-hidden="true">›</span></td></tr>';
  }

  var url = 'https://api.coingecko.com/api/v3/coins/markets?vs_currency=usd&ids=' + ids.join(',') + '&order=market_cap_desc&per_page=100&price_change_percentage=24h';
  fetch(url, { headers: { accept: 'application/json' } })
    .then(function (r) { if (!r.ok) throw 0; return r.json(); })
    .then(function (d) {
      if (!d || !d.length) throw 0;
      var html = '';
      CAT_ORDER.forEach(function (ck) {
        var rows = d.filter(function (c) { return catOf(c.id) === ck; });
        if (!rows.length) return;
        var m = CAT_META[ck];
        html += '<tr class="x-subhead"><td colspan="4"><span class="x-subhead-txt">' + m[0] + '</span><span class="x-subhead-note">' + m[1] + '</span></td></tr>';
        html += rows.map(rowHTML).join('');
      });
      tbody.innerHTML = html;
      statusEl.hidden = true; table.hidden = false;
      var hint = document.getElementById('xFtHint'); if (hint) hint.hidden = false;
    })
    .catch(function () { if (statusEl) statusEl.textContent = 'Live fan-token prices are unavailable right now — please try again shortly.'; });

  // Row click / keyboard expands a token's chart; the compare checkbox is exempt.
  function expandFrom(e) {
    if (e.target.closest && e.target.closest('.x-ft-pick')) return null;
    return e.target.closest ? e.target.closest('.x-ft-row') : null;
  }
  tbody.addEventListener('click', function (e) {
    var tr = expandFrom(e); if (!tr) return;
    toggle(tr); tr.setAttribute('aria-expanded', tr.classList.contains('x-open') ? 'true' : 'false');
  });
  tbody.addEventListener('keydown', function (e) {
    if (e.key !== 'Enter' && e.key !== ' ') return;
    var tr = expandFrom(e); if (!tr) return;
    e.preventDefault(); toggle(tr); tr.setAttribute('aria-expanded', tr.classList.contains('x-open') ? 'true' : 'false');
  });
  tbody.addEventListener('change', function (e) {
    var cb = e.target; if (!cb || cb.type !== 'checkbox' || !cb.getAttribute('data-id')) return;
    var ok = setPick(cb.getAttribute('data-id'), cb.getAttribute('data-name'), cb.checked);
    if (!ok) cb.checked = false; // compare is full (max five)
  });

  if (cmp) {
    cmp.querySelectorAll('.x-ftc-ranges .x-range').forEach(function (b) {
      b.addEventListener('click', function () {
        cmp.querySelectorAll('.x-ftc-ranges .x-range').forEach(function (x) { x.classList.remove('active'); });
        b.classList.add('active'); cmpDays = +b.getAttribute('data-days'); cmpLabel = b.textContent; cmpBuild();
      });
    });
    var clr = document.getElementById('xFtcClear');
    if (clr) clr.addEventListener('click', function () {
      picked.slice().forEach(function (p) { syncRow(p.id, false); });
      picked = []; cmpBuild();
    });
    cmpLegend.addEventListener('click', function (e) {
      var id = e.target.getAttribute && e.target.getAttribute('data-rm'); if (!id) return;
      setPick(id, '', false);
    });
  }
})();
