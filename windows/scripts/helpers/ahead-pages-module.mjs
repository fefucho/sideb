import { readFileSync } from 'node:fs';
import ts from 'typescript';
const source = readFileSync(new URL('../../src/lib/detail/aheadPages.ts', import.meta.url), 'utf8');
const code = ts.transpileModule(source, { compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.ESNext } }).outputText;
export const aheadPagesUrl = `data:text/javascript;base64,${Buffer.from(code).toString('base64')}`;
/** Lets the isolated account controller harnesses load the real page arithmetic. */
export const resolveAheadPagesImport = code => code.replace(/(['"])(?:\.\.?\/)+detail\/aheadPages\1/g, JSON.stringify(aheadPagesUrl));
