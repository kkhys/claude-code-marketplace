import { countLabel } from './lib.mjs';

const form = document.querySelector('#add-form');
const input = document.querySelector('#title');
const list = document.querySelector('#items');
const count = document.querySelector('#count');

function render() {
  count.textContent = countLabel(list.querySelectorAll('[aria-pressed="false"]').length);
}

form.addEventListener('submit', (event) => {
  event.preventDefault();
  const title = input.value.trim();
  if (!title) return;
  const item = document.createElement('li');
  const toggle = document.createElement('button');
  toggle.type = 'button';
  toggle.textContent = title;
  toggle.setAttribute('aria-pressed', 'false');
  toggle.addEventListener('click', () => {
    const done = toggle.getAttribute('aria-pressed') === 'true';
    toggle.setAttribute('aria-pressed', String(!done));
    render();
  });
  item.append(toggle);
  list.append(item);
  input.value = '';
  render();
});

render();
