import assert from 'node:assert/strict';
import { test } from 'node:test';
import { countLabel, slugify, titleError } from './lib.mjs';

test('countLabel shows the number of items', () => {
  assert.equal(countLabel(0), '0 件');
  assert.equal(countLabel(3), '3 件');
});

test('titleError asks for a title only when it is blank', () => {
  assert.equal(titleError('   '), 'やることを入力してください');
  assert.equal(titleError('\u3000'), 'やることを入力してください');
  assert.equal(titleError(' 牛乳 '), '');
});

test('slugify turns a title into a URL slug', () => {
  assert.equal(slugify('Hello, World!'), 'hello-world');
  assert.equal(slugify('  Two  Words  '), 'two-words');
});
