#!/usr/bin/env node
// 将 App Store Connect 上 PREPARE_FOR_SUBMISSION 的版本草稿对齐到目标版本号。
// 用法: node asc-sync-version.mjs <version> [platforms=IOS,MAC_OS]
// 环境: ASC_KEY_ID / ASC_ISSUER_ID / ASC_KEY_P8 (PEM 或 base64)
import { createPrivateKey, sign } from 'node:crypto';

const version = process.argv[2];
const platforms = new Set((process.argv[3] || 'IOS,MAC_OS').split(',').filter(Boolean));
const bundleId = process.env.BUNDLE_ID || 'com.orzmusic.app';
const keyId = process.env.ASC_KEY_ID;
const issuer = process.env.ASC_ISSUER_ID;
let rawKey = process.env.ASC_KEY_P8 || '';
if (!version || !keyId || !issuer || !rawKey) {
  console.error('usage: ASC_KEY_ID=... ASC_ISSUER_ID=... ASC_KEY_P8=... node asc-sync-version.mjs <version> [platforms]');
  process.exit(2);
}
if (!rawKey.includes('BEGIN PRIVATE KEY')) rawKey = Buffer.from(rawKey, 'base64').toString('utf8');
const key = createPrivateKey(rawKey);
const b64u = (value) => Buffer.from(value).toString('base64url');
const now = Math.floor(Date.now() / 1000);
const header = b64u(JSON.stringify({ alg: 'ES256', kid: keyId, typ: 'JWT' }));
const payload = b64u(JSON.stringify({ iss: issuer, iat: now, exp: now + 1200, aud: 'appstoreconnect-v1' }));
const token = `${header}.${payload}.${sign('sha256', Buffer.from(`${header}.${payload}`), { key, dsaEncoding: 'ieee-p1363' }).toString('base64url')}`;

async function api(path, options = {}) {
  const response = await fetch(`https://api.appstoreconnect.apple.com${path}`, {
    ...options,
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
      ...(options.headers || {}),
    },
  });
  const text = await response.text();
  const body = text ? JSON.parse(text) : {};
  if (!response.ok) {
    throw new Error(`${options.method || 'GET'} ${path} -> ${response.status}: ${text}`);
  }
  return body;
}

const apps = await api('/v1/apps?limit=200');
const app = (apps.data || []).find((item) => item.attributes?.bundleId === bundleId);
if (!app) throw new Error(`App not found for bundle id ${bundleId}`);
const versions = await api(`/v1/apps/${app.id}/appStoreVersions?limit=200`);
for (const row of versions.data || []) {
  const platform = row.attributes?.platform;
  if (!platforms.has(platform)) continue;
  const state = row.attributes?.appStoreState;
  console.log(`ASC ${platform}: version=${row.attributes?.versionString} state=${state} id=${row.id}`);
  if (state !== 'PREPARE_FOR_SUBMISSION') continue;
  if (row.attributes?.versionString === version) {
    console.log(`ASC ${platform}: already on ${version}`);
    continue;
  }
  await api(`/v1/appStoreVersions/${row.id}`, {
    method: 'PATCH',
    body: JSON.stringify({
      data: {
        type: 'appStoreVersions',
        id: row.id,
        attributes: { versionString: version },
      },
    }),
  });
  console.log(`ASC ${platform}: updated versionString ${row.attributes?.versionString} -> ${version}`);
}
