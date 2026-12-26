export function required(name: string): string {
  const value = process.env[name];
  if (!value) throw new Error(`Thiếu biến môi trường ${name}`);
  return value;
}

/** Che giá trị trong log của GitHub Actions. */
export function mask(...values: string[]) {
  if (!process.env.GITHUB_ACTIONS) return;
  for (const value of values) console.log(`::add-mask::${value}`);
}
