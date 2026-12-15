// node test/profile-match.test.js
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');

// ProfileMatch.js is a QML script, with no exports of its own.
const source = fs.readFileSync(path.join(__dirname, '..', 'ProfileMatch.js'), 'utf8');
const { resolve } = new Function(`${source}\nreturn { resolve };`)();

const win = (address, title, active = false) => ({ address, title, active });
const tab = (title, focused = false) => ({ title, focused });
const profiles = (home, work) => ({ home: { windows: home }, work: { windows: work } });

test('a title only one profile shows pairs at once', () => {
  const bound = resolve([win('a', 'Inbox'), win('b', 'Jira')], profiles([tab('Inbox')], [tab('Jira')]), {});
  assert.deepEqual(bound, { a: 'home', b: 'work' });
});

test('a title two profiles show stays unpaired without focus', () => {
  const bound = resolve([win('a', 'New Tab'), win('b', 'New Tab')], profiles([tab('New Tab')], [tab('New Tab')]), {});
  assert.deepEqual(bound, {});
});

test('focus pairs one, and the other follows by elimination', () => {
  const bound = resolve(
    [win('a', 'New Tab', true), win('b', 'New Tab')],
    profiles([tab('New Tab')], [tab('New Tab', true)]),
    {},
  );
  assert.deepEqual(bound, { a: 'work', b: 'home' });
});

test('a pairing survives its title turning ambiguous', () => {
  const bound = resolve([win('a', 'New Tab'), win('b', 'New Tab')], profiles([tab('New Tab')], [tab('New Tab')]), {
    a: 'home',
  });
  assert.deepEqual(bound, { a: 'home', b: 'work' });
});

test('a window whose profile has not reported its new title waits', () => {
  // b is a work window that just navigated to Docs; work still reports Jira.
  const bound = resolve([win('a', 'Docs'), win('b', 'Docs')], profiles([tab('Docs')], [tab('Jira')]), {});
  assert.deepEqual(bound, {});
});

test('a stale focus report does not pair a second window', () => {
  // Focus moved from a (work) to b (home); work still reports focus.
  const bound = resolve(
    [win('a', 'New Tab'), win('b', 'New Tab', true)],
    profiles([tab('New Tab')], [tab('New Tab', true)]),
    { a: 'work' },
  );
  assert.deepEqual(bound, { a: 'work', b: 'home' });
});

test('a wrong pairing is dropped once the titles disagree', () => {
  const bound = resolve([win('a', 'Jira'), win('b', 'New Tab')], profiles([tab('New Tab')], [tab('Jira')]), {
    a: 'home',
    b: 'work',
  });
  assert.deepEqual(bound, { a: 'work', b: 'home' });
});

test('closed windows are forgotten, and a missing profile keeps its windows', () => {
  const bound = resolve([win('a', 'Inbox')], { work: { windows: [] } }, { a: 'home', gone: 'work' });
  assert.deepEqual(bound, { a: 'home' });
});

test('a window that is not a browser tab is left alone', () => {
  const bound = resolve([win('a', null, true)], profiles([tab('Inbox', true)], []), {});
  assert.deepEqual(bound, {});
});
