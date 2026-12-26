import { randomUUID } from 'node:crypto';
import { createClient } from '@supabase/supabase-js';
import { mask, required } from './secret';

const noPersist = { auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false } };

export interface Person {
  id: string;
  token: string;
}

async function management(apiPath: string, env: string) {
  const token = required(`SUPABASE_ACCESS_TOKEN_${env.toUpperCase()}`);
  const res = await fetch(`https://api.supabase.com/v1/projects${apiPath}`, { headers: { Authorization: `Bearer ${token}` } });
  if (!res.ok) throw new Error(`Supabase API trả HTTP ${res.status}`);
  return res.json();
}

/** Tạo một khách ẩn danh và hai user đã đăng nhập trên Supabase của môi trường. */
export async function createPeople(env: string) {
  const projects: { id: string; name: string }[] = await management('', env);
  const found = projects.filter((p) => p.name === `nghia-vip-${env}`);
  if (found.length !== 1) throw new Error(`Không tìm thấy đúng một project Supabase nghia-vip-${env}`);
  const ref = found[0].id;
  mask(ref);
  const keys: { name: string; api_key: string }[] = await management(`/${ref}/api-keys?reveal=true`, env);
  const key = (name: string) => {
    const value = keys.find((k) => k.name === name)?.api_key;
    if (!value) throw new Error(`Supabase ${env} không có khoá ${name}`);
    mask(value);
    return value;
  };
  const connect = (name: string) => createClient(`https://${ref}.supabase.co`, key(name), noPersist);
  const admin = connect('service_role').auth.admin;
  const created: string[] = [];

  const remove = async () => {
    for (const id of created) {
      const { error } = await admin.deleteUser(id);
      if (error) console.warn(`Chưa xoá được user thử: ${error.message}`);
    }
  };
  const guest = async (): Promise<Person> => {
    const { data, error } = await connect('anon').auth.signInAnonymously();
    if (error || !data.session) throw new Error(`Đăng nhập ẩn danh lỗi: ${error?.message}`);
    created.push(data.session.user.id);
    mask(data.session.access_token);
    return { id: data.session.user.id, token: data.session.access_token };
  };
  const member = async (): Promise<Person> => {
    const login = { email: `api-test-${randomUUID()}@example.com`, password: randomUUID() };
    mask(login.password);
    const { data: made, error: failed } = await admin.createUser({ ...login, email_confirm: true });
    if (failed) throw new Error(`Tạo user thử lỗi: ${failed.message}`);
    created.push(made.user.id);
    const { data, error } = await connect('anon').auth.signInWithPassword(login);
    if (error) throw new Error(`Đăng nhập user thử lỗi: ${error.message}`);
    mask(data.session.access_token);
    return { id: made.user.id, token: data.session.access_token };
  };

  try {
    return {
      guest: await guest(),
      userA: await member(),
      userB: await member(),
      created,
      supabaseHost: `${ref}.supabase.co`,
      anonKey: key('anon'),
      remove,
    };
  } catch (error) {
    await remove();
    throw error;
  }
}
