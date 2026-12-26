// Rebuilds the built-in flight times: Modules/FlightTimesData.lua for the addon and docs/flight-times.md, the
// table people read. Run when a patch changes the flight paths, with the client's build:
//   node tools/flighttimes.js 1.60.1.71619
// or to add the flights a player sent in (what /fui flights shows, from a file or pasted in), credited to a name:
//   node tools/flighttimes.js 1.60.1.71619 add <name> [file]
//
// A direct flight's time is its path's length in the game's tables over the flight speed. A flight with stops is
// its legs added up, less what the game saves by cutting the corner at a stop. It does that at some stops and not
// at others, and no table says where, so the saving comes from flights people timed: tools/flights/reports.csv
// (timed in Forever) and tools/flights/inflight.json (the InFlight addon's times, MIT License).
const fs = require('fs');
const path = require('path');

const SPEED = 30;                              // yards a second, from timed flights
const FAST = { speed: 50, nodes: [559, 3242] };   // Mount Hyjal's flights are faster, also from timed flights
const LEFT_OUT = [59, 60, 62, 63, 84, 85, 86, 87];   // Alterac Valley, the druids' Nighthaven, the Plaguelands towers
// Stops where timed flights show the corner cut: Stormwind, Ironforge, Undercity, Darkshire, Bloodvenom Post,
// Splintertree Post, Thorium Point. Only there is a saving nobody timed estimated from the paths' shape (Corner).
const CUT_STOPS = [2, 6, 11, 12, 48, 61, 74];
const NEAR = 3;                                // seconds two times of one flight may differ
const FACTIONS = { Alliance: 1, Horde: 2 };    // TaxiNodes.Flags
const ISSUE = 'https://github.com/malkkav/FlareUI/issues/new?template=flight-times.yml';

const ROOT = path.join(__dirname, '..');
const REPORTS = path.join(__dirname, 'flights/reports.csv');
const HEAD = 'route,seconds,build,by,route_seen';
const BUILD = /^\d+\.\d+\.\d+\.\d+$/;

const [build, command, by, file] = process.argv.slice(2);
if (!BUILD.test(build || '') || (command && (command !== 'add' || !by))) {
  throw new Error('usage: node tools/flighttimes.js <build, like 1.60.1.71619> [add <name> [file]]');
}

// one CSV line to its fields (names may be quoted)
const fields = (line) => [...line.matchAll(/("(?:[^"]|"")*"|[^,]*)(?:,|$)/g)].map((m) => m[1].replace(/^"|"$/g, '').replace(/""/g, '"'));

// the columns read below: a page that isn't the table, or a table that changed, stops here
const COLUMNS = {
  TaxiNodes: ['ID', 'Name_lang', 'Flags', 'Pos_0', 'Pos_1'],
  TaxiPath: ['ID', 'FromTaxiNode', 'ToTaxiNode'],
  TaxiPathNode: ['PathID', 'NodeIndex', 'ContinentID', 'Loc_0', 'Loc_1', 'Loc_2'],
};

async function table(name) {
  const response = await fetch(`https://wago.tools/db2/${name}/csv?build=${build}`);
  if (!response.ok) throw new Error(`${name} for ${build}: HTTP ${response.status}`);
  const [head, ...rows] = (await response.text()).replace(/^\uFEFF/, '').trim().split(/\r?\n/);
  const names = fields(head);
  for (const column of COLUMNS[name]) if (!names.includes(column)) throw new Error(`${name} for ${build}: no ${column} column`);
  if (!rows.length) throw new Error(`${name} for ${build}: empty`);
  return rows.map((row) => {
    const values = fields(row);
    return Object.fromEntries(names.map((key, i) => [key, key === 'Name_lang' ? values[i] : Number(values[i])]));
  });
}

const flat = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]);
const straight = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]);
const length = (points) => points.slice(1).reduce((sum, p, i) => sum + straight(points[i], p), 0);
const median = (list) => { const s = [...list].sort((a, b) => a - b), m = s.length >> 1; return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2; };
const round = (n) => Math.round(n * 10) / 10;
const clock = (n) => `${Math.floor(Math.round(n) / 60)}:${String(Math.round(n) % 60).padStart(2, '0')}`;
const stops = (route) => route.split('>').map(Number);
const ends = (route) => { const s = stops(route); return `${s[0]}>${s[s.length - 1]}`; };
const byStops = (a, b) => { const x = stops(a), y = stops(b); for (let i = 0; i < x.length && i < y.length; i++) if (x[i] !== y[i]) return x[i] - y[i]; return x.length - y.length; };

// What cutting the corner between two paths saves, in yards: leave the way in where it first comes within 40 yards
// of the way out, then drop the points either side that would make a turn back on itself. An estimate that fits
// the timed flights, not the game's own rule.
function corner(into, out, hub) {
  const near = (p) => flat(p, hub) <= 500;
  const turn = (a, b, c) => {
    const u = [b[0] - a[0], b[1] - a[1]], v = [c[0] - b[0], c[1] - b[1]], size = Math.hypot(...u) * Math.hypot(...v);
    return size ? (u[0] * v[0] + u[1] * v[1]) / size : 1;
  };
  let i = into.length - 1, j = flat(out[0], into[i]) < 15 ? 1 : 0;
  search: for (let a = 0; a < into.length; a++) {
    if (!near(into[a])) continue;
    for (let b = out.length - 1; b >= 0; b--) if (near(out[b]) && flat(into[a], out[b]) <= 40) { i = a; j = b; break search; }
  }
  for (;;) {
    const back = i > 0 && near(into[i]) ? turn(into[i - 1], into[i], out[j]) : 1;
    const ahead = j < out.length - 1 && near(out[j]) ? turn(into[i], out[j], out[j + 1]) : 1;
    if (Math.min(back, ahead) >= 0) break;
    if (back <= ahead) i--; else j++;
  }
  return length(into.slice(i)) + length(out.slice(0, j + 1)) - straight(into[i], out[j]);
}

function readReports() {
  const [head, ...rows] = fs.readFileSync(REPORTS, 'utf8').trim().split(/\r?\n/);
  if (head !== HEAD) throw new Error(`reports.csv: the first line must be ${HEAD}`);
  return rows.map((row) => {
    const [route, seconds, from, name, seen] = fields(row);
    return { route, seconds: Number(seconds), build: from, by: name, seen: seen === 'yes' };
  });
}

// what /fui flights shows: "8>6>74=153@1.60.1.71619", one flight a line (or split by ";")
function parseExport(text, name) {
  if (!/^[\w .#-]{1,40}$/.test(name) || !name.trim()) throw new Error(`"${name}": a name of letters, digits, spaces and . _ # -`);
  const found = [];
  for (const line of text.split(/[\n;]/).map((l) => l.replace(/^.*flights:/i, '').trim()).filter((l) => l && !l.startsWith('http'))) {
    const m = line.match(/^(\d+(?:>\d+)+)=(\d+)@(\d+\.\d+\.\d+\.\d+)$/);
    if (!m) throw new Error(`not a flight: "${line}"`);
    found.push({ route: m[1], seconds: Number(m[2]), build: m[3], by: name.trim(), seen: true });
  }
  if (!found.length) throw new Error('no flights in the text');
  return found;
}

(async () => {
  const [nodeRows, pathRows, pointRows] = await Promise.all(Object.keys(COLUMNS).map(table));
  const inflight = JSON.parse(fs.readFileSync(path.join(__dirname, 'flights/inflight.json'), 'utf8'));
  const warnings = [];

  const nodes = new Map();
  for (const n of nodeRows) {
    if ((n.Flags & 3) && !LEFT_OUT.includes(n.ID) && !n.Name_lang.startsWith('zz')) {
      nodes.set(n.ID, { name: n.Name_lang, flags: n.Flags & 3, at: [n.Pos_0, n.Pos_1] });
    }
  }

  // every direct flight between two points of one faction
  const pointsOf = new Map();
  for (const p of pointRows.sort((a, b) => a.PathID - b.PathID || a.NodeIndex - b.NodeIndex)) {
    pointsOf.set(p.PathID, [...(pointsOf.get(p.PathID) || []), p]);
  }
  const legs = new Map();
  for (const { ID, FromTaxiNode: from, ToTaxiNode: to } of pathRows) {
    const a = nodes.get(from), b = nodes.get(to), points = pointsOf.get(ID) || [];
    if (!a || !b || !(a.flags & b.flags) || from === to || points.length < 2) continue;
    if (new Set(points.map((p) => p.ContinentID)).size > 1) throw new Error(`path ${ID} crosses continents`);
    const line = points.map((p) => [p.Loc_0, p.Loc_1, p.Loc_2]);
    const speed = FAST.nodes.includes(from) || FAST.nodes.includes(to) ? FAST.speed : SPEED;
    const leg = { from, to, flags: a.flags & b.flags, line, yards: length(line), calculated: length(line) / speed, speed };
    const same = legs.get(`${from}>${to}`);
    if (same && Math.abs(same.yards - leg.yards) > 1) throw new Error(`two different paths for ${from}>${to}`);
    if (!Number.isFinite(leg.yards) || leg.yards <= 0) throw new Error(`path ${ID}: no length`);
    legs.set(`${from}>${to}`, leg);
  }
  if (!legs.size) throw new Error(`no flights for ${build}: the old files stay`);

  // the reports, with the ones being added
  let reports = readReports();
  const added = command ? parseExport(fs.readFileSync(file || 0, 'utf8'), by) : [];
  for (const r of added) reports = [...reports.filter((o) => !(o.seen && o.route === r.route && o.build === r.build && o.by === r.by)), r];
  for (const r of reports) {
    const route = stops(r.route);
    for (const id of route) if (!nodes.has(id)) throw new Error(`report ${r.route}: no flight point ${id}`);
    if (!route.reduce((flags, id) => flags & nodes.get(id).flags, 3)) throw new Error(`report ${r.route}: no faction can fly it`);
    if (r.seen) route.slice(1).forEach((id, i) => { if (!legs.has(`${route[i]}>${id}`)) throw new Error(`report ${r.route}: no flight ${route[i]}>${id}`); });
    if (!Number.isInteger(r.seconds) || r.seconds < 10 || r.seconds > 3600) throw new Error(`report ${r.route}: ${r.seconds} seconds`);
    if (r.build && !BUILD.test(r.build)) throw new Error(`report ${r.route}: build ${r.build}`);
  }
  // timings whose stops are known, by route. The rest only tell how long a flight took from end to end.
  const seen = new Map(), assumed = new Map();
  for (const r of reports) {
    const into = r.seen ? seen : assumed, key = r.seen ? r.route : ends(r.route);
    into.set(key, [...(into.get(key) || []), r.seconds]);
  }

  // a direct flight keeps its calculated time unless people timed another
  for (const [key, leg] of legs) {
    const timed = seen.get(key);
    leg.seconds = round(leg.calculated);
    if (timed && Math.abs(median(timed) - leg.calculated) > 2) {
      warnings.push(`${key}: timed ${median(timed)}, calculated ${leg.seconds}: the timed one is used`);
      leg.seconds = median(timed);
    }
  }
  const summed = (route) => route.slice(1).reduce((sum, id, i) => sum + legs.get(`${route[i]}>${id}`).seconds, 0);
  const joints = (route) => route.slice(2).map((id, i) => `${route[i]}>${route[i + 1]}>${id}`);

  // the likely route of a flight whose stops nobody noted: the direct flight, else the shortest way
  const ways = new Map();
  function likely(from, to, flags) {
    if (legs.has(`${from}>${to}`)) return [from, to];
    const id = `${flags}:${from}`;
    if (!ways.has(id)) {
      const best = new Map([[from, { yards: 0, route: [from] }]]), open = new Set([from]);
      while (open.size) {
        const at = [...open].reduce((a, b) => (best.get(b).yards < best.get(a).yards ? b : a));
        open.delete(at);
        for (const leg of legs.values()) {
          if (leg.from !== at || !(leg.flags & flags)) continue;
          const yards = best.get(at).yards + leg.yards;
          if (!best.has(leg.to) || yards < best.get(leg.to).yards) {
            best.set(leg.to, { yards, route: [...best.get(at).route, leg.to] });
            open.add(leg.to);
          }
        }
      }
      ways.set(id, best);
    }
    const way = ways.get(id).get(to);
    return way && way.route;
  }

  // the seconds saved at a stop, from flights with that one stop. Under 2 seconds there is no saving, and it is
  // kept as 0: known to be none. A flight slower than its legs took another way.
  const cuts = new Map();
  const measure = (route, seconds) => {
    const saved = summed(route) - seconds;
    if (saved < -NEAR) return false;
    cuts.set(route.join('>'), saved < 2 ? 0 : round(saved));
    return true;
  };
  for (const [faction, flags] of Object.entries(FACTIONS)) {
    const doubtful = new Set(inflight.doubtful[faction]);
    for (const [key, seconds] of Object.entries(inflight.times[faction])) {
      const [from, to] = stops(key);
      if (!nodes.has(from) || !nodes.has(to) || doubtful.has(key)) continue;
      const route = likely(from, to, flags);
      if (!route || route.length !== 3 || route.some((id) => FAST.nodes.includes(id))) continue;
      // (a leg InFlight itself times differently would pass for a saving)
      const unsure = route.slice(1).some((id, i) => {
        const own = inflight.times[faction][`${route[i]}>${id}`];
        return own !== undefined && Math.abs(own - legs.get(`${route[i]}>${id}`).seconds) > NEAR;
      });
      if (!unsure) measure(route, seconds);
    }
  }
  // people's own timings in Forever come last, over InFlight's
  for (const [key, timed] of seen) {
    const route = stops(key);
    if (route.length === 3 && !measure(route, median(timed))) warnings.push(`${key}: timed ${median(timed)}, slower than its legs (${round(summed(route))})`);
  }
  const guesses = new Map();
  for (const a of legs.values()) {
    if (!CUT_STOPS.includes(a.to) || a.speed !== SPEED) continue;
    for (const b of legs.values()) {
      const key = `${a.from}>${a.to}>${b.to}`;
      if (b.from !== a.to || b.to === a.from || b.speed !== SPEED || !(a.flags & b.flags & nodes.get(a.from).flags & nodes.get(b.to).flags)) continue;
      if (cuts.has(key) || legs.has(`${a.from}>${b.to}`)) continue;
      const saved = round(corner(a.line, b.line, nodes.get(a.to).at) / SPEED);
      if (saved >= 1) guesses.set(key, saved);
    }
  }
  // what the addon shows (Modules/FlightTimes.lua, FT.Estimate)
  const estimate = (route) => {
    let seconds = summed(route), guess = false;
    for (const joint of joints(route)) {
      if (cuts.has(joint)) seconds -= cuts.get(joint);
      else { guess = true; seconds -= guesses.get(joint) || 0; }
    }
    return { seconds, guess };
  };

  // ------------------------------------------------------------------ the addon's data
  const lua = [
    'local _, ns = ...',
    '',
    `-- Generated by tools/flighttimes.js from the game's tables, build ${build}, and timed flights; do not edit by hand.`,
    '-- The savings at stops come partly from InFlight (MIT License, LICENSES/InFlight.txt).',
    'local FT = ns.FlightTimes',
    '-- [flight point ID] = { [flight point ID] = seconds of the direct flight }',
    'FT.LEGS = {',
  ];
  const froms = new Map();
  for (const leg of [...legs.values()].sort((a, b) => a.from - b.from || a.to - b.to)) froms.set(leg.from, [...(froms.get(leg.from) || []), leg]);
  for (const [from, list] of froms) lua.push(`    [${from}] = { ${list.map((l) => `[${l.to}] = ${l.seconds}`).join(', ')} },   -- ${nodes.get(from).name}`);
  lua.push('}');
  const luaMap = (name, note, map) => {
    lua.push(note, `FT.${name} = {`);
    const vias = new Map();
    for (const key of [...map.keys()].sort(byStops)) vias.set(stops(key)[1], [...(vias.get(stops(key)[1]) || []), key]);
    for (const [via, keys] of [...vias].sort((a, b) => a[0] - b[0])) {
      lua.push(`    -- ${nodes.get(via).name}`);
      for (let i = 0; i < keys.length; i += 6) lua.push(`    ${keys.slice(i, i + 6).map((k) => `["${k}"] = ${map.get(k)}`).join(', ')},`);
    }
    lua.push('}');
  };
  luaMap('CUTS', '-- ["from>stop>to"] = seconds saved by cutting the corner at the stop, from timed flights (0: known to be none)', cuts);
  luaMap('EST_CUTS', "-- the same, estimated from the paths' shape", guesses);

  // ------------------------------------------------------------------ the table
  const place = (id) => nodes.get(id).name.split(',')[0];
  const names = [...new Set(reports.map((r) => r.by).filter(Boolean))].sort((a, b) => a.localeCompare(b));
  const counts = {}, wanted = {}, body = [];
  for (const [faction, flags] of Object.entries(FACTIONS)) {
    const doubtful = new Set(inflight.doubtful[faction]);
    const count = counts[faction] = { Confirmed: 0, 'Matches InFlight': 0, Disputed: 0, Calculated: 0, Estimated: 0 };
    const want = wanted[faction] = [];
    const ids = [...nodes.keys()].filter((id) => nodes.get(id).flags & flags).sort((a, b) => nodes.get(a).name.localeCompare(nodes.get(b).name));
    body.push('', `## ${faction}`);
    for (const from of ids) {
      const rows = [];
      for (const to of ids) {
        const way = from !== to && likely(from, to, flags);
        if (!way) continue;
        const pair = `${from}>${to}`, base = way.join('>');
        // the likely route, then any other route people timed
        const routes = [base, ...[...seen.keys()].filter((k) => k !== base && ends(k) === pair)];
        for (const key of routes) {
          const route = stops(key), { seconds, guess } = estimate(route), timed = seen.get(key);
          const other = key === base && !doubtful.has(pair) ? inflight.times[faction][pair] : undefined;
          const took = key === base && assumed.has(pair) && !routes.some((k) => seen.has(k)) ? median(assumed.get(pair)) : undefined;
          const fits = took !== undefined && Math.abs(took - seconds) <= NEAR;
          let status, game = '';
          if (timed) {
            status = 'Confirmed';
            game = `${clock(median(timed))} (${timed.length} ${timed.length === 1 ? 'report' : 'reports'})`;
          } else if (fits) {
            status = 'Confirmed';
            game = `${clock(took)} (${route.length === 2 ? 'stops not noted' : 'route assumed'})`;
          } else {
            if (other !== undefined) status = Math.abs(other - seconds) <= NEAR ? 'Matches InFlight' : 'Disputed';
            else status = guess ? 'Estimated' : 'Calculated';
            game = [status === 'Disputed' && `InFlight: ${clock(other)}`, took !== undefined && `${clock(took)} (route unknown)`].filter(Boolean).join(', ');
          }
          count[status]++;
          const between = route.slice(1, -1).map(place).join(', '), via = between || 'Direct';
          if (status === 'Disputed' || status === 'Estimated' || (took !== undefined && !fits)) want.push({ status, stops: route.length, text: `${place(from)} to ${place(to)}, ${between ? `via ${between}` : 'direct'}` });
          rows.push(`| ${place(to)} | ${via} | ${guess ? '~' : ''}${clock(seconds)} | ${status} | ${game} |`);
        }
      }
      if (rows.length) body.push('', `### ${place(from)} (${faction})`, '', '| To | Via | Built in | Status | In game |', '| --- | --- | ---: | --- | --- |', ...rows);
    }
    want.sort((a, b) => a.stops - b.stops || a.status.localeCompare(b.status));
  }
  const kinds = Object.keys(counts.Alliance);
  const md = [
    '# Flight times',
    '',
    `Every flight in WoW: Forever that FlareUI's **Flight Timer** knows, for build ${build}: how long it takes, and whether someone has timed it in the game yet.`,
    '',
    '<!-- Generated by tools/flighttimes.js; do not edit by hand. -->',
    '',
    '## Send us your times',
    '',
    'Most of these times are worked out, not flown. You can help confirm them:',
    '',
    '1. Switch on **Resource Bars > Flight Timer** and fly. FlareUI times each flight from take-off to landing and notes its stops.',
    '2. Type `/fui flights`. A window opens with the flights you timed. Copy all of it.',
    `3. Paste it into a [flight times report](${ISSUE}).`,
    '',
    'The text holds flight point numbers, seconds and the game build. It has no character, realm or account names. Flights with the Frequent Flier perk are left out by themselves, because it makes them faster, and so are flights you ended early.',
    '',
    '## What the status means',
    '',
    '| Status | Meaning |',
    '| --- | --- |',
    '| Confirmed | Someone timed this flight in WoW: Forever. **In game** shows that time. |',
    '| Matches InFlight | Not timed for FlareUI yet, but within 3 seconds of the time players of the InFlight addon recorded, some of them in Classic Era. |',
    '| Disputed | InFlight has a time more than 3 seconds away. It may have gone another way. |',
    "| Calculated | Worked out from the length of the game's flight paths and known shortcuts. |",
    '| Estimated | Has a stop where nobody timed whether the flight cuts the corner. FlareUI shows it with a ~. |',
    '',
    `| | ${kinds.join(' | ')} | Total |`,
    `| --- |${' ---: |'.repeat(kinds.length + 1)}`,
    ...Object.entries(counts).map(([f, c]) => `| ${f} | ${kinds.map((k) => c[k]).join(' | ')} | ${kinds.reduce((n, k) => n + c[k], 0)} |`),
    '',
    '- **Built in** is what FlareUI shows for the route under **Via**. The game picks the route from the flight points your character knows, so yours can differ. FlareUI reads the real one from the flight map.',
    '- **Route assumed**, **stops not noted**: timed before FlareUI noted the stops. The time from end to end is confirmed, the way it went is not. **Route unknown**: its time does not fit the way listed, so it may have gone another one. The flight listed is not confirmed by it.',
    '- Both factions use a few of the same points, in Mount Hyjal for one. A flight between two of those is one path, so a report from either faction confirms it for both. The first two on the Horde side, between Tainted Foothills and Summit of Eternity, were timed on Alliance.',
    "- Not listed: druid flights from Nighthaven, Alterac Valley and the Eastern Plaguelands towers.",
    '',
    '## Flights we would like timed most',
    '',
    ...Object.entries(wanted).flatMap(([f, list]) => [`**${f}**`, '', ...(list.length ? list.slice(0, 10).map((w) => `- ${w.text} (${w.status.toLowerCase()})`) : ['- None']), '']),
    '## Where the times come from',
    '',
    `- Timed in game by: ${names.join(', ') || 'nobody yet'}. Every report is in [reports.csv](../tools/flights/reports.csv).`,
    `- The game's TaxiNodes, TaxiPath and TaxiPathNode tables, read through [wago.tools](https://wago.tools/db2/TaxiPathNode?build=${build}).`,
    '- [InFlight](https://github.com/LudiusMaximus/InFlight) by TotalPackage, Deranjata and LudiusMaximus, MIT License ([copy](../LICENSES/InFlight.txt)).',
    '- [tools/flighttimes.js](../tools/flighttimes.js) puts them together.',
    ...body,
  ];

  if (added.length) {
    const quote = (s) => (/[",]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s);
    reports.sort((a, b) => byStops(a.route, b.route) || a.by.localeCompare(b.by) || a.build.localeCompare(b.build));
    fs.writeFileSync(REPORTS, `${[HEAD, ...reports.map((r) => [r.route, r.seconds, r.build, quote(r.by), r.seen ? 'yes' : 'no'].join(','))].join('\n')}\n`);
  }
  fs.writeFileSync(path.join(ROOT, 'Modules/FlightTimesData.lua'), `${lua.join('\n')}\n`);
  fs.writeFileSync(path.join(ROOT, 'docs/flight-times.md'), `${md.join('\n')}\n`);
  for (const w of warnings) console.log(`check: ${w}`);
  console.log(`${nodes.size} flight points, ${legs.size} direct flights, ${cuts.size} timed stops, ${guesses.size} estimated, ${reports.length} reports${added.length ? `, ${added.length} new` : ''}`);
  console.log(counts);
})().catch((error) => { console.error(error.message); process.exit(1); });
