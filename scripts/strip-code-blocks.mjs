#!/usr/bin/env node
/**
 * Replaces fenced markdown code blocks inside all string values of a JSON file.
 *
 * Usage:
 *   node strip-code-blocks.mjs <input.json> [output.json] [--dry]
 *
 *   output defaults to <input>.stripped.json next to the input file
 *   --dry  prints stats only, writes nothing
 */
import { readFileSync, writeFileSync } from 'node:fs';
import { basename, dirname, extname, join } from 'node:path';

// ─── CONFIG ──────────────────────────────────────────────────────────────────
const CONFIG = {
  replacement: '{REPLACED_TO_SAVE_TOKENS}',

  // Languages that are kept untouched (compared lowercase)
  exempt: new Set(['text', 'txt', 'plaintext']),

  // Blocks without a language tag (``` alone): 'replace' | 'keep'
  untagged: 'replace',

  // true  -> ```ts\n{REPLACED_TO_SAVE_TOKENS}\n```  (model still knows WHAT was there)
  // false -> {REPLACED_TO_SAVE_TOKENS}
  keepFence: true,

  // Keep the first N lines of each block (often a "// path/to/file.ts" comment)
  keepFirstLines: 0,

  // Blocks with fewer content characters than this are kept (0 = replace all)
  minContentChars: 0,

  // Indentation of the output JSON
  jsonIndent: 2,
};

// ─── REGEX ───────────────────────────────────────────────────────────────────
// ^([ \t]*)       indent of opening fence (fences inside lists may be indented)
// (`{3,})         the fence itself, 3+ backticks (captured for backreference)
// ([^\n`]*)\n     info string, e.g. "ts" or "ts title=foo"
// ([\s\S]*?)      content, lazy
// ^[ \t]*\2[ \t]*\r?$   closing fence with the SAME backtick count on its own line
//
// The \2 backreference means ````md blocks containing ```ts blocks are handled
// correctly: the outer block only closes on a 4-backtick line.
const FENCE_RE = /^([ \t]*)(`{3,})([^\n`]*)\n([\s\S]*?)^[ \t]*\2[ \t]*\r?$/gm;
const FENCE_LINE_RE = /^[ \t]*`{3,}/gm;

// ─── CORE ────────────────────────────────────────────────────────────────────
function bump(map, key) {
  map[key] = (map[key] ?? 0) + 1;
}

function processString(str, stats) {
  if (!str.includes('```')) return str;

  const result = str.replace(FENCE_RE, (match, indent, fence, info, content) => {
    const cleanInfo = info.trimEnd();
    const lang = cleanInfo.trim().split(/\s+/)[0].toLowerCase();
    const key = lang || '(untagged)';

    const keep =
      (lang ? CONFIG.exempt.has(lang) : CONFIG.untagged === 'keep') ||
      content.length < CONFIG.minContentChars;

    if (keep) {
      bump(stats.kept, key);
      stats.expectedFenceLines += 2;
      return match;
    }

    const head =
      CONFIG.keepFirstLines > 0
        ? content.split('\n').slice(0, CONFIG.keepFirstLines).join('\n') + '\n'
        : '';

    const replacement = CONFIG.keepFence
      ? `${indent}${fence}${cleanInfo}\n${head}${indent}${CONFIG.replacement}\n${indent}${fence}`
      : `${head}${CONFIG.replacement}`;

    if (CONFIG.keepFence) stats.expectedFenceLines += 2;
    bump(stats.replaced, key);
    stats.charsSaved += match.length - replacement.length;
    return replacement;
  });

  stats.fenceLinesLeft += (result.match(FENCE_LINE_RE) ?? []).length;
  return result;
}

function walk(value, stats) {
  if (typeof value === 'string') return processString(value, stats);
  if (Array.isArray(value)) return value.map((v) => walk(v, stats));
  if (value && typeof value === 'object') {
    return Object.fromEntries(
      Object.entries(value).map(([k, v]) => [k, walk(v, stats)]),
    );
  }
  return value;
}

// ─── CLI ─────────────────────────────────────────────────────────────────────
const args = process.argv.slice(2);
const dry = args.includes('--dry');
const [input, outputArg] = args.filter((a) => !a.startsWith('--'));

if (!input) {
  console.error('Usage: node strip-code-blocks.mjs <input.json> [output.json] [--dry]');
  process.exit(1);
}

const output =
  outputArg ?? join(dirname(input), `${basename(input, extname(input))}.stripped.json`);

const raw = readFileSync(input, 'utf8');
let data;
try {
  data = JSON.parse(raw);
} catch (err) {
  console.error(`❌ Could not parse ${input} as JSON: ${err.message}`);
  process.exit(1);
}

const stats = {
  replaced: {},
  kept: {},
  charsSaved: 0,
  fenceLinesLeft: 0,
  expectedFenceLines: 0,
};

const result = walk(data, stats);
const out = JSON.stringify(result, null, CONFIG.jsonIndent);

// ─── REPORT ──────────────────────────────────────────────────────────────────
const sum = (m) => Object.values(m).reduce((a, b) => a + b, 0);
const fmt = (m) =>
  Object.entries(m)
    .sort((a, b) => b[1] - a[1])
    .map(([k, v]) => `    ${k.padEnd(14)} ${v}`)
    .join('\n') || '    –';

console.log(`\nReplaced blocks: ${sum(stats.replaced)}\n${fmt(stats.replaced)}`);
console.log(`\nKept blocks: ${sum(stats.kept)}\n${fmt(stats.kept)}`);
console.log(
  `\nFile size: ${raw.length.toLocaleString()} → ${out.length.toLocaleString()} chars` +
    `  (~${Math.round(stats.charsSaved / 4).toLocaleString()} tokens saved, rough chars/4 estimate)`,
);

const orphanFences = stats.fenceLinesLeft - stats.expectedFenceLines;
if (orphanFences > 0) {
  console.warn(
    `\n⚠️  ${orphanFences} fence line(s) left unmatched – likely an unclosed/truncated block ` +
      `(e.g. an answer that got cut off). Search the output for \`\`\` to check.`,
  );
}

if (dry) {
  console.log('\n(dry run – nothing written)');
} else {
  writeFileSync(output, out, 'utf8');
  console.log(`\n✅ Written to ${output}`);
}
