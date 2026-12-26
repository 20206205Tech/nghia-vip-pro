// Edge Function nhận góp ý từ khách và user đã đăng nhập, ghi vào Neon.
//   POST { "content": "...", "captchaToken": "<token Turnstile>" }
//   User đã đăng nhập gửi thêm header Authorization: Bearer <access token Supabase>.
// Secret do scripts/feedback/deploy.sh đặt; SUPABASE_URL có sẵn trên Supabase.
import { createRemoteJWKSet, jwtVerify } from 'jose';
import postgres from 'postgres';
import { handle } from './handler.ts';

function required(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new Error(`Thiếu ${name}`);
  return value;
}

const authUrl = `${required('SUPABASE_URL')}/auth/v1`;
const jwks = createRemoteJWKSet(new URL(`${authUrl}/.well-known/jwks.json`));
// prepare: false vì kết nối đi qua pooler của Neon
const sql = postgres(required('FEEDBACK_DATABASE_URL'), { max: 1, prepare: false, idle_timeout: 20 });
const turnstileSecret = required('TURNSTILE_SECRET_KEY');
const hashKey = await crypto.subtle.importKey(
  'raw',
  new TextEncoder().encode(required('FEEDBACK_HASH_KEY')),
  { name: 'HMAC', hash: 'SHA-256' },
  false,
  ['sign'],
);

const deps = {
  allowedOrigins: required('FEEDBACK_ALLOWED_ORIGINS').split(','),

  async verifyCaptcha(token: string, ip: string) {
    const res = await fetch('https://challenges.cloudflare.com/turnstile/v0/siteverify', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ secret: turnstileSecret, response: token, ...(ip === 'unknown' ? {} : { remoteip: ip }) }),
      signal: AbortSignal.timeout(10_000),
    });
    return (await res.json()).success === true;
  },

  async verifyUser(jwt: string) {
    try {
      const { payload } = await jwtVerify(jwt, jwks, { issuer: authUrl, audience: 'authenticated' });
      return payload.sub ?? null;
    } catch {
      return null;
    }
  },

  async hashSender(ip: string) {
    const mac = await crypto.subtle.sign('HMAC', hashKey, new TextEncoder().encode(ip));
    return Array.from(new Uint8Array(mac), (b) => b.toString(16).padStart(2, '0')).join('');
  },

  async save(userId: string | null, content: string, senderHash: string) {
    const [row] = await sql`select public.submit_feedback(${userId}, ${content}, ${senderHash}) as saved`;
    return row.saved as boolean;
  },
};

Deno.serve((req) => handle(req, deps));
