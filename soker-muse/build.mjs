import { readFile, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';

const read = (file) => readFile(new URL(file, import.meta.url), 'utf8');
const [shell, avatar, styles, motion, bundle] = await Promise.all([
  read('src/shell.html'),
  read('src/avatar.html'),
  read('src/styles.css'),
  read('src/motion.css'),
  build({
    absWorkingDir: fileURLToPath(new URL('.', import.meta.url)),
    entryPoints: ['src/app.ts'],
    bundle: true,
    format: 'iife',
    platform: 'browser',
    target: ['es2022'],
    write: false
  })
]);

const output = shell
  .replace('<!-- avatar -->', () => avatar)
  .replace('/* inline styles */', () => styles + '\n' + motion)
  .replace('/* inline app */', () => bundle.outputFiles[0].text.replace(/<\/script/gi, '<\\/script'));

await writeFile(new URL('index.html', import.meta.url), output);
