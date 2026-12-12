import { createPrivateKey, sign } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { setTimeout } from 'node:timers/promises';

const { GITHUB_ACTIONS, GITHUB_EVENT_NAME, GITHUB_REF, GITHUB_WORKFLOW_REF } = process.env;
if (GITHUB_ACTIONS !== 'true' || GITHUB_EVENT_NAME !== 'push' ||
    !/^refs\/tags\/v[0-9]+\.[0-9]+\.[0-9]+$/.test(GITHUB_REF) ||
    GITHUB_WORKFLOW_REF !== `yepengfan/yishi-app/.github/workflows/release.yml@${GITHUB_REF}`) {
  console.error('TestFlight commands require the GitHub Actions release workflow on a vX.Y.Z tag push. See docs/release.md.');
  process.exit(1);
}

const {
  ASC_KEY_PATH, ASC_KEY_ID, ASC_ISSUER_ID, BUILD_NUMBER, MARKETING_VERSION, RELEASE_DIR,
} = process.env;
const platformCodes = { iOS: 'IOS', macOS: 'MAC_OS' };
const platforms = process.argv.slice(2);
const deadline = Date.now() + 45 * 60_000;
const bundleID = 'com.yepengfan.yishi';

if (!ASC_KEY_PATH || !ASC_KEY_ID || !ASC_ISSUER_ID || !BUILD_NUMBER || !MARKETING_VERSION ||
    !RELEASE_DIR || !platforms.length || platforms.some(platform => !Object.hasOwn(platformCodes, platform))) {
  throw new Error('Expected App Store Connect credentials, release metadata and uploaded platforms.');
}

const key = createPrivateKey(readFileSync(ASC_KEY_PATH));

function authorization() {
  const now = Math.floor(Date.now() / 1000);
  const encode = value => Buffer.from(JSON.stringify(value)).toString('base64url');
  const header = encode({ alg: 'ES256', kid: ASC_KEY_ID, typ: 'JWT' });
  const claims = encode({ iss: ASC_ISSUER_ID, iat: now, exp: now + 300, aud: 'appstoreconnect-v1' });
  const message = `${header}.${claims}`;
  const signature = sign('sha256', Buffer.from(message), { key, dsaEncoding: 'ieee-p1363' });
  return `Bearer ${message}.${signature.toString('base64url')}`;
}

async function list(resource, parameters) {
  const url = new URL(`https://api.appstoreconnect.apple.com/v1/${resource}`);
  url.search = new URLSearchParams(parameters);
  const headers = { Authorization: authorization(), Accept: 'application/json' };
  while (Date.now() < deadline) {
    let response;
    try {
      response = await fetch(url, { headers, signal: AbortSignal.timeout(20_000) });
    } catch {
      console.log(`App Store Connect ${resource} request did not complete. Retrying.`);
    }
    if (response?.ok) {
      const { data } = await response.json();
      if (!Array.isArray(data)) throw new Error(`Unexpected App Store Connect ${resource} response.`);
      return data;
    }
    if (response) {
      await response.body?.cancel();
      const message = `App Store Connect ${resource} request returned HTTP ${response.status}.`;
      if (response.status !== 429 && response.status < 500) throw new Error(message);
      console.log(`${message} Retrying.`);
    }
    await setTimeout(30_000);
    headers.Authorization = authorization();
  }
  throw new Error('Timed out contacting App Store Connect.');
}

function report(platform, status) {
  writeFileSync(join(RELEASE_DIR, `${platform}-processing`), `${status}\n`);
  console.log(`${platform} processing: ${status}`);
}

async function waitForBuild(appID, platform) {
  const parameters = {
    'filter[app]': appID,
    'filter[version]': BUILD_NUMBER,
    'filter[preReleaseVersion.version]': MARKETING_VERSION,
    'filter[preReleaseVersion.platform]': platformCodes[platform],
    'fields[builds]': 'processingState,buildAudienceType',
  };
  let lastStatus;
  while (Date.now() < deadline) {
    const builds = await list('builds', parameters);
    if (builds.length > 1) throw new Error('More than one build matched the release.');
    const state = builds.length ? builds[0].attributes?.processingState : 'Awaiting visibility';
    if (!['Awaiting visibility', 'PROCESSING', 'VALID', 'FAILED', 'INVALID'].includes(state)) {
      throw new Error('Unrecognized App Store Connect processing state.');
    }
    if (state === 'VALID' && builds[0].attributes.buildAudienceType !== 'INTERNAL_ONLY') {
      throw new Error('App Store Connect did not mark the build internal-only.');
    }
    if (state !== lastStatus) {
      report(platform, state);
      lastStatus = state;
    }
    if (state === 'VALID') return true;
    if (state === 'FAILED' || state === 'INVALID') return false;
    await setTimeout(30_000);
  }
  report(platform, 'Timed out waiting for processing');
  return false;
}

try {
  const apps = await list('apps', { 'filter[bundleId]': bundleID, 'fields[apps]': 'bundleId' });
  if (apps.length !== 1 || apps[0].attributes?.bundleId !== bundleID) {
    throw new Error(`Expected one App Store Connect app for ${bundleID}.`);
  }
  const results = await Promise.all(platforms.map(async platform => {
    try {
      return await waitForBuild(apps[0].id, platform);
    } catch (error) {
      report(platform, 'Processing check failed');
      console.error(error.message);
      return false;
    }
  }));
  if (results.includes(false)) process.exitCode = 1;
} catch (error) {
  for (const platform of platforms) report(platform, 'Processing check failed');
  console.error(error.message);
  process.exitCode = 1;
}
