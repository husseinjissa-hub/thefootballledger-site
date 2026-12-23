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
    var px = quote ? quote.price : parseFloat(tr.getAttribute('data-px'));
    var pct = quote ? (quote.pct != null ? quote.pct : quote.changePct) : seededPct(slug);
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
      var base = card.getAttribute('data-base') || '1000';
      var val = card.querySelector('.x-card-val'), chg = card.querySelector('.x-card-chg');
      if (val) val.textContent = (+base * (1 + avg / 100)).toFixed(2);
      if (chg) { chg.textContent = (up ? '▲ +' : '▼ −') + Math.abs(avg).toFixed(2) + '%'; chg.className = 'x-card-chg ' + (up ? 'x-up' : 'x-down'); }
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
    if (rangeKey === '1D') return ('0' + d.getHours()).slice(-2) + ':' + ('0' + d.getMinutes()).slice(-2);
    if (rangeKey === '5Y' || rangeKey === 'Max') return mon + ' ’' + String(d.getFullYear()).slice(2);
    return d.getDate() + ' ' + mon;
  }
  function el(name, attrs) { var e = document.createElementNS(SVGNS, name); for (var k in attrs) e.setAttribute(k, attrs[k]); return e; }

  // Draw one or more series into `svg`. seriesList: [{label,color,points,cur}].
  // `rebase` true → index each series to 100 at its first point (compare view).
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
      return s.points.map(function (p) { return rebase ? (p.v / base) * 100 : p.v; });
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
    // date axis (3 labels)
    for (var dI = 0; dI <= 2; dI++) {
      var idx = Math.round(dI / 2 * (N - 1));
      var dt = el('text', { class: 'axlab', x: X(idx), y: H - 6, 'text-anchor': dI === 0 ? 'start' : dI === 2 ? 'end' : 'middle' });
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

  // ---------------- Ledger Football Index hero (on the index page) ----------------
  (function () {
    var host = document.querySelector('[data-x-index-hero]'); if (!host) return;
    var trs = document.querySelectorAll('[data-x-index] tr.tradable'); if (!trs.length) return;
    var members = Array.prototype.map.call(trs, function (tr) { return { slug: tr.getAttribute('data-slug'), px: parseFloat(tr.getAttribute('data-px')) }; });
    function indexSeries(rangeKey) {
      var per = members.map(function (m) { var s = series(m.slug, m.px, rangeKey), b = s[0].v; return s.map(function (p) { return p.v / b * 100; }); });
      var t0 = series(members[0].slug, members[0].px, rangeKey), N = per[0].length, out = [];
      for (var i = 0; i < N; i++) { var sum = 0; for (var k = 0; k < per.length; k++) sum += per[k][i]; out.push({ t: t0[i].t, v: sum / per.length * 10 }); }
      return out;
    }
    var color = document.documentElement.getAttribute('data-theme') === 'dark' ? '#84B090' : '#0C3028';
    var chart = new Chart(document.getElementById('xIndexChart'), {});
    var s = indexSeries('1Y');
    chart.set([{ label: 'FL', color: color, cur: '', points: s }], '1Y');
    var val = host.querySelector('.x-ih-val'), chg = host.querySelector('.x-ih-chg');
    var last = s[s.length - 1].v, first = s[0].v, pc = (last / first - 1) * 100, up = pc >= 0;
    if (val) val.textContent = last.toFixed(1);
    if (chg) { chg.textContent = (up ? '▲ +' : '▼ −') + Math.abs(pc).toFixed(2) + '%  1Y'; chg.classList.add(up ? 'x-up' : 'x-down'); }
  })();

  // ---------------- Detail page ----------------
  (function () {
    var root = document.querySelector('[data-x-detail]'); if (!root) return;
    var slug = root.getAttribute('data-slug'), cur = root.getAttribute('data-cur');
    var px = parseFloat(root.getAttribute('data-px'));
    var chart = new Chart(document.getElementById('xChart'), {});
    var color = '#0C3028';
    if (document.documentElement.getAttribute('data-theme') === 'dark') color = '#84B090';
    function draw(rangeKey) { chart.set([{ label: root.getAttribute('data-ticker'), color: color, cur: cur, points: series(slug, px, rangeKey) }], rangeKey); }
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

    // Overlay real end-of-day data when available (shared promise from the
    // index controller): real last close, real day move, real previous close,
    // and re-anchor the chart to the real price. Full real history is the
    // /api/history step; until then the chart shape is indicative but ends at
    // the real close.
    if (window.__xQuotes) window.__xQuotes.then(function (doc) {
      var q = (doc.quotes || []).filter(function (x) { return x.slug === slug; })[0];
      if (!q || q.price == null) return;
      px = q.price;
      var rpct = (q.pct == null ? pct : q.pct), rup = rpct >= 0;
      var rprev = (q.prevClose != null ? q.prevClose : px / (1 + rpct / 100)), rabs = Math.abs(px - rprev);
      var pxEl = root.querySelector('.x-d-px'); if (pxEl) pxEl.textContent = money(cur, px);
      if (chg) { chg.textContent = (rup ? '▲ +' : '▼ −') + rabs.toFixed(2) + '  (' + (rup ? '+' : '−') + Math.abs(rpct).toFixed(2) + '%)'; chg.classList.remove('x-up', 'x-down'); chg.classList.add(rup ? 'x-up' : 'x-down'); }
      setStat('x-st-prev', money(cur, rprev));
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
    var picked = [], rangeKey = '1Y', MAX = 6;

    function build() {
      if (!picked.length) {
        chartEl.querySelector('.x-chart-svg').innerHTML = '';
        legend.innerHTML = '<span class="x-stat-k">Search a name above, or pick a quick compare.</span>';
        return;
      }
      var sl = picked.map(function (p, i) { return { label: p.ticker, color: PALETTE[i % PALETTE.length], cur: p.cur, points: series(p.slug, p.px, rangeKey) }; });
      chart.set(sl, rangeKey);
      legend.innerHTML = sl.map(function (s, i) {
        var pts = s.points, change = (pts[pts.length - 1].v / pts[0].v - 1) * 100;
        return '<span class="x-cmp-leg"><span class="sw" style="background:' + s.color + '"></span>' + picked[i].name
          + ' <span class="v ' + (change >= 0 ? 'x-up' : 'x-down') + '">' + (change >= 0 ? '+' : '−') + Math.abs(change).toFixed(1) + '%</span>'
          + '<span class="x" data-rm="' + i + '" title="Remove">×</span></span>';
      }).join('');
      updateURL();
    }
    function updateURL() {
      var q = picked.map(function (p) { return p.slug; }).join(',');
      try { history.replaceState(null, '', q ? (location.pathname + '?p=' + q) : location.pathname); } catch (e) {}
    }
    function add(slug) {
      var u = byslug[slug]; if (!u) return;
      if (picked.some(function (p) { return p.slug === slug; })) return;
      if (picked.length >= MAX) return;
      picked.push(u); build();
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
        picked = []; btn.getAttribute('data-preset').split(',').forEach(function (s) { if (byslug[s] && picked.length < MAX) picked.push(byslug[s]); });
        build();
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
    if (mp) { decodeURIComponent(mp[1]).split(',').forEach(function (s) { add(s); }); }
    else if (ma) { add(decodeURIComponent(ma[1])); }
    else { var def = root.querySelector('.x-preset'); if (def) def.click(); }
    build();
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
  function px(n) { n = +n; return '$' + (n >= 1 ? n.toFixed(2) : n.toFixed(4)); }
  function cap(n) { n = +n || 0; return n >= 1e9 ? '$' + (n / 1e9).toFixed(2) + 'bn' : n >= 1e6 ? '$' + (n / 1e6).toFixed(1) + 'm' : n >= 1e3 ? '$' + (n / 1e3).toFixed(0) + 'k' : '$' + Math.round(n); }
  var url = 'https://api.coingecko.com/api/v3/coins/markets?vs_currency=usd&ids=' + ids.join(',') + '&order=market_cap_desc&per_page=100&price_change_percentage=24h';
  fetch(url, { headers: { accept: 'application/json' } })
    .then(function (r) { if (!r.ok) throw 0; return r.json(); })
    .then(function (d) {
      if (!d || !d.length) throw 0;
      tbody.innerHTML = d.map(function (c) {
        var chg = (c.price_change_percentage_24h == null ? 0 : c.price_change_percentage_24h), up = chg >= 0;
        var name = (c.name || '').replace(/ Fan Token$/, '').replace(/ Token$/, '');
        var logo = c.image ? '<img class="x-logo" src="' + c.image + '" alt="" width="30" height="30" loading="lazy">' : '<span class="x-mono">' + (c.symbol || '').slice(0, 3).toUpperCase() + '</span>';
        return '<tr><td class="l"><div class="x-co">' + logo + '<span><span class="x-co-name">' + name + '</span><span class="x-co-sub">' + (c.symbol || '').toUpperCase() + '</span></span></div></td>'
          + '<td class="x-num x-px">' + px(c.current_price) + '</td>'
          + '<td><span class="x-chg ' + (up ? 'up' : 'down') + '">' + (up ? '+' : '−') + Math.abs(chg).toFixed(2) + '%</span></td>'
          + '<td class="x-num hide-sm">' + cap(c.market_cap) + '</td></tr>';
      }).join('');
      statusEl.hidden = true; table.hidden = false;
    })
    .catch(function () { if (statusEl) statusEl.textContent = 'Live fan-token prices are unavailable right now — please try again shortly.'; });
})();
