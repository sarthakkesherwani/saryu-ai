import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const source = readFileSync(new URL('../vendor/rust-glass/material.rs', import.meta.url), 'utf8');
const names = ['refraction', 'depth', 'outer_refraction', 'outer_depth', 'dispersion', 'rim', 'rim_width', 'rim_base', 'dark_edge', 'inner_glow', 'inner_shadow'];
function preset(name) {
  const block = source.match(new RegExp('pub const ' + name + ': Material = Material \\{([\\s\\S]*?)\\n    \\};'))?.[1];
  if (!block) throw new Error('Rust Glass material not found: ' + name);
  return Object.fromEntries(names.map((key) => {
    const value = block.match(new RegExp('\\b' + key + ':\\s*([\\d.]+)'))?.[1];
    return [key, value === undefined ? undefined : Number(value)];
  }));
}
const regular = preset('REGULAR');
const clear = { ...regular };
const clearSource = source.match(/pub const CLEAR: Material = Material \{([\s\S]*?)\n    \};/)?.[1];
if (!clearSource) throw new Error('Rust Glass clear material not found');
for (const key of names) {
  const value = clearSource.match(new RegExp('\\b' + key + ':\\s*([\\d.]+)'))?.[1];
  if (value !== undefined) clear[key] = Number(value);
}
writeFileSync(fileURLToPath(new URL('../src/rustGlassMaterial.ts', import.meta.url)),
  '// Generated from vendor/rust-glass/material.rs. Run node scripts/sync-rust-glass.mjs.\n' +
  'export const regularGlass = ' + JSON.stringify(regular, null, 2) + ' as const;\n' +
  'export const clearGlass = ' + JSON.stringify(clear, null, 2) + ' as const;\n');
