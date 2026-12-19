export function countLabel(n) {
  return `${n} 件`;
}

export function titleError(title) {
  return title.trim() ? '' : 'やることを入力してください';
}

export function slugify(title) {
  return title
    .toLowerCase()
    .trim()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '');
}
