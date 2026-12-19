import assert from 'node:assert/strict';
import { test } from 'node:test';
import { countLabel, slugify } from './lib.mjs';

test('countLabel shows the number of items', () => {
  assert.equal(countLabel(0), '0 件');
  assert.equal(countLabel(3), '3 件');
});

test('slugify turns a title into a URL slug', () => {
  assert.equal(slugify('Hello, World!'), 'hello-world');
  assert.equal(slugify('  Two  Words  '), 'two-words');
});

test('slugify cuts the slug to 50 characters by default', () => {
  assert.equal(slugify('a'.repeat(50)), 'a'.repeat(50));
  assert.equal(slugify('a'.repeat(51)), 'a'.repeat(50));
});

test('slugify cuts the slug to the given length', () => {
  assert.equal(slugify('Hello, World!', 8), 'hello-wo');
  assert.equal(slugify('  Hello, World!', 5), 'hello');
});

test('slugify drops a hyphen left at the end by the cut', () => {
  assert.equal(slugify('Hello, World!', 6), 'hello');
  assert.equal(slugify(`${'a'.repeat(49)} b`), 'a'.repeat(49));
});
