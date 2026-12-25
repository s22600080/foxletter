import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'

const shell = readFileSync(new URL('../web/loading.html', import.meta.url), 'utf8')

test('web loader uses Korean title, custom icon, and required manus marker', () => {
  assert.match(shell, /manus-game-loading-screen/)
  assert.match(shell, /여우와 잊힌 글자/)
  assert.match(shell, /data:image\/png;base64,/)
  assert.match(shell, /#loading\[hidden\]/)
})

test('Korean localization catalog parses cleanly', () => {
  const ko = JSON.parse(readFileSync(new URL('../localization/ko.json', import.meta.url), 'utf8'))
  assert.equal(ko['title.name'], '여우와 잊힌 글자')
  assert.equal(ko['ending.sister_line'], '“찾았다, 언니.”')
})
