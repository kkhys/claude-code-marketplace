import { countLabel, titleError } from './lib.mjs';

const form = document.querySelector('#add-form');
const input = document.querySelector('#title');
const error = document.querySelector('#title-error');
const list = document.querySelector('#items');
const count = document.querySelector('#count');

function render() {
  count.textContent = countLabel(list.children.length);
}

form.addEventListener('submit', (event) => {
  event.preventDefault();
  const title = input.value.trim();
  error.textContent = titleError(title);
  if (error.textContent) return;
  const item = document.createElement('li');
  item.textContent = title;
  list.append(item);
  input.value = '';
  render();
});

render();
