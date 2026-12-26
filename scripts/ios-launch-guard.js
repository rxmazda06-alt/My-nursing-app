#!/usr/bin/env node
/*
 * iOS launch guard. Run before every iOS EAS build:
 *   node scripts/ios-launch-guard.js
 *
 * Why it exists: version 1.2.0 was built on the EAS "latest" image, which is
 * Xcode 27 (iOS 27 SDK). Apple requires apps built with that SDK to use the
 * UIKit scene life cycle, or iOS 27 kills them at launch. This project is on
 * Expo SDK 54 and has no scene manifest, so a Xcode 27 build cannot open on
 * iOS 27. Expo only supports scenes from SDK 57 (opt-in) and SDK 58 (default).
 *
 * The guard fails (exit 1) if any EAS build profile would build iOS with
 * Xcode 27 while the app has no scene support. Read-only: it changes nothing.
 */
const fs = require('fs');
const path = require('path');

const root = process.cwd();
const read = (p) => fs.readFileSync(path.join(root, p), 'utf8');
const exists = (p) => fs.existsSync(path.join(root, p));

const problems = [];
const ok = (msg) => console.log('PASS  ' + msg);
const fail = (msg) => { console.log('FAIL  ' + msg); problems.push(msg); };

// Images that build with Xcode 27 (iOS 27 SDK). "latest" and "sdk-58" point there.
const XCODE27 = (img) => img === 'latest' || /^sdk-(5[89]|[6-9]\d)$/.test(img) || /xcode-2[7-9]/.test(img);
// Images known to build with Xcode 26 or older for this project.
const SAFE_FOR_SDK54 = new Set([
  'sdk-54',
  'macos-sequoia-15.6-xcode-26.0',
  'macos-sequoia-15.5-xcode-26.0',
  'macos-sequoia-15.6-xcode-26.1',
  'macos-sequoia-15.6-xcode-26.2',
  'macos-sequoia-15.6-xcode-16.4',
]);

if (!exists('eas.json') || !exists('package.json') || !exists('app.json')) {
  console.log('STOP  Run this from the repo root (eas.json, package.json and app.json must be here).');
  process.exit(2);
}

const eas = JSON.parse(read('eas.json'));
const pkg = JSON.parse(read('package.json'));
const app = JSON.parse(read('app.json'));

const expoRange = (pkg.dependencies && pkg.dependencies.expo) || '';
const expoMajor = parseInt((expoRange.match(/(\d+)/) || [])[1] || '0', 10);

// Scene support signals
const infoPath = 'ios/NCLEXClinicalTrainer/Info.plist';
const hasSceneManifest = exists(infoPath) && read(infoPath).includes('UIApplicationSceneManifest');
const plugins = (app.expo && app.expo.plugins) || [];
const sceneOptIn = plugins.some((p) => Array.isArray(p) && p[0] === 'expo-build-properties'
  && p[1] && p[1].ios && p[1].ios.enableSceneSupport === true);
const hasSceneSupport = expoMajor >= 58 || (expoMajor === 57 && sceneOptIn) || hasSceneManifest;

console.log(`INFO  Expo SDK ${expoMajor || 'unknown'} (${expoRange}); scene support: ${hasSceneSupport ? 'yes' : 'no'}`);

const profiles = (eas.build) || {};
for (const [name, prof] of Object.entries(profiles)) {
  const img = prof && prof.ios && prof.ios.image;
  if (!img) {
    // "auto" picks the image that matches the Expo SDK (sdk-54 here). Safe, but pin production.
    if (name === 'production') fail(`production has no ios.image; pin it to "sdk-54"`);
    else ok(`${name}: ios.image not set (EAS "auto" picks the SDK ${expoMajor} image)`);
    continue;
  }
  if (XCODE27(img) && !hasSceneSupport) {
    fail(`${name}: ios.image "${img}" builds with Xcode 27, and this app has no scene support, so it will not open on iOS 27. Use "sdk-54".`);
  } else if (expoMajor === 54 && !SAFE_FOR_SDK54.has(img) && !XCODE27(img)) {
    fail(`${name}: ios.image "${img}" is not a known image for Expo SDK 54. Use "sdk-54".`);
  } else {
    ok(`${name}: ios.image "${img}"`);
  }
}

// Version consistency (app.json vs native Info.plist)
if (exists(infoPath)) {
  const m = read(infoPath).match(/<key>CFBundleShortVersionString<\/key>\s*<string>([^<]+)<\/string>/);
  const nativeV = m && m[1];
  const appV = app.expo && app.expo.version;
  if (nativeV && appV && nativeV !== appV) console.log(`WARN  version mismatch: app.json ${appV} vs Info.plist ${nativeV} (the store uses Info.plist)`);
  else ok(`version ${appV} in app.json and Info.plist`);
}

console.log('\nRESULT: ' + (problems.length ? 'STOP. Do not build iOS.' : 'GO. Safe to build iOS.'));
process.exit(problems.length ? 1 : 0);
