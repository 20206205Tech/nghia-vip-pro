// Môi trường được phép chạy test (tạo user, ghi dữ liệu). prod không bao giờ nằm trong danh sách này.
export const ALLOWED_E2E_ENVS = ['localhost', 'dev', 'stg'] as const;

export function assertNotProd(): string {
  const env = (process.env.E2E_ENV ?? '').trim().toLowerCase();
  if (!(ALLOWED_E2E_ENVS as readonly string[]).includes(env)) {
    throw new Error(
      `E2E_ENV="${process.env.E2E_ENV ?? ''}" không được phép. Chỉ chạy E2E trên: ${ALLOWED_E2E_ENVS.join(', ')} (không bao giờ prod).`,
    );
  }
  return env;
}
