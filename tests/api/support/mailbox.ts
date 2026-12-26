import { randomBytes } from 'node:crypto';
import { ImapFlow } from 'imapflow';
import { simpleParser } from 'mailparser';
import { mask, required } from './secret';

/**
 * Hộp Gmail gửi thư của môi trường, dùng luôn để nhận thư thử: thư gửi tới ten+abc@gmail.com về đúng hộp ten@gmail.com.
 * Chỉ tìm thư gửi tới địa chỉ vừa tạo, không đọc thư khác, không in nội dung ra log.
 */
export function createMailbox(env: string) {
  const user = required(`SMTP_USERNAME_${env.toUpperCase()}`);
  const pass = required(`SMTP_PASSWORD_${env.toUpperCase()}`);
  const [name, domain] = user.split('@');
  const address = `${name}+test${randomBytes(6).toString('hex')}@${domain}`;
  mask(address, user, pass);
  let lastUid = 0;

  /** Thư mới tới sau lần đọc trước. */
  async function waitForMail(timeoutMs = 60_000) {
    const client = new ImapFlow({ host: 'imap.gmail.com', port: 993, secure: true, auth: { user, pass }, logger: false });
    await client.connect();
    try {
      // Thư tự gửi cho mình có thể không vào Hộp thư đến, nên tìm trong Tất cả thư
      const all = (await client.list()).find((box) => box.specialUse === String.raw`\All`)?.path ?? 'INBOX';
      const deadline = Date.now() + timeoutMs;
      while (Date.now() < deadline) {
        await client.mailboxOpen(all, { readOnly: true });
        const found = await client.search({ to: address }, { uid: true });
        const uid = found ? found.find((id) => id > lastUid) : undefined;
        const message = uid ? await client.fetchOne(String(uid), { source: true }, { uid: true }) : undefined;
        const source = message ? message.source : undefined;
        if (uid && source) {
          lastUid = uid;
          const mail = await simpleParser(source);
          return { subject: mail.subject ?? '', html: mail.html || '' };
        }
        await new Promise((resolve) => setTimeout(resolve, 3000));
      }
      throw new Error(`Không thấy thư sau ${timeoutMs / 1000} giây`);
    } finally {
      await client.logout();
    }
  }
  return { address, waitForMail };
}
