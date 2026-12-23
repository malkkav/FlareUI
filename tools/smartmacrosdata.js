// Rebuilds Modules/SmartMacrosData.lua: what the use spells of food, water, potions, healthstones, mana gems and
// bandages restore, from the game's own tables. Run when a patch adds or changes one, with the client's build:
//   node tools/smartmacrosdata.js 1.60.1.71619
const fs = require('fs');
const path = require('path');

const build = process.argv[2];
if (!/^\d+\.\d+\.\d+\.\d+$/.test(build || '')) throw new Error('usage: node tools/smartmacrosdata.js <build, like 1.60.1.71619>');
const out = process.argv[3] || path.join(__dirname, '../Modules/SmartMacrosData.lua');

const COLUMNS = {
  Item: ['ID', 'ClassID'],
  ItemSparse: ['ID', 'Display_lang', 'Flags_0', 'RequiredSkill', 'RequiredSkillRank', 'MinFactionID', 'MinReputation'],
  ItemEffect: ['ID', 'TriggerType', 'SpellCategoryID', 'SpellID'],
  ItemXItemEffect: ['ItemEffectID', 'ItemID'],
  SpellEffect: ['SpellID', 'Effect', 'EffectAura', 'EffectAuraPeriod', 'EffectBasePointsF', 'EffectRealPointsPerLevel', 'EffectMiscValue_0', 'EffectTriggerSpell'],
  Spell: ['ID', 'Description_lang'],
  SpellMisc: ['SpellID', 'DurationIndex'],
  SpellDuration: ['ID', 'Duration'],
};
const FIRST_AID = 2942;

// the whole CSV to rows (a text field may hold commas and line breaks inside its quotes)
function parse(text) {
  const rows = [[]];
  let field = '', quoted = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (quoted) {
      if (c !== '"') field += c;
      else if (text[i + 1] === '"') { field += '"'; i++; } else quoted = false;
    } else if (c === '"') quoted = true;
    else if (c === ',') { rows[rows.length - 1].push(field); field = ''; }
    else if (c === '\n') { rows[rows.length - 1].push(field); field = ''; rows.push([]); }
    else if (c !== '\r') field += c;
  }
  rows[rows.length - 1].push(field);
  return rows.filter((r) => r.length > 1);
}

async function table(name) {
  const response = await fetch(`https://wago.tools/db2/${name}/csv?build=${build}`);
  if (!response.ok) throw new Error(`${name} for ${build}: HTTP ${response.status}`);
  const [names, ...rows] = parse((await response.text()).replace(/^﻿/, ''));
  for (const column of COLUMNS[name]) if (!names.includes(column)) throw new Error(`${name} for ${build}: no ${column} column`);
  return rows.map((row) => Object.fromEntries(COLUMNS[name].map((key) => [key, key.endsWith('_lang') ? row[names.indexOf(key)] : Number(row[names.indexOf(key)])])));
}

const by = (rows, key) => {
  const map = new Map();
  for (const row of rows) map.set(row[key], [...(map.get(row[key]) || []), row]);
  return map;
};

(async () => {
  const [items, sparse, effects, links, spellEffects, spells, misc, durations] = await Promise.all(Object.keys(COLUMNS).map(table));
  const sparseOf = by(sparse, 'ID'), effectOf = by(effects, 'ID'), linksOf = by(links, 'ItemID'), effectsOf = by(spellEffects, 'SpellID');
  const textOf = by(spells, 'ID'), miscOf = by(misc, 'SpellID'), durationOf = by(durations, 'ID');
  const seconds = (spell) => (durationOf.get(miscOf.get(spell)?.[0].DurationIndex)?.[0].Duration || 0) / 1000;

  // what a food, drink or bandage spell restores over its whole time, and whether it does anything else
  function overTime(spell, found = { h: 0, hp: 0, m: 0, mp: 0, bandage: 0, extra: false }) {
    for (const e of effectsOf.get(spell) || []) {
      const points = e.EffectBasePointsF, time = seconds(spell);
      if (e.EffectAura === 84) found.h += points * time / 5;
      else if (e.EffectAura === 85 && e.EffectMiscValue_0 === 0) found.m += points * time / 5;
      else if (e.EffectAura === 20) found.hp += points * time / ((e.EffectAuraPeriod || 1000) / 1000);
      else if (e.EffectAura === 21) found.mp += points * time / ((e.EffectAuraPeriod || 1000) / 1000);
      else if (e.EffectAura === 8) found.bandage += points * time / ((e.EffectAuraPeriod || 1000) / 1000);
      else if (e.Effect === 64 && (effectsOf.get(e.EffectTriggerSpell) || []).some((t) => [84, 85, 20, 21].includes(t.EffectAura))) overTime(e.EffectTriggerSpell, found);
      else if (e.EffectAura !== 226) found.extra = true;   // (226: a script tick)
    }
    return found;
  }
  // a potion, healthstone or gem: every effect restores health or mana at once
  function atOnce(spell) {
    const list = effectsOf.get(spell) || [], found = { h: 0, hp: 0, m: 0, mp: 0 };
    for (const e of list) {
      const key = { 10: 'h', 136: 'hp', 30: 'm', 137: 'mp' }[e.Effect];
      if (!key || e.EffectRealPointsPerLevel || ((key === 'm' || key === 'mp') && e.EffectMiscValue_0 !== 0)) return null;
      found[key] += e.EffectBasePointsF;
    }
    return list.length ? found : null;
  }

  const rows = new Map(), conjured = [], reputation = [];
  for (const item of items) {
    const info = sparseOf.get(item.ID)?.[0];
    if (!info) continue;
    const isConjured = (info.Flags_0 & 2) !== 0;
    if (item.ClassID !== 0 && !isConjured) continue;
    if (/deprecated|^unused|\btest\b/i.test(info.Display_lang)) continue;
    for (const link of linksOf.get(item.ID) || []) {
      const effect = effectOf.get(link.ItemEffectID)?.[0];
      if (!effect || effect.TriggerType !== 0) continue;
      const text = textOf.get(effect.SpellID)?.[0].Description_lang || '';
      // only in one battleground, only with something worn: a macro can't count on those
      if (/usable only|only be used|requires .* equipped/i.test(text)) continue;
      let use, found;
      if (info.RequiredSkill === FIRST_AID) {
        found = overTime(effect.SpellID);
        use = found.bandage > 0 && 'bandage';
      } else if (/remain seated/i.test(text) || (effectsOf.get(effect.SpellID) || []).some((e) => e.Effect === 64 && /remain seated/i.test(textOf.get(e.EffectTriggerSpell)?.[0].Description_lang || ''))) {
        found = overTime(effect.SpellID);
        use = found.h + found.hp + found.m + found.mp > 0 && !(effectsOf.get(effect.SpellID) || []).some((e) => e.Effect === 10) && 'eat';
      } else if (effect.SpellCategoryID === 4 || effect.SpellCategoryID === 1153) {
        found = atOnce(effect.SpellID);
        use = found && (effect.SpellCategoryID === 4 ? 'potion' : 'stone');
      }
      if (!use) continue;
      const row = rows.get(effect.SpellID) || { use, found, rank: 0, names: [] };
      if (use === 'bandage') row.rank = row.rank ? Math.min(row.rank, info.RequiredSkillRank) : info.RequiredSkillRank;
      row.names.push(info.Display_lang);
      rows.set(effect.SpellID, row);
      if (isConjured) conjured.push([item.ID, info.Display_lang]);
      if (info.MinFactionID) reputation.push([item.ID, info.MinFactionID, info.MinReputation, info.Display_lang]);
    }
  }
  if (rows.size < 50) throw new Error(`only ${rows.size} spells for ${build}: the old file stays`);

  const order = ['eat', 'potion', 'stone', 'bandage'];
  const lines = [...rows].sort((a, b) => order.indexOf(a[1].use) - order.indexOf(b[1].use) || a[0] - b[0]).map(([spell, { use, found, rank, names }]) => {
    const parts = [`use = "${use}"`];
    if (use === 'bandage') parts.push(`h = ${Math.round(found.bandage)}`, `rank = ${rank}`);
    else for (const key of ['h', 'hp', 'm', 'mp']) if (found[key]) parts.push(`${key} = ${Math.round(found[key])}`);
    if (use === 'eat' && found.extra) parts.push('buff = true');
    return `    [${spell}] = { ${parts.join(', ')} },   -- ${names[0]}${names.length > 1 ? ` and ${names.length - 1} more` : ''}`;
  });
  fs.writeFileSync(out, [
    'local _, ns = ...',
    '',
    `-- Generated by tools/smartmacrosdata.js from the game's tables, build ${build}; do not edit by hand.`,
    '-- [use spell of an item] = how it is used, what it restores in all (h health, m mana; hp and mp in % of your',
    '-- full bar), rank: the First Aid it needs, buff: it does more than restore (Well Fed)',
    'ns.SmartMacrosData = {',
    '    SPELLS = {',
    ...lines.map((l) => '    ' + l),
    '    },',
    '    -- conjured items: gone at log out, so used before bought ones',
    '    CONJURED = {',
    ...conjured.sort((a, b) => a[0] - b[0]).map(([id, name]) => `        [${id}] = true,   -- ${name}`),
    '    },',
    '    -- [item] = { faction, standing } it needs (1 Hated to 8 Exalted)',
    '    REPUTATION = {',
    ...reputation.sort((a, b) => a[0] - b[0]).map(([id, faction, standing, name]) => `        [${id}] = { ${faction}, ${standing + 1} },   -- ${name}`),
    '    },',
    '}',
    '',
  ].join('\n'));
  if (process.argv[4]) for (const [s, r] of rows) console.log(s, r.use, r.names.join('; '));
  console.log('spells', rows.size, 'conjured', conjured.length, 'reputation', reputation.length);
})();
