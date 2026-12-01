#!/usr/bin/env node
/**
 * Keep the SDK version references in sync with `audio-core-sdk.lock.json`.
 *
 * Usage: node script/check-sdk-docs.mjs [--strict]
 *
 * The lockfile is the single source of truth. Every file below pins the SDK
 * version in prose, a build manifest or a runtime assertion, so it must mention
 * the locked version. Historical mentions of older versions are fine (release
 * notes, migration docs); a *missing* current version is the drift we care
 * about — it means an upgrade skipped that file.
 */
import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import process from 'node:process';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const strict = process.argv.includes('--strict');

const lock = JSON.parse(readFileSync(resolve(root, 'audio-core-sdk.lock.json'), 'utf8'));
const version = lock.version;

const pinnedFiles = [
  'AGENTS.md',
  'README.md',
  'Docs/orz-audio-core.md',
  'Docs/format-support.md',
  'clients/apple/README.md',
  'clients/apple/Package.swift',
  'clients/apple/THIRD_PARTY_NOTICES.md',
  'clients/apple/docs/architecture.md',
  'clients/apple/Tests/OrzMusicNativeTests/NativeDecoderTests.swift',
  // The Android app consumes the official AAR; the version lives in its
  // gradle default and in the generated core manifest.
  'clients/android/app/build.gradle.kts',
  'clients/android/core/decoder-profile.json',
  'clients/android/core/src/main/kotlin/com/jokerhub/orzmusic/core/playback/DecoderManifest.kt',
  'Sources/OrzAudioKit/DecoderManifest.generated.swift',
];

const stale = [];
for (const file of pinnedFiles) {
  let content;
  try {
    content = readFileSync(resolve(root, file), 'utf8');
  } catch {
    stale.push({ file, reason: 'missing file' });
    continue;
  }
  if (!content.includes(version)) stale.push({ file, reason: `does not mention ${version}` });
}

if (stale.length === 0) {
  console.log(`SDK version references match audio-core-sdk.lock.json (${version})`);
  process.exit(0);
}

const message = stale.map(item => `  ${item.file}: ${item.reason}`);
if (strict) {
  console.error(`SDK version references are stale (lockfile says ${version}):`);
  console.error(message.join('\n'));
  process.exit(1);
}
console.warn(`warning: SDK version references are stale (lockfile says ${version}):`);
console.warn(message.join('\n'));
console.warn('Use --strict once the next upgrade lands.');
