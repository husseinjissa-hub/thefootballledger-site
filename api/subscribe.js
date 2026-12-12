// Newsletter subscribe — Vercel serverless function (CommonJS, zero-dependency).
// DOUBLE OPT-IN. This endpoint no longer adds the subscriber to the Resend
// audience. It validates the request (honeypot + optional Cloudflare Turnstile),
// then emails a signed, time-limited confirmation link. The contact is only
// added to the audience when that link is clicked — see /api/confirm. Bots never
// click, so a signup that slips past the form guards can never reach the list.
//
// Env vars (set in Vercel):
//   RESEND_API_KEY       required — Resend API key (send email)
//   SUBSCRIBE_FROM       optional — verified sender (default briefing@thefootballledger.co)
//   BROADCAST_SECRET     required — HMAC key used to sign the confirmation link
//   TURNSTILE_SECRET_KEY optional — Cloudflare Turnstile secret. When set, the
//                                   Turnstile token is verified and required;
//                                   when unset, Turnstile is skipped so the form
//                                   keeps working until the widget is wired up.
//
// (RESEND_AUDIENCE_ID and SUBSCRIBE_OWNER are used by /api/confirm, not here.)

const crypto = require('crypto');

// HMAC-SHA256 of "<lowercased email>.<unix ts>", hex. Distinct message from the
// unsubscribe/one-click scheme (which signs the bare email), so a confirm link
// and an unsubscribe link can never be mistaken for one another.
function signConfirm(email, t, secret) {
  return crypto.createHmac('sha256', String(secret || ''))
    .update(String(email || '').trim().toLowerCase() + '.' + String(t))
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
  const TURNSTILE = process.env.TURNSTILE_SECRET_KEY;
  // BROADCAST_SECRET is now required: without it we cannot sign a confirm link.
  if (!KEY || !SECRET) return res.status(503).json({ ok: false, error: 'not_configured' });

  // Cloudflare Turnstile — only enforced once the secret is configured, so the
  // live form keeps working until the widget is added.
  if (TURNSTILE) {
    const token = (body.turnstileToken || body['cf-turnstile-response'] || '').toString();
    const fwd = (req.headers['x-forwarded-for'] || '').toString().split(',')[0].trim();
    const ok = await verifyTurnstile(token, fwd, TURNSTILE);
    if (!ok) return res.status(400).json({ ok: false, error: 'turnstile_failed' });
  }

  // Signed, time-limited confirmation link. /api/confirm re-signs and compares.
  const t = Math.floor(Date.now() / 1000);
  const k = signConfirm(email, t, SECRET);
  const confirmUrl = 'https://thefootballledger.co/api/confirm'
    + '?e=' + encodeURIComponent(email) + '&t=' + t + '&k=' + k;

  // Confirmation email — house style, single call to action, no em dashes.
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

  const send = (to, subject, html, text) => fetch('https://api.resend.com/emails', {
    method: 'POST',
    headers: { Authorization: 'Bearer ' + KEY, 'Content-Type': 'application/json' },
    body: JSON.stringify({ from: FROM, to: [to], subject: subject, html: html, text: text, reply_to: REPLY }),
  });

  try {
    const r = await send(email, 'Confirm your subscription to The Football Ledger', confirmHtml, confirmText);
    if (!(r && r.ok)) {
      const detail = await r.text().catch(function () { return ''; });
      return res.status(502).json({ ok: false, error: 'send_failed', detail: detail.slice(0, 300) });
    }
    // Owner-notify is deliberately NOT sent here — it moves to /api/confirm, so
    // the owner only hears about confirmed humans, not every bot that hits submit.
    return res.status(200).json({ ok: true, pending: true });
  } catch (e) {
    return res.status(500).json({ ok: false, error: 'exception' });
  }
};
