import fs from 'node:fs';
import path from 'node:path';
import { neon } from '@neondatabase/serverless';
import { mask, required } from './secret';

const VARIABLES = path.join(__dirname, '../../../code/infra/terraform/neon/variables.tf');

async function get(apiPath: string) {
  const res = await fetch(`https://console.neon.tech/api/v2${apiPath}`, {
    headers: { Authorization: `Bearer ${required('NEON_API_KEY')}` },
  });
  if (!res.ok) throw new Error(`Neon API trả HTTP ${res.status}`);
  return res.json();
}

/** Địa chỉ Data API và hàm chạy SQL bằng quyền chủ database, để kiểm tra và dọn dữ liệu thử. */
export async function connectNeon(projectName: string) {
  const org = /"(org-[a-z0-9-]+)"/.exec(fs.readFileSync(VARIABLES, 'utf8'))?.[1];
  const { projects } = await get(`/projects?org_id=${org}&limit=100&search=${projectName}`);
  const found = projects.filter((p: { name: string }) => p.name === projectName);
  if (found.length !== 1) throw new Error(`Không tìm thấy đúng một project Neon tên ${projectName}`);

  const project = `/projects/${found[0].id}`;
  const { branches } = await get(`${project}/branches`);
  const branch = branches.find((b: { default: boolean }) => b.default).id;
  const { url } = await get(`${project}/branches/${branch}/data-api/neondb`);
  const { uri } = await get(`${project}/connection_uri?database_name=neondb&role_name=neondb_owner&pooled=false`);
  mask(url, new URL(url).hostname, uri, new URL(uri).password);
  return { url: url as string, sql: neon(uri) };
}
