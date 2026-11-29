// Quick Playwright codegen for any site.
//
//   npm run codegen                 -> opens a blank page, navigate anywhere
//   npm run codegen -- <url>        -> starts at <url>
//
// The recording is written to temp/temp_YYYY_MM_DD_HH_MM_SS_micro.spec.ts.
// Login state (cookies/localStorage of every site you visit) is kept in one file,
// playwright/.auth/user.json: log in once, close the window, later runs start logged in.
const { spawnSync } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');

const root = path.resolve(__dirname, '..');

// Chỉ nhận URL http(s) hợp lệ, để giá trị truyền vào không bị hiểu thành option của CLI.
let url = process.argv[2];
if (url) {
  if (!/^[a-z]+:\/\//i.test(url)) url = `https://${url}`;
  let parsed;
  try {
    parsed = new URL(url);
  } catch {
    console.error(`URL không hợp lệ: ${process.argv[2]}`);
    process.exit(1);
  }
  if (!['http:', 'https:'].includes(parsed.protocol)) {
    console.error(`Chỉ hỗ trợ http/https: ${process.argv[2]}`);
    process.exit(1);
  }
  url = parsed.href;
}

// Relative (cwd = root) so the generated test.use({ storageState }) path stays portable.
const AUTH_FILE = 'playwright/.auth/user.json';
fs.mkdirSync(path.join(root, path.dirname(AUTH_FILE)), { recursive: true });
const hasAuth = fs.existsSync(path.join(root, AUTH_FILE));

const now = new Date();
const pad = (n, len = 2) => String(n).padStart(len, '0');
const micro = now.getMilliseconds() * 1000 + Number((process.hrtime.bigint() / 1000n) % 1000n);
const stamp = [
  now.getFullYear(), pad(now.getMonth() + 1), pad(now.getDate()),
  pad(now.getHours()), pad(now.getMinutes()), pad(now.getSeconds()), pad(micro, 6),
].join('_');

const outDir = path.join(root, 'temp');
fs.mkdirSync(outDir, { recursive: true });
const outFile = path.join(outDir, `temp_${stamp}.spec.ts`);

console.log(`Recording ${url || '(blank page)'}`);
console.log(`  -> ${path.relative(root, outFile)}`);
console.log(`  session: ${AUTH_FILE} ${hasAuth ? '(loaded)' : '(new - saved when you close the window)'}`);

const cli = require.resolve('@playwright/test/cli', { paths: [root] });
const args = [cli, 'codegen', '--device=Desktop Chrome', `--save-storage=${AUTH_FILE}`, '-o', outFile];
if (hasAuth) args.push(`--load-storage=${AUTH_FILE}`);
if (url) args.push('--', url);

const result = spawnSync(process.execPath, args, { stdio: 'inherit', cwd: root });
process.exit(result.status ?? 1);
