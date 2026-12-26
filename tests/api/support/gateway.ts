import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';

const ROOT = path.join(__dirname, '../../..');
const NAME = 'api-test-gateway';
const PORT = 10000;
// Đường dẫn cố định, không tìm theo PATH. Máy để docker chỗ khác thì đặt DOCKER_PATH
const DOCKER = process.env.DOCKER_PATH ?? '/usr/bin/docker';

function docker(args: string[], env: Record<string, string> = {}) {
  return execFileSync(DOCKER, args, { cwd: ROOT, env: { ...process.env, ...env }, stdio: ['ignore', 'pipe', 'pipe'] });
}

async function waitReady(url: string) {
  // Render gói free ngủ khi không có ai gọi nên lần đầu có thể lâu
  for (let i = 0; i < 40; i++) {
    const res = await fetch(`${url}/favicon.ico`, { signal: AbortSignal.timeout(10_000) }).catch(() => undefined);
    if (res?.status === 200) return;
    await new Promise((resolve) => setTimeout(resolve, 3000));
  }
  throw new Error('Kong chưa sẵn sàng');
}

/** Kong đang chạy thật nếu có GATEWAY_URL, không thì build từ repo và chạy tạm. hosts: biến DECK_* thật của môi trường. */
export async function startGateway(hosts: Record<string, string>) {
  const live = process.env.GATEWAY_URL;
  if (live) {
    await waitReady(live);
    return { url: live, stop: () => {} };
  }
  // Môi trường khác không dùng tới: để địa chỉ giả
  const names = new Set(fs.readFileSync(path.join(ROOT, 'gateway/kong.yaml'), 'utf8').match(/DECK_[A-Z_]+/g));
  const env = Object.fromEntries([...names].map((name) => [name, hosts[name] ?? 'neon.invalid']));
  const stop = () => {
    docker(['rm', '-f', NAME]);
  };
  docker(['build', '-q', '-f', 'docker/gateway/Dockerfile', '-t', NAME, '.']);
  docker(['run', '-d', '--name', NAME, '-p', `127.0.0.1:${PORT}:${PORT}`, ...[...names].flatMap((n) => ['-e', n]), NAME], env);
  try {
    await waitReady(`http://localhost:${PORT}`);
  } catch (error) {
    stop();
    throw error;
  }
  return { url: `http://localhost:${PORT}`, stop };
}
