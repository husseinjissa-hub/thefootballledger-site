// Confirm subscription — Vercel serverless function (CommonJS, zero-dependency).
// The second half of double opt-in. A subscriber reaches here by clicking the
// signed link from the confirmation email that /api/subscribe sent. Only here is
// the contact added to the Resend audience, the welcome email sent, and the
// owner notified — so unconfirmed and bot signups never reach the list.
//
// Env vars (set in Vercel):
//   RESEND_API_KEY      required
//   RESEND_AUDIENCE_ID  required — audience the contact is added to
//   SUBSCRIBE_FROM      optional — sender (default briefing@thefootballledger.co)
//   SUBSCRIBE_OWNER     optional — owner-notify recipient (default husseinjissa@gmail.com)
//   BROADCAST_SECRET    required — HMAC key; must match the key /api/subscribe signed with
//
//   GET /api/confirm?e=<email>&t=<unix ts>&k=<sig>  -> branded confirmation page

const crypto = require('crypto');

const MAX_AGE = 24 * 60 * 60;    // link valid for 24 hours
const SKEW    = 5 * 60;          // tolerate 5 min of clock skew on the future side

// Confirm-link scheme: HMAC of "<email>.<ts>" (matches /api/subscribe).
function signConfirm(email, t, secret) {
  return crypto.createHmac('sha256', String(secret || ''))
    .update(String(email || '').trim().toLowerCase() + '.' + String(t))
    .digest('hex');
}
// One-click/unsubscribe scheme: HMAC of the bare email (matches /api/unsubscribe),
// used to build the welcome email's List-Unsubscribe link.
function signEmail(email, secret) {
  return crypto.createHmac('sha256', String(secret || ''))
    .update(String(email || '').trim().toLowerCase())
    .digest('hex');
}
function safeEqualHex(a, b) {
  const A = Buffer.from(String(a || ''), 'utf8');
  const B = Buffer.from(String(b || ''), 'utf8');
  if (A.length !== B.length) return false;
  try { return crypto.timingSafeEqual(A, B); } catch (e) { return false; }
}

function page(title, body) {
  return '<!doctype html><html lang="en"><head><meta charset="utf-8">' +
    '<meta name="viewport" content="width=device-width,initial-scale=1">' +
    '<meta name="robots" content="noindex">' +
    '<title>' + title + ' — The Football Ledger</title></head>' +
    '<body style="margin:0;background:#F4F1EA;color:#1A1A1A;font-family:Georgia,\'Times New Roman\',serif">' +
    '<div style="max-width:520px;margin:0 auto;padding:64px 24px">' +
    '<div style="font-size:22px;color:#0E2B22;letter-spacing:0.02em">The Football Ledger</div>' +
    '<div style="font-family:Helvetica,Arial,sans-serif;font-size:11px;letter-spacing:0.14em;text-transform:uppercase;color:#8A857B;margin:6px 0 32px">The Business of Football</div>' +
    body +
    '</div></body></html>';
}
function htmlResp(res, status, title, body) {
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  return res.status(status).send(page(title, body));
}
function backLink() {
  return '<a href="https://thefootballledger.co" style="font-family:Helvetica,Arial,sans-serif;font-size:14px;color:#0E2B22">Return to thefootballledger.co &rarr;</a>';
}

module.exports = async function handler(req, res) {
  if (req.method !== 'GET') {
    res.setHeader('Allow', 'GET');
    return res.status(405).json({ ok: false, error: 'method_not_allowed' });
  }

  const KEY = process.env.RESEND_API_KEY;
  const AUDIENCE = process.env.RESEND_AUDIENCE_ID;
  const FROM = process.env.SUBSCRIBE_FROM || 'The Football Ledger <briefing@thefootballledger.co>';
  const OWNER = process.env.SUBSCRIBE_OWNER || 'husseinjissa@gmail.com';
  const REPLY = 'editor@thefootballledger.co';
  const SECRET = process.env.BROADCAST_SECRET;
  if (!KEY || !AUDIENCE || !SECRET) {
    return htmlResp(res, 500, 'Not available',
      '<h1 style="font-size:26px;font-weight:normal;line-height:1.25;margin:0 0 16px">Something went wrong.</h1>' +
      '<p style="font-family:Helvetica,Arial,sans-serif;font-size:15px;line-height:1.6;color:#57524A;margin:0 0 24px">We could not confirm your subscription just now. Please try again in a little while, or reply to any Briefing and we will add you.</p>' +
      backLink());
  }

  // Params come from req.query on Vercel; fall back to parsing the URL.
  let email = '', t = '', k = '';
  if (req.query && (req.query.e || req.query.k)) {
    email = (req.query.e || '').toString();
    t = (req.query.t || '').toString();
    k = (req.query.k || '').toString();
  } else {
    try {
      const u = new URL(req.url, 'https://thefootballledger.co');
      email = (u.searchParams.get('e') || '').toString();
      t = (u.searchParams.get('t') || '').toString();
      k = (u.searchParams.get('k') || '').toString();
    } catch (e) {}
  }
  email = email.trim().toLowerCase();
  t = String(t).trim();
  k = String(k).trim();

  const emailOk = /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email);
  const sigOk = emailOk && k && safeEqualHex(k, signConfirm(email, t, SECRET));
  if (!sigOk) {
    return htmlResp(res, 400, 'Link not valid',
      '<h1 style="font-size:26px;font-weight:normal;line-height:1.25;margin:0 0 16px">This confirmation link isn&rsquo;t valid.</h1>' +
      '<p style="font-family:Helvetica,Arial,sans-serif;font-size:15px;line-height:1.6;color:#57524A;margin:0 0 24px">The address or signature didn&rsquo;t match. Please subscribe again at thefootballledger.co and use the fresh link we send.</p>' +
      backLink());
  }

  const tnum = parseInt(t, 10);
  const now = Math.floor(Date.now() / 1000);
  const fresh = Number.isFinite(tnum) && tnum > 0 && (now - tnum) <= MAX_AGE && tnum <= now + SKEW;
  if (!fresh) {
    return htmlResp(res, 400, 'Link expired',
      '<h1 style="font-size:26px;font-weight:normal;line-height:1.25;margin:0 0 16px">This confirmation link has expired.</h1>' +
      '<p style="font-family:Helvetica,Arial,sans-serif;font-size:15px;line-height:1.6;color:#57524A;margin:0 0 24px">Confirmation links last 24 hours. Please subscribe again at thefootballledger.co and we will send a fresh one.</p>' +
      backLink());
  }

  const api = (path, opts) => fetch('https://api.resend.com' + path, Object.assign(
    { headers: { Authorization: 'Bearer ' + KEY, 'Content-Type': 'application/json' } }, opts || {}));

  // Add the contact to the audience. A brand-new add triggers the welcome +
  // owner-notify; an existing contact is simply re-affirmed as subscribed (so a
  // re-confirm or a returning unsubscriber works) without a duplicate welcome.
  let firstTime = false;
  try {
    const r = await api('/audiences/' + AUDIENCE + '/contacts', {
      method: 'POST',
      body: JSON.stringify({ email: email, unsubscribed: false }),
    });
    if (r.ok) {
      firstTime = true;
    } else {
      // Already exists (409 or similar): make sure they are marked subscribed.
      await api('/audiences/' + AUDIENCE + '/contacts/' + encodeURIComponent(email), {
        method: 'PATCH', body: JSON.stringify({ unsubscribed: false }),
      }).catch(function () {});
    }
  } catch (e) { /* best-effort; a valid signature still shows the success page */ }

  if (firstTime) {
    // One-click unsubscribe link + List-Unsubscribe headers (RFC 8058) for the
    // welcome email — same scheme /api/unsubscribe verifies.
    const sig = signEmail(email, SECRET);
    const unsubUrl = 'https://thefootballledger.co/api/unsubscribe?e=' + encodeURIComponent(email) + '&k=' + sig;

    // Welcome email — the one /api/subscribe used to send, kept verbatim.
    const welcomeHtml =
      '<div style="background:#F5F2EA;padding:40px 0;font-family:Arial,Helvetica,sans-serif;color:#1A1A1A">' +
        '<div style="max-width:520px;margin:0 auto;background:#FCFBF6;border:1px solid #D9D3C6;border-radius:2px;padding:40px">' +
          '<div style="font-family:Georgia,serif;font-size:22px;color:#0E2B22;letter-spacing:0.02em">The Football Ledger</div>' +
          '<div style="font-size:11px;letter-spacing:0.14em;text-transform:uppercase;color:#8A8578;margin:6px 0 28px">The Business of Football</div>' +
          '<h1 style="font-family:Georgia,serif;font-size:26px;font-weight:normal;line-height:1.2;margin:0 0 16px">You&rsquo;re on the list.</h1>' +
          '<p style="font-size:15px;line-height:1.6;color:#57524A;margin:0 0 16px">Thanks for subscribing to <strong>The Briefing</strong> &mdash; our weekly read on what&rsquo;s moving in the business of football: ownership, capital, media rights, and the operators shaping the game.</p>' +
          '<p style="font-size:15px;line-height:1.6;color:#57524A;margin:0 0 24px">It lands every Monday morning. Before everyone else.</p>' +
          '<a href="https://thefootballledger.co/briefing" style="display:inline-block;background:#0E2B22;color:#F5F2EA;font-size:14px;text-decoration:none;padding:12px 22px;border-radius:2px">Read the latest issue &rarr;</a>' +
          '<p style="font-size:12px;line-height:1.5;color:#8A8578;margin:32px 0 0;border-top:1px solid #E7E1D4;padding-top:20px">You&rsquo;re receiving this because you subscribed at thefootballledger.co. <a href="' + unsubUrl + '" style="color:#8A8578">Unsubscribe</a>.</p>' +
        '</div>' +
      '</div>';
    const welcomeText =
      'The Football Ledger — The Business of Football\n\n' +
      'You’re on the list.\n\n' +
      'Thanks for subscribing to The Briefing, our weekly read on what’s moving in the ' +
      'business of football: ownership, capital, media rights, and the operators shaping the game. ' +
      'It lands every Monday morning. Before everyone else.\n\n' +
      'Read the latest issue: https://thefootballledger.co/briefing\n\n' +
      'You’re receiving this because you subscribed at thefootballledger.co.\n' +
      'Unsubscribe: ' + unsubUrl;

    const notifyHtml =
      '<div style="font-family:Arial,Helvetica,sans-serif;color:#1A1A1A">' +
        '<p style="font-size:14px;color:#57524A;margin:0 0 8px">New confirmed Briefing subscriber:</p>' +
        '<p style="font-size:20px;margin:0 0 16px"><strong>' + email + '</strong></p>' +
        '<p style="font-size:13px;color:#8A8578;margin:0">Added to the audience via double opt-in.</p>' +
      '</div>';

    try {
      await Promise.all([
        api('/emails', { method: 'POST', body: JSON.stringify({
          from: FROM, to: [email], subject: 'Welcome to The Football Ledger',
          html: welcomeHtml, text: welcomeText, reply_to: REPLY,
          headers: {
            'List-Unsubscribe': '<' + unsubUrl + '>, <mailto:unsubscribe@thefootballledger.co?subject=unsubscribe>',
            'List-Unsubscribe-Post': 'List-Unsubscribe=One-Click',
          },
        }) }),
        api('/emails', { method: 'POST', body: JSON.stringify({
          from: FROM, to: [OWNER], subject: 'New subscriber: ' + email,
          html: notifyHtml, reply_to: email,
        }) }),
      ]);
    } catch (e) { /* the subscriber is confirmed regardless of welcome/notify delivery */ }
  }

  return htmlResp(res, 200, 'You’re in',
    '<h1 style="font-size:26px;font-weight:normal;line-height:1.25;margin:0 0 16px">You&rsquo;re in.</h1>' +
    '<p style="font-family:Helvetica,Arial,sans-serif;font-size:15px;line-height:1.6;color:#57524A;margin:0 0 16px">The Record lands every Monday morning. Before everyone else.</p>' +
    '<p style="font-family:Helvetica,Arial,sans-serif;font-size:13px;line-height:1.6;color:#8A857B;margin:0 0 28px">A welcome note is on its way to your inbox.</p>' +
    backLink());
};
