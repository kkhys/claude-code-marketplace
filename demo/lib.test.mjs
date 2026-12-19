import assert from 'node:assert/strict';
import { test } from 'node:test';
import { countLabel, slugify } from './lib.mjs';

test('countLabel shows the number of open items', () => {
  assert.equal(countLabel(0), '未完了 0 件');
  assert.equal(countLabel(3), '未完了 3 件');
});

test('slugify turns a title into a URL slug', () => {
  assert.equal(slugify('Hello, World!'), 'hello-world');
  assert.equal(slugify('  Two  Words  '), 'two-words');
});
