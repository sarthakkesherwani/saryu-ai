import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const source = readFileSync(new URL('../vendor/rust-glass/material.rs', import.meta.url), 'utf8');
const regular = source.match(/pub const REGULAR: Material = Material \{([\s\S]*?)\n    \};/)?.[1];
if (!regular) throw new Error('Rust Glass regular material was not found');
const names = ['refraction', 'depth', 'outer_refraction', 'outer_depth', 'dispersion', 'rim', 'rim_width', 'rim_base', 'dark_edge', 'inner_glow', 'inner_shadow'];
const values = Object.fromEntries(names.map((name) => {
  const value = regular.match(new RegExp('\\b' + name + ':\\s*([\\d.]+)'))?.[1];
  if (!value) throw new Error('Missing material property ' + name);
  return [name, Number(value)];
}));
writeFileSync(fileURLToPath(new URL('../src/rustGlassMaterial.ts', import.meta.url)),
  '// Generated from vendor/rust-glass/material.rs. Run node scripts/sync-rust-glass.mjs.\nexport const regularGlass = ' + JSON.stringify(values, null, 2) + ' as const;\n');
