import { countLabel } from './lib.mjs';

const form = document.querySelector('#add-form');
const input = document.querySelector('#title');
const list = document.querySelector('#items');
const count = document.querySelector('#count');
const clear = document.querySelector('#clear');

function render() {
  count.textContent = countLabel(list.children.length);
  clear.disabled = list.children.length === 0;
}

form.addEventListener('submit', (event) => {
  event.preventDefault();
  const title = input.value.trim();
  if (!title) return;
  const item = document.createElement('li');
  item.textContent = title;
  list.append(item);
  input.value = '';
  render();
});

clear.addEventListener('click', () => {
  list.replaceChildren();
  render();
  input.focus();
});

render();
