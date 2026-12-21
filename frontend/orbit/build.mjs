import { build } from 'esbuild';

await build({
  entryPoints: ['render.jsx'],
  outfile: '../../Resources/web/lib/orbit-strands.js',
  bundle: true,
  minify: true,
  jsx: 'automatic',
  platform: 'browser',
  target: ['safari16.4', 'chrome110'],
  define: { 'process.env.NODE_ENV': '"production"' },
  legalComments: 'eof',
});
