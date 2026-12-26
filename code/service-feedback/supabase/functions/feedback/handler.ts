// Xử lý request gửi góp ý. Không gọi mạng trực tiếp: mọi thứ bên ngoài đi qua Deps để test được.
export interface Deps {
  allowedOrigins: string[];
  /** Kiểm tra captcha Turnstile. */
  verifyCaptcha(token: string, ip: string): Promise<boolean>;
  /** Trả về id user, hoặc null khi token sai / hết hạn. */
  verifyUser(jwt: string): Promise<string | null>;
  hashSender(ip: string): Promise<string>;
  /** Trả về false khi người gửi đã hết lượt. */
  save(userId: string | null, content: string, senderHash: string): Promise<boolean>;
}

const MAX_CONTENT = 5000;
const MAX_BODY_BYTES = 32_000;

export function clientIp(headers: Headers): string {
  return headers.get('x-forwarded-for')?.split(',')[0].trim() || 'unknown';
}

export async function handle(req: Request, deps: Deps): Promise<Response> {
  const origin = req.headers.get('origin');
  const headers: Record<string, string> = { 'Content-Type': 'application/json', Vary: 'Origin' };
  if (origin && deps.allowedOrigins.includes(origin)) {
    headers['Access-Control-Allow-Origin'] = origin;
    headers['Access-Control-Allow-Headers'] = 'authorization, apikey, content-type, x-client-info';
    headers['Access-Control-Allow-Methods'] = 'POST, OPTIONS';
  }
  const reply = (status: number, body: unknown) => new Response(JSON.stringify(body), { status, headers });
  const fail = (status: number, error: string) => reply(status, { error });

  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers });
  if (req.method !== 'POST') return fail(405, 'method_not_allowed');

  const raw = await req.text();
  if (raw.length > MAX_BODY_BYTES) return fail(413, 'too_large');
  let body: { content?: unknown; captchaToken?: unknown } | null;
  try {
    body = JSON.parse(raw);
  } catch {
    return fail(400, 'invalid_json');
  }
  const content = typeof body?.content === 'string' ? body.content.trim() : '';
  // Đếm theo ký tự như length() của Postgres, và bỏ ký tự NUL mà Postgres không lưu được
  if (!content || [...content].length > MAX_CONTENT || content.includes('\0')) return fail(400, 'invalid_content');
  const captcha = body?.captchaToken;
  if (typeof captcha !== 'string' || !captcha) return fail(400, 'captcha_required');

  try {
    const ip = clientIp(req.headers);
    if (!(await deps.verifyCaptcha(captcha, ip))) return fail(403, 'captcha_failed');

    // Không có token thì là khách. Có token mà sai thì báo lỗi, không âm thầm coi là khách.
    let userId: string | null = null;
    const jwt = /^Bearer (.+)$/i.exec(req.headers.get('authorization') ?? '')?.[1];
    if (jwt) {
      userId = await deps.verifyUser(jwt);
      if (!userId) return fail(401, 'invalid_token');
    }

    const saved = await deps.save(userId, content, await deps.hashSender(ip));
    return saved ? reply(201, { ok: true }) : fail(429, 'rate_limited');
  } catch (error) {
    console.error('feedback:', error instanceof Error ? error.message : error);
    return fail(500, 'internal_error');
  }
}
