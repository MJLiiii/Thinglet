// The popover on the main page behaves like the app: a checked to-do stays for two
// seconds, so a second click can undo it, and only then leaves the list and the count.
const popover = document.getElementById('popover');
const star = document.getElementById('star');
const count = document.getElementById('count');
const hint = document.getElementById('hint');
const reset = document.getElementById('reset');
const pending = new Map();

function update() {
  const left = popover.querySelectorAll('li:not([hidden])').length;
  count.textContent = left;
  star.setAttribute('aria-label', `Thinglet, ${left} left today`);
  for (const list of popover.querySelectorAll('ul')) {
    const empty = !list.querySelector('li:not([hidden])');
    const heading = list.previousElementSibling;
    if (heading.matches('.group')) heading.hidden = empty;
  }
  const done = popover.querySelector('li[hidden]') !== null;
  hint.hidden = done;
  reset.hidden = !done;
}

popover.addEventListener('click', event => {
  const todo = event.target.closest('button.todo');
  if (!todo) return;
  const checked = todo.getAttribute('aria-pressed') !== 'true';
  todo.setAttribute('aria-pressed', checked);
  clearTimeout(pending.get(todo));
  if (checked) pending.set(todo, setTimeout(() => {
    todo.parentElement.hidden = true;
    update();
  }, 2000));
});

star.addEventListener('click', () => {
  popover.hidden = !popover.hidden;
  star.setAttribute('aria-expanded', !popover.hidden);
});

reset.addEventListener('click', () => {
  pending.forEach(clearTimeout);
  for (const todo of popover.querySelectorAll('button.todo')) {
    todo.setAttribute('aria-pressed', false);
    todo.parentElement.hidden = false;
  }
  update();
});

update();
