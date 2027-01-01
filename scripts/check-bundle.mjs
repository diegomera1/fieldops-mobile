import { build } from 'esbuild'

await build({
  entryPoints: ['worker/index.ts'],
  format: 'esm',
  bundle: true,
  platform: 'browser',
  target: 'es2023',
  outfile: '.local/compiled/index.mjs',
  external: ['cloudflare:*'],
  logLevel: 'info',
})
