#!/usr/bin/env node
// Deploys the Edge Functions to the Erundz Supabase project through the
// Management API (no Supabase CLI or Docker needed).
//
//   node supabase/deploy-functions.js [--simulator] [function-name ...]
//
// Reads SUPABASE_PROJECT_REF and SUPABASE_ACCESS_TOKEN from the repo-root .env.
// Each function is uploaded as ONE file: its index.ts with the _shared files it
// uses inlined in front, so the deployed code needs no relative imports.
// Optionally sets PAYSTACK_SECRET_KEY (from PAYMENTS_SECRET_KEY in .env) as a
// function secret when it is present.
//
// --simulator sets SIMULATOR_ENABLED=true, which switches on the dev-only
// simulate-provider function. Use it on the dev project ONLY; without it the
// function refuses every call. Remove the function before any release.
const fs = require('fs');
const path = require('path');

const root = path.resolve(__dirname, '..');
const env = Object.fromEntries(
  fs.readFileSync(path.join(root, '.env'), 'utf8').split(/\r?\n/)
    .filter((l) => /^[A-Z_0-9]+=/.test(l))
    .map((l) => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1).trim()]),
);
const ref = env.SUPABASE_PROJECT_REF;
const headers = { Authorization: `Bearer ${env.SUPABASE_ACCESS_TOKEN}` };
const api = `https://api.supabase.com/v1/projects/${ref}`;

const functionsDir = path.join(__dirname, 'functions');
const all = fs.readdirSync(functionsDir).filter((d) => !d.startsWith('_') && fs.existsSync(path.join(functionsDir, d, 'index.ts')));
const args = process.argv.slice(2);
const withSimulator = args.includes('--simulator');
const names = args.filter((a) => !a.startsWith('--'));
const wanted = names.length ? names : all;
const sharedDir = path.join(functionsDir, '_shared');
const sharedImport = /import\s*\{[^}]*\}\s*from\s*'\.\.\/_shared\/[a-z-]+\.ts';\s*/g;
const shared = (file) => fs.readFileSync(path.join(sharedDir, file), 'utf8');

async function retry(fn, tries = 4) {
  for (let i = 0; ; i++) {
    try { return await fn(); } catch (e) {
      if (i >= tries - 1 || !/fetch failed/i.test(String(e.message))) throw e;
      await new Promise((r) => setTimeout(r, 1500 * (i + 1)));
    }
  }
}

(async () => {
  for (const name of wanted) {
    if (!all.includes(name)) throw new Error(`unknown function: ${name}`);
    const entry = fs.readFileSync(path.join(functionsDir, name, 'index.ts'), 'utf8');
    // common.ts always; other shared files only where the function imports them.
    const parts = ['common.ts', ...fs.readdirSync(sharedDir).filter((f) => f !== 'common.ts' && entry.includes(`_shared/${f}`))];
    const source = `${parts.map(shared).join('\n')}\n// ---- ${name}/index.ts ----\n${entry.replace(sharedImport, '')}`;

    const form = new FormData();
    form.append('metadata', JSON.stringify({ name, entrypoint_path: 'index.ts', verify_jwt: false }));
    form.append('file', new Blob([source], { type: 'application/typescript' }), 'index.ts');

    const res = await retry(() => fetch(`${api}/functions/deploy?slug=${name}`, { method: 'POST', headers, body: form }));
    const text = await res.text();
    console.log(`${name}: HTTP ${res.status}`, res.ok ? 'deployed' : text.slice(0, 600));
    if (!res.ok) process.exitCode = 1;
  }

  if (withSimulator) {
    const res = await retry(() => fetch(`${api}/secrets`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify([{ name: 'SIMULATOR_ENABLED', value: 'true' }]),
    }));
    console.log('SIMULATOR_ENABLED secret:', res.ok ? 'set (dev only!)' : `HTTP ${res.status}`);
  }

  if (env.GOOGLE_ROUTES_API_KEY) {
    const res = await retry(() => fetch(`${api}/secrets`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify([{ name: 'GOOGLE_ROUTES_API_KEY', value: env.GOOGLE_ROUTES_API_KEY }]),
    }));
    console.log('GOOGLE_ROUTES_API_KEY secret:', res.ok ? 'set' : `HTTP ${res.status}`);
  } else {
    console.log('GOOGLE_ROUTES_API_KEY secret: skipped (empty in .env: riders move in a straight line)');
  }

  if (env.PAYMENTS_SECRET_KEY) {
    const res = await retry(() => fetch(`${api}/secrets`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify([{ name: 'PAYSTACK_SECRET_KEY', value: env.PAYMENTS_SECRET_KEY }]),
    }));
    console.log('PAYSTACK_SECRET_KEY secret:', res.ok ? 'set' : `HTTP ${res.status}`);
  } else {
    console.log('PAYSTACK_SECRET_KEY secret: skipped (PAYMENTS_SECRET_KEY is empty in .env)');
  }
})().catch((e) => { console.error('ERR', e.message); process.exit(1); });
