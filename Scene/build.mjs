import { build } from 'esbuild';
import { readFile, writeFile } from 'node:fs/promises';
const built = await build({
  entryPoints: ['wallpaper.js'],
  bundle: true,
  write: false,
  target: 'safari16',
  minify: true,
});
const license = await readFile('../Resources/THREE-LICENSE.txt', 'utf8');
const script = built.outputFiles[0].text.replaceAll('</script', '<\\/script');
await writeFile(
  '../Resources/Scene.html',
  `<!doctype html><html><head><meta charset="utf-8">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data:">
<style>html,body,canvas{width:100%;height:100%;margin:0;background:#010619;display:block;overflow:hidden;cursor:default}</style></head>
<body><canvas></canvas><script>/* Three.js\n${license} */\n${script}</script></body></html>`,
);
