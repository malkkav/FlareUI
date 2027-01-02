// Sends Locales/enUS.lua to CurseForge's localization tool (localization.yml runs this).
// CurseForge cuts a request off after 30 seconds and takes 18 to 30 for our list, so many tries fail. Small parts
// don't help: 400 phrases took 15 to 26 seconds (01-01-2027). So: one request, and up to 8 tries over about 25 minutes.
// Phrases dropped from the list are deleted there unless someone has translated them.
//   node tools/upload-phrases.js --dry     only show what would be sent
// Request format and escaping as in p3lim/curseforge-localizations, so the phrases keep their names there.
const fs = require('fs');
const path = require('path');
const ROOT = path.resolve(__dirname, '..');
const WAITS = [30, 60, 120, 180, 300, 300, 300];   // seconds before each new try
const SECOND = Number(process.env.CF_SECOND_MS || 1000);
const BASE = process.env.CF_BASE || 'https://legacy.curseforge.com';
const dry = process.argv.includes('--dry');

const id = /## X-Curse-Project-ID: (\d+)/.exec(fs.readFileSync(path.join(ROOT, 'FlareUI.toc'), 'utf8'))[1];
const unescape = s => s.replaceAll('\\n', '\n').replaceAll('\\t', '\t').replaceAll('\\"', '"').replaceAll("\\'", "'");
const quote = s => JSON.stringify(s).replace(/[\u007f-\uffff]/g, c => '\\u' + c.charCodeAt(0).toString(16).padStart(4, '0'));
const keys = new Set();
for (const m of fs.readFileSync(path.join(ROOT, 'Locales/enUS.lua'), 'utf8').matchAll(/^L\["((?:\\.|[^"\\])*)"\] = true\r?$/gm)) keys.add(unescape(m[1]));
if (keys.size < 1000) { console.error(`only ${keys.size} phrases in Locales/enUS.lua: nothing sent`); process.exit(1); }
const lines = [...keys].map(k => `L[${quote(k)}] = true`);

const wait = ms => new Promise(r => setTimeout(r, ms));
async function send() {
  for (let n = 1; ; n++) {
    const form = new FormData();
    form.append('metadata', JSON.stringify({ language: 'enUS', 'missing-phrase-handling': 'DeleteIfNoTranslations' }));
    form.append('localizations', lines.join('\n'));
    const start = Date.now();
    let problem, final;
    try {
      const res = await fetch(`${BASE}/api/projects/${id}/localization/import`,
        { method: 'POST', headers: { 'X-Api-Token': process.env.CF_API_KEY }, body: form, signal: AbortSignal.timeout(60000) });
      const text = await res.text();
      let data;
      try { data = JSON.parse(text); } catch { /* the cut-off answer is empty */ }
      if (res.status === 200 && data) { console.log(`try ${n}: sent in ${((Date.now() - start) / 1000).toFixed(1)} s`); return; }
      problem = `HTTP ${res.status}, ${(data && data.errorMessage) || 'no readable answer'}`;
      final = [400, 401, 403, 404].includes(res.status);   // wrong key, project or data: trying again won't help
    } catch (e) { problem = e.message; }
    console.log(`try ${n}: failed after ${((Date.now() - start) / 1000).toFixed(1)} s (${problem.replaceAll(process.env.CF_API_KEY, '***')})`);
    if (final || n > WAITS.length) throw new Error('the phrases were not sent');
    await wait(WAITS[n - 1] * SECOND);
  }
}

(async () => {
  console.log(`${lines.length} phrases`);
  if (dry) { console.log(lines.slice(0, 5).join('\n')); return; }
  if (!process.env.CF_API_KEY) throw new Error('CF_API_KEY is missing');
  await send();
})().catch(e => { console.error(e.message); process.exitCode = 1; });
