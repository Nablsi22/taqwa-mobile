#!/usr/bin/env node
// =============================================================================
// Vendors (self-hosts) the Firebase JS SDK files the web app needs for push
// notifications, so the page loads no script from any other site and its
// Content-Security-Policy can be `script-src 'self'`.
//
//   node tool/vendor_firebase_js.mjs 12.9.0
//
// The version must equal the one FlutterFire expects
// (firebase_core_web → lib/src/firebase_sdk_version.dart); tool/build_web.ps1
// checks this before every build.
//
// What it does, and refuses to do:
//   1. Reads the official npm metadata for `firebase@<version>`.
//   2. Downloads that exact tarball and verifies it against the registry's
//      SHA-512 integrity value — any mismatch aborts with nothing written.
//   3. Extracts only the four CDN builds, and records the package licence
//      (Apache-2.0) in LICENSE.txt.
//   4. Rewrites the single absolute import in firebase-messaging.js
//      (https://www.gstatic.com/firebasejs/<v>/firebase-app.js) to the local
//      ./firebase-app.js, and verifies no other remote import remains.
//   5. Writes web/vendor/firebase/ atomically (temp folder, then rename) with
//      SOURCE.json recording the version, tarball, integrity and file hashes.
// =============================================================================

import { createHash } from 'node:crypto';
import { existsSync } from 'node:fs';
import { mkdir, rename, writeFile } from 'node:fs/promises';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { gunzipSync } from 'node:zlib';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const TARGET = join(ROOT, 'web', 'vendor', 'firebase');
const WANTED = [
  'firebase-app.js',
  'firebase-messaging.js',
  'firebase-app-compat.js',
  'firebase-messaging-compat.js',
];

function fail(message) {
  console.error(`\n✗ ${message}\n  Nothing was changed.`);
  process.exit(1);
}

const version = process.argv[2];
if (!/^\d+\.\d+\.\d+$/.test(version ?? '')) {
  fail('Usage: node tool/vendor_firebase_js.mjs <version>   (e.g. 12.9.0)');
}

async function fetchBuffer(url) {
  const response = await fetch(url, { redirect: 'follow' });
  if (!response.ok) fail(`${url} → HTTP ${response.status}`);
  return Buffer.from(await response.arrayBuffer());
}

/** Minimal POSIX/ustar reader: yields { name, data } for regular files. */
function* untar(buffer) {
  let offset = 0;
  while (offset + 512 <= buffer.length) {
    const header = buffer.subarray(offset, offset + 512);
    if (header.every((b) => b === 0)) return;
    const field = (start, length) =>
      header.subarray(start, start + length).toString('utf8').replace(/\0.*$/s, '');
    const name = field(0, 100);
    const prefix = field(345, 155);
    const size = parseInt(field(124, 12).trim() || '0', 8);
    const type = String.fromCharCode(header[156] || 48);
    const fullName = prefix ? `${prefix}/${name}` : name;
    offset += 512;
    if (type === '0' || type === '\0') {
      yield { name: fullName, data: buffer.subarray(offset, offset + size) };
    }
    offset += Math.ceil(size / 512) * 512;
  }
}

const sha256 = (data) => createHash('sha256').update(data).digest('hex');

const meta = JSON.parse(
  (await fetchBuffer(`https://registry.npmjs.org/firebase/${version}`)).toString('utf8'),
);
const tarballUrl = meta?.dist?.tarball;
const integrity = meta?.dist?.integrity;
if (typeof tarballUrl !== 'string' || !tarballUrl.startsWith('https://registry.npmjs.org/')) {
  fail('Unexpected tarball URL in the npm metadata');
}
if (typeof integrity !== 'string' || !integrity.startsWith('sha512-')) {
  fail('The npm metadata has no SHA-512 integrity value');
}

const tarball = await fetchBuffer(tarballUrl);
const actual = 'sha512-' + createHash('sha512').update(tarball).digest('base64');
if (actual !== integrity) fail(`Integrity mismatch for ${tarballUrl}`);

const files = new Map();
for (const entry of untar(gunzipSync(tarball))) {
  const base = entry.name.replace(/^package\//, '');
  if (WANTED.includes(base)) files.set(base, Buffer.from(entry.data));
  if (base === 'package.json') files.set('package.json', Buffer.from(entry.data));
}
const packageJson = files.get('package.json');
files.delete('package.json');
const license = packageJson ? JSON.parse(packageJson.toString('utf8')).license : undefined;
if (typeof license !== 'string' || !license) fail('package.json declares no licence');
for (const name of WANTED) {
  if (!files.has(name)) fail(`${name} is missing from firebase@${version}`);
}

const remoteApp = `https://www.gstatic.com/firebasejs/${version}/firebase-app.js`;
const messaging = files.get('firebase-messaging.js').toString('utf8');
const occurrences = messaging.split(remoteApp).length - 1;
if (occurrences < 1) fail(`firebase-messaging.js does not import ${remoteApp}`);
const rewritten = messaging.split(remoteApp).join('./firebase-app.js');
if (/(from\s*|import\s*\(\s*)["']https?:/.test(rewritten)) {
  fail('firebase-messaging.js still imports a remote module after rewriting');
}
files.set('firebase-messaging.js', Buffer.from(rewritten, 'utf8'));

for (const name of ['firebase-app.js', 'firebase-app-compat.js', 'firebase-messaging-compat.js']) {
  if (/(from\s*|import\s*\(\s*)["']https?:/.test(files.get(name).toString('utf8'))) {
    fail(`${name} imports a remote module`);
  }
}

files.set(
  'LICENSE.txt',
  Buffer.from(
    `Firebase JavaScript SDK ${version} — https://github.com/firebase/firebase-js-sdk\n` +
      `Copyright Google LLC. Licensed under the ${license} licence:\n` +
      'https://www.apache.org/licenses/LICENSE-2.0\n' +
      `Source tarball: ${tarballUrl}\n` +
      'firebase-messaging.js: its import of firebase-app.js was changed to a local path.\n',
    'utf8',
  ),
);

const temp = `${TARGET}.tmp-${process.pid}`;
await mkdir(temp, { recursive: true });
const hashes = {};
for (const [name, data] of files) {
  await writeFile(join(temp, name), data);
  hashes[name] = sha256(data);
}
await writeFile(
  join(temp, 'SOURCE.json'),
  JSON.stringify(
    {
      package: 'firebase',
      version,
      license,
      tarball: tarballUrl,
      integrity,
      rewritten: { 'firebase-messaging.js': `${remoteApp} → ./firebase-app.js` },
      sha256: hashes,
      fetchedAt: new Date().toISOString(),
    },
    null,
    2,
  ) + '\n',
);

if (existsSync(TARGET)) {
  const old = `${TARGET}.old-${Date.now()}`;
  await rename(TARGET, old);
  console.log(`Previous copy kept at ${old} (delete it when satisfied).`);
}
await rename(temp, TARGET);

console.log(`✓ Firebase JS SDK ${version} vendored into web/vendor/firebase/`);
for (const [name, hash] of Object.entries(hashes)) console.log(`  ${name}  sha256:${hash}`);
