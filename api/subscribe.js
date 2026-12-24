// Newsletter subscribe — Vercel serverless function (CommonJS, zero-dependency).
//
// SINGLE OPT-IN, GATED BY TURNSTILE. When Cloudflare Turnstile is configured and
// the token verifies, the contact is added to the Resend audience immediately, a
// welcome email (with one-click unsubscribe) is sent, and the owner is notified —
// no confirmation click. Turnstile (a real human check) is what keeps bots off the
// list, so the extra confirm hop is unnecessary.
//
// SAFE FALLBACK: if Turnstile is NOT configured (or no audience is set), this
// falls back to DOUBLE opt-in — it emails a signed confirm link and only
// /api/confirm adds the contact. That means the signup endpoint is never an open,
// unprotected door to the list: it is either human-verified single opt-in, or
// confirm-link double opt-in, never unguarded single opt-in.
//
// Env vars (set in Vercel):
//   RESEND_API_KEY       required — Resend API key (send email)
//   BROADCAST_SECRET     required — HMAC key (signs confirm + unsubscribe links)
//   RESEND_AUDIENCE_ID   required for single opt-in — audience the contact joins
//   SUBSCRIBE_FROM       optional — verified sender (default briefing@thefootballledger.co)
//   SUBSCRIBE_OWNER      optional — owner-notify recipient (default husseinjissa@gmail.com)
//   TURNSTILE_SECRET_KEY optional — Cloudflare Turnstile secret. When set, a valid
//                                   token is required and unlocks single opt-in;
//                                   when unset, the flow stays double opt-in.

const crypto = require('crypto');

// HMAC-SHA256 of "<lowercased email>.<unix ts>", hex — the confirm-link scheme
// (matches /api/confirm). Distinct from the unsubscribe scheme (bare email).
function signConfirm(email, t, secret) {
  return crypto.createHmac('sha256', String(secret || ''))
    .update(String(email || '').trim().toLowerCase() + '.' + String(t))
    .digest('hex');
}
// One-click/unsubscribe scheme: HMAC of the bare email (matches /api/unsubscribe).
function signEmail(email, secret) {
  return crypto.createHmac('sha256', String(secret || ''))
    .update(String(email || '').trim().toLowerCase())
    .digest('hex');
}

// Verify a Cloudflare Turnstile token server-side.
async function verifyTurnstile(token, ip, secret) {
  try {
    const params = new URLSearchParams();
    params.set('secret', secret);
    params.set('response', String(token || ''));
    if (ip) params.set('remoteip', ip);
    const r = await fetch('https://challenges.cloudflare.com/turnstile/v0/siteverify', {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: params.toString(),
    });
    const d = await r.json().catch(function () { return { success: false }; });
    return !!(d && d.success);
  } catch (e) { return false; }
}

module.exports = async function handler(req, res) {
  if (req.method !== 'POST') {
    res.setHeader('Allow', 'POST');
    return res.status(405).json({ ok: false, error: 'method_not_allowed' });
  }

  let body = req.body;
  if (typeof body === 'string') { try { body = JSON.parse(body); } catch (e) { body = {}; } }
  body = body || {};

  // Honeypot — a hidden field real users never see. If it is filled, a bot did
  // it: pretend success (200) and do nothing, so the bot cannot tell it failed.
  if (((body.company || '')).toString().trim() !== '') {
    return res.status(200).json({ ok: true, pending: true });
  }

  const email = ((body.email) || '').toString().trim().toLowerCase();
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) {
    return res.status(400).json({ ok: false, error: 'invalid_email' });
  }

  const KEY = process.env.RESEND_API_KEY;
  const FROM = process.env.SUBSCRIBE_FROM || 'The Football Ledger <briefing@thefootballledger.co>';
  const REPLY = 'editor@thefootballledger.co';
  const SECRET = process.env.BROADCAST_SECRET;
  const AUDIENCE = process.env.RESEND_AUDIENCE_ID;
  const OWNER = process.env.SUBSCRIBE_OWNER || 'husseinjissa@gmail.com';
  const TURNSTILE = process.env.TURNSTILE_SECRET_KEY;
  // BROADCAST_SECRET is required for both flows (signs confirm or unsubscribe links).
  if (!KEY || !SECRET) return res.status(503).json({ ok: false, error: 'not_configured' });

  // Cloudflare Turnstile — when the secret is set, a valid token is required and
  // it is the human check that unlocks single opt-in.
  let turnstileVerified = false;
  if (TURNSTILE) {
    const token = (body.turnstileToken || body['cf-turnstile-response'] || '').toString();
    const fwd = (req.headers['x-forwarded-for'] || '').toString().split(',')[0].trim();
    turnstileVerified = await verifyTurnstile(token, fwd, TURNSTILE);
    if (!turnstileVerified) return res.status(400).json({ ok: false, error: 'turnstile_failed' });
  }

  const api = (path, opts) => fetch('https://api.resend.com' + path, Object.assign(
    { headers: { Authorization: 'Bearer ' + KEY, 'Content-Type': 'application/json' } }, opts || {}));

  // Single opt-in only when a human has cleared Turnstile AND an audience exists.
  const singleOptIn = turnstileVerified && !!AUDIENCE;

  if (singleOptIn) {
    // Add the contact to the audience. A brand-new add triggers the welcome +
    // owner-notify; an existing contact is re-affirmed as subscribed (so a repeat
    // signup or a returning unsubscriber works) without a duplicate welcome.
    let firstTime = false;
    try {
      const r = await api('/audiences/' + AUDIENCE + '/contacts', {
        method: 'POST', body: JSON.stringify({ email: email, unsubscribed: false }),
      });
      if (r.ok) {
        firstTime = true;
      } else {
        await api('/audiences/' + AUDIENCE + '/contacts/' + encodeURIComponent(email), {
          method: 'PATCH', body: JSON.stringify({ unsubscribed: false }),
        }).catch(function () {});
      }
    } catch (e) { /* best-effort; a verified human is still treated as subscribed */ }

    if (firstTime) {
      const sig = signEmail(email, SECRET);
      const unsubUrl = 'https://thefootballledger.co/api/unsubscribe?e=' + encodeURIComponent(email) + '&k=' + sig;

      // Plain welcome — they are already on the list, nothing to click.
      const welcomeHtml =
        '<div style="background:#F5F2EA;padding:40px 0;font-family:Arial,Helvetica,sans-serif;color:#1A1A1A">' +
          '<div style="max-width:520px;margin:0 auto;background:#FCFBF6;border:1px solid #D9D3C6;border-radius:2px;padding:40px">' +
            '<div style="font-family:Georgia,serif;font-size:22px;color:#0E2B22;letter-spacing:0.02em">The Football Ledger</div>' +
            '<div style="font-size:11px;letter-spacing:0.14em;text-transform:uppercase;color:#8A8578;margin:6px 0 28px">The Business of Football</div>' +
            '<h1 style="font-family:Georgia,serif;font-size:26px;font-weight:normal;line-height:1.2;margin:0 0 16px">You&rsquo;re on the list.</h1>' +
            '<p style="font-size:15px;line-height:1.6;color:#57524A;margin:0 0 16px">Thanks for subscribing to <strong>The Record</strong> &mdash; our weekly read on what&rsquo;s moving in the business of football: ownership, capital, media rights, and the operators shaping the game.</p>' +
            '<p style="font-size:15px;line-height:1.6;color:#57524A;margin:0 0 24px">It lands every Monday morning. Before everyone else.</p>' +
            '<a href="https://thefootballledger.co/briefing" style="display:inline-block;background:#0E2B22;color:#F5F2EA;font-size:14px;text-decoration:none;padding:12px 22px;border-radius:2px">Read the latest issue &rarr;</a>' +
            '<p style="font-size:12px;line-height:1.5;color:#8A8578;margin:32px 0 0;border-top:1px solid #E7E1D4;padding-top:20px">You&rsquo;re receiving this because you subscribed at thefootballledger.co. <a href="' + unsubUrl + '" style="color:#8A8578">Unsubscribe</a>.</p>' +
          '</div>' +
        '</div>';
      const welcomeText =
        'The Football Ledger — The Business of Football\n\n' +
        'You’re on the list.\n\n' +
        'Thanks for subscribing to The Record, our weekly read on what’s moving in the ' +
        'business of football: ownership, capital, media rights, and the operators shaping the game. ' +
        'It lands every Monday morning. Before everyone else.\n\n' +
        'Read the latest issue: https://thefootballledger.co/briefing\n\n' +
        'You’re receiving this because you subscribed at thefootballledger.co.\n' +
        'Unsubscribe: ' + unsubUrl;

      const notifyHtml =
        '<div style="font-family:Arial,Helvetica,sans-serif;color:#1A1A1A">' +
          '<p style="font-size:14px;color:#57524A;margin:0 0 8px">New subscriber:</p>' +
          '<p style="font-size:20px;margin:0 0 16px"><strong>' + email + '</strong></p>' +
          '<p style="font-size:13px;color:#8A8578;margin:0">Added to the audience via single opt-in (Turnstile-verified).</p>' +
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
      } catch (e) { /* the subscriber is on the list regardless of welcome/notify delivery */ }
    }

    return res.status(200).json({ ok: true, subscribed: true });
  }

  // ---- Fallback: double opt-in (no Turnstile / no audience). Email a signed,
  // time-limited confirm link; only /api/confirm adds the contact. ----
  const t = Math.floor(Date.now() / 1000);
  const k = signConfirm(email, t, SECRET);
  const confirmUrl = 'https://thefootballledger.co/api/confirm'
    + '?e=' + encodeURIComponent(email) + '&t=' + t + '&k=' + k;

  const confirmHtml =
    '<div style="background:#F4F1EA;padding:40px 0;font-family:Arial,Helvetica,sans-serif;color:#1A1A1A">' +
      '<div style="max-width:520px;margin:0 auto;background:#FCFBF6;border:1px solid #D9D3C6;border-radius:2px;padding:40px">' +
        '<div style="font-family:Georgia,serif;font-size:22px;color:#0E2B22;letter-spacing:0.02em">The Football Ledger</div>' +
        '<div style="font-size:11px;letter-spacing:0.14em;text-transform:uppercase;color:#8A8578;margin:6px 0 28px">The Business of Football</div>' +
        '<h1 style="font-family:Georgia,serif;font-size:26px;font-weight:normal;line-height:1.2;margin:0 0 16px">Confirm your subscription</h1>' +
        '<p style="font-size:15px;line-height:1.6;color:#57524A;margin:0 0 16px">Thanks for subscribing to The Football Ledger.</p>' +
        '<p style="font-size:15px;line-height:1.6;color:#57524A;margin:0 0 24px">Please confirm your email so we know it is really you, and you will get The Record every Monday morning.</p>' +
        '<a href="' + confirmUrl + '" style="display:inline-block;background:#0E2B22;color:#F4F1EA;font-size:14px;text-decoration:none;padding:12px 22px;border-radius:2px">Confirm my subscription</a>' +
        '<p style="font-size:12px;line-height:1.5;color:#8A8578;margin:32px 0 0;border-top:1px solid #E7E1D4;padding-top:20px">If you did not sign up, just ignore this email and nothing happens. This link expires in 24 hours.</p>' +
      '</div>' +
    '</div>';

  const confirmText =
    'The Football Ledger\n' +
    'The Business of Football\n\n' +
    'Confirm your subscription\n\n' +
    'Thanks for subscribing to The Football Ledger. Please confirm your email so ' +
    'we know it is really you, and you will get The Record every Monday morning.\n\n' +
    'Confirm my subscription: ' + confirmUrl + '\n\n' +
    'If you did not sign up, just ignore this email and nothing happens. ' +
    'This link expires in 24 hours.';

  try {
    const r = await api('/emails', { method: 'POST', body: JSON.stringify({
      from: FROM, to: [email], subject: 'Confirm your subscription to The Football Ledger',
      html: confirmHtml, text: confirmText, reply_to: REPLY,
    }) });
    if (!(r && r.ok)) {
      const detail = await r.text().catch(function () { return ''; });
      return res.status(502).json({ ok: false, error: 'send_failed', detail: detail.slice(0, 300) });
    }
    return res.status(200).json({ ok: true, pending: true });
  } catch (e) {
    return res.status(500).json({ ok: false, error: 'exception' });
  }
};
