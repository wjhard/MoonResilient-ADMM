// Package local output for environments where opening a module over file:// fails.
import { readFileSync, writeFileSync } from 'node:fs'
import assert from 'node:assert/strict'
const read = (path) => readFileSync(new URL('./dist/' + path, import.meta.url), 'utf8')
const page = read('index.html')
const script = page.match(/<script [^>]*src="(\.\/assets\/[\w.-]+\.js)"><\/script>/)
const style = page.match(/<link rel="stylesheet" [^>]*href="(\.\/assets\/[\w.-]+\.css)">/)
assert(script && style, 'Expected a single Vite module and stylesheet')
const license =
  readFileSync(new URL('../LICENSE', import.meta.url), 'utf8') + '\n\n' + read('THIRD_PARTY_NOTICES.txt')
const html = page
  .replace(
    script[0],
    () => '<script type="module">' + read(script[1]).replace(/<\/script/gi, '<\\/script') + '</script>',
  )
  .replace(style[0], () => '<style>' + read(style[1]) + '</style>')
  .replace(
    '</body>',
    () =>
      '<script id="licenses" type="text/plain">' +
      license.replace(/<\/script/gi, '<\\/script') +
      '</script></body>',
  )
assert(!html.includes('./assets/'), 'Found an external asset in the offline build')
writeFileSync(new URL('./dist/MoonResilient-ADMM.html', import.meta.url), html)
