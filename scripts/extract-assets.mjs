// Giải nén asset Tiny Swords từ Resources/*.zip vào public/assets/.
// Bỏ thư mục __MACOSX, file .DS_Store và thư mục gốc trong zip.
// Chạy tự động trước `npm run dev` và `npm run build`; bỏ qua nếu đã giải nén.
import AdmZip from 'adm-zip';
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const outRoot = join(root, 'public', 'assets');

const PACKS = [
  { zip: 'Tiny Swords (Free Pack).zip', out: 'free' },
  { zip: 'Tiny Swords.zip', out: 'update010' },
];

const force = process.argv.includes('--force');

/** Tên file an toàn cho web: bỏ dấu ngoặc, thay khoảng trắng bằng '_' (giống src/assets.ts). */
export function safeName(segment) {
  return segment.replace(/[()]/g, '').trim().replace(/\s+/g, '_');
}

function fingerprint(path) {
  const s = statSync(path);
  return createHash('sha1').update(`${s.size}:${s.mtimeMs}`).digest('hex');
}

for (const pack of PACKS) {
  const zipPath = join(root, 'Resources', pack.zip);
  if (!existsSync(zipPath)) {
    console.error(`[assets] Không tìm thấy ${zipPath}`);
    process.exit(1);
  }
  const dest = join(outRoot, pack.out);
  const marker = join(dest, '.extracted');
  const fp = fingerprint(zipPath);
  if (!force && existsSync(marker) && readFileSync(marker, 'utf8') === `v2:${fp}`) {
    console.log(`[assets] ${pack.out}: đã có, bỏ qua`);
    continue;
  }
  rmSync(dest, { recursive: true, force: true });
  mkdirSync(dest, { recursive: true });

  let count = 0;
  for (const entry of new AdmZip(zipPath).getEntries()) {
    const name = entry.entryName.replace(/\\/g, '/');
    if (entry.isDirectory) continue;
    if (name.startsWith('__MACOSX/') || name.split('/').includes('__MACOSX')) continue;
    if (name.endsWith('.DS_Store')) continue;
    // Bỏ thư mục gốc, ví dụ "Tiny Swords (Free Pack)/Units/..." -> "Units/..."
    const rel = name.split('/').slice(1).map(safeName).join('/');
    if (!rel || rel.includes('..')) continue;
    const target = join(dest, rel);
    mkdirSync(dirname(target), { recursive: true });
    writeFileSync(target, entry.getData());
    count++;
  }
  writeFileSync(marker, `v2:${fp}`);
  console.log(`[assets] ${pack.out}: giải nén ${count} file`);
}
