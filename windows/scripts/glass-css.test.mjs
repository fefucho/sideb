import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
import {readdir,readFile} from 'node:fs/promises';
import {test} from 'node:test';

const require=createRequire(import.meta.url);
const {transform}=createRequire(require.resolve('vite'))('lightningcss');
const root=new URL('../src/',import.meta.url);
const files=(await readdir(root,{recursive:true})).filter(file=>/\.(svelte|css)$/.test(file));

// The release build keeps a single one of the two declarations, and Edge only understands the standard one (GEN-01).
test('no source writes the prefixed blur, which the minifier would keep instead of the real one',async()=>{
 const prefixed=[];
 for(const file of files)if((await readFile(new URL(file.replaceAll('\\','/'),root),'utf8')).includes('-webkit-backdrop-filter'))prefixed.push(file);
 assert.deepEqual(prefixed,[]);
});

test('the blur survives minification',()=>{
 const css='@supports (backdrop-filter: blur(1px)) { .glass { backdrop-filter: blur(24px) saturate(1.4); } }';
 const code=transform({filename:'glass.css',code:Buffer.from(css),minify:true}).code.toString();
 assert.match(code,/[{;]backdrop-filter:blur\(24px\)saturate\(1\.4\)/);
});
