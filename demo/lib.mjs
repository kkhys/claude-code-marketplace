export function countLabel(n) {
  return `${n} 件`;
}

export function slugify(title, maxLength = 50) {
  return title
    .toLowerCase()
    .trim()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+/, '')
    .slice(0, maxLength)
    .replace(/-+$/, '');
}
