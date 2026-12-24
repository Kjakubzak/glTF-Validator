// Copyright 2026 The Khronos Group Inc.
// SPDX-License-Identifier: Apache-2.0
// Unit tests for the page logic of the KHR_character semantic report template.
// Run from the repository: node --test node/test-semantic-report.cjs
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');

const template = fs.readFileSync(
  path.join(__dirname, '../lib/src/ext/KHR_character/semantics/semantic-report.html'), 'utf8');
const start = template.indexOf('/* <logic> */');
const end = template.indexOf('/* </logic> */');
assert(start !== -1 && end > start, 'the template marks its logic block');
const context = {};
vm.runInNewContext(`${template.slice(start, end)}\nthis.L = KHR_LOGIC;`, context);
const L = context.L;
const tool = ['IO_ERROR'];

test('red only for default Errors that are not load failures', () => {
  assert.equal(L.classify({ code: 'KHR_CHARACTER_LEGACY_OBJECT', severity: 'error' }, tool), 'spec');
  assert.equal(L.classify({ code: 'ACCESSOR_INVALID_FLOAT', severity: 'error' }, tool), 'spec');
  assert.equal(L.classify({ code: 'IO_ERROR', severity: 'error' }, tool), 'tool');
  assert.equal(L.classify({ code: 'NODE_EMPTY', severity: 'error', defaultSeverity: 'info' }, tool), 'config');
  assert.equal(L.classify({ code: 'NODE_EMPTY', severity: 'info' }, tool), 'info');
});

test('headline is neutral when no error is a spec violation', () => {
  const issues = n => Array.from({ length: n },
    () => ({ code: 'NODE_EMPTY', severity: 'error', defaultSeverity: 'info' }));
  assert.deepEqual({ ...L.headline(L.countIssues(issues(5), tool), true) },
    { text: '5 errors (raised by configuration)', kind: 'neutral' });
  assert.deepEqual({ ...L.headline(L.countIssues([{ code: 'IO_ERROR', severity: 'error' }], tool), true) },
    { text: '1 error (the validator could not load a resource)', kind: 'tool' });
  const mixed = L.countIssues([{ code: 'ACCESSOR_INVALID_FLOAT', severity: 'error' }, ...issues(2)], tool);
  assert.deepEqual({ ...L.headline(mixed, true) }, { text: '1 error', kind: 'spec' });
  assert.deepEqual({ ...L.headline(L.countIssues([], tool), true) }, { text: 'No errors', kind: 'valid' });
  assert.equal(L.headline(L.countIssues([], tool), false).text, 'Not validated');
});

test('nav highlights the clicked, the last at the bottom, else the first visible section', () => {
  const order = ['summary', 'designation', 'issues', 'notes'];
  const visible = { designation: true, issues: true };
  assert.equal(L.navCurrent(order, visible, {}), 'designation');
  assert.equal(L.navCurrent(order, visible, { atBottom: true }), 'notes');
  assert.equal(L.navCurrent(order, visible, { atBottom: true, clicked: 'issues' }), 'issues');
  assert.equal(L.navCurrent(order, {}, {}), null);
});

test('suppression wording follows the type', () => {
  assert.equal(L.edgeText({ target: 1 }, 0), 'blend 1');
  assert.equal(L.edgeText({ target: 1, threshold: 0.2 }, 0), 'blend 1 (threshold ignored)');
  assert.equal(L.edgeText({ target: 1, type: 'block' }, 3), 'block 1 when u[#3] > 0 (default 0)');
  assert.equal(L.edgeText({ target: 1, type: 'block', amount: 0.5, threshold: 0.4 }, 3), 'block 0.5 when u[#3] > 0.4');
  assert.equal(L.edgeText({ target: 1, type: 'ACME_x', threshold: 0.4 }, 3),
    'custom ACME_x: contributes 0 unless a supported companion defines it');
});

test('issue codes break only after underscores', () => {
  assert.deepEqual([...L.codeParts('KHR_CHARACTER_LEGACY_OBJECT')], ['KHR_', 'CHARACTER_', 'LEGACY_', 'OBJECT']);
  assert.deepEqual([...L.codeParts('IO')], ['IO']);
});

test('pointers break only after slashes, keeping the leading slash with the first token', () => {
  const ptr = '/extensions/KHR_character_expression/expressions/12/animation';
  assert.deepEqual([...L.pointerParts(ptr)],
    ['/extensions/', 'KHR_character_expression/', 'expressions/', '12/', 'animation']);
  assert.equal(L.pointerParts(ptr).join(''), ptr);
  assert.deepEqual([...L.pointerParts('/nodes/0')], ['/nodes/', '0']);
  assert.deepEqual([...L.pointerParts('/meshes/0/extras/a~1b/')], ['/meshes/', '0/', 'extras/', 'a~1b/']);
  assert.deepEqual([...L.pointerParts('/extras//x')], ['/extras/', '/', 'x']);
  assert.deepEqual([...L.pointerParts('/')], ['/']);
  assert.deepEqual([...L.pointerParts('')], ['']);
});

test('only cells holding a long unbroken run may break anywhere in print', () => {
  assert.equal(L.longRun('brow_inner_raise_L'), false);
  assert.equal(L.longRun('/extensions/KHR_character_expression/expressions/12'), true);
  assert.equal(L.longRun('x'.repeat(41)), true);
  assert.equal(L.longRun('short words ' + 'y'.repeat(41) + ' tail'), true);
});

test('notes dedupe by spec line and text together', () => {
  const notes = [
    { text: 'How expression results combine', specRef: 'KHR_character_expression:264' },
    { text: 'Host-defined: expression drivers', specRef: 'KHR_character_expression:264' },
    { text: 'How expression results combine', specRef: 'KHR_character_expression:264' },
    { text: 'File-only' },
  ];
  assert.deepEqual([...L.dedupeNotes(notes)].map(n => n.text),
    ['How expression results combine', 'Host-defined: expression drivers', 'File-only']);
});

test('large suppression sets collapse the graph behind a table', () => {
  assert.equal(L.graphMode(60, 80), 'graph');
  assert.equal(L.graphMode(61, 10), 'table');
  assert.equal(L.graphMode(5, 81), 'table');
});

// A minimal DOM, enough to run the whole page script and catch errors such
// as a helper used before it is defined.
function fakeDocument(ids) {
  class Node {}
  class Text extends Node { constructor(t) { super(); this.data = String(t); } get textContent() { return this.data; } }
  class Element extends Node {
    constructor(tag) {
      super();
      this.tagName = tag.toUpperCase(); this.children = []; this.attrs = {}; this.style = {};
      this.listeners = {}; this._text = null;
      const set = new Set();
      this.classList = {
        add: (...c) => c.forEach(x => set.add(x)), remove: (...c) => c.forEach(x => set.delete(x)),
        contains: c => set.has(c), toggle: (c, on) => (on ? set.add(c) : set.delete(c)),
      };
    }
    setAttribute(k, v) { this.attrs[k] = String(v); }
    getAttribute(k) { return this.attrs[k] === undefined ? null : this.attrs[k]; }
    appendChild(c) { this.children.push(c); return c; }
    addEventListener(type, fn) { (this.listeners[type] = this.listeners[type] || []).push(fn); }
    get textContent() { return this._text !== null ? this._text : this.children.map(c => c.textContent).join(''); }
    set textContent(t) { this._text = String(t); this.children = []; }
    all() { return this.children.flatMap(c => (c instanceof Element ? [c, ...c.all()] : [])); }
    querySelectorAll(sel) {
      const tag = sel.split(/\s+/).pop().split('.')[0].toUpperCase();
      return this.all().filter(e => e.tagName === tag);
    }
    querySelector(sel) { return this.querySelectorAll(sel)[0] || null; }
    get tBodies() { return this.querySelectorAll('tbody'); }
    get rows() { return this.querySelectorAll('tr'); }
  }
  const byId = {};
  for (const [id, text] of Object.entries(ids)) {
    const e = new Element(id.startsWith('khr-') ? 'script' : 'section');
    e.attrs.id = id; e.id = id;
    if (text !== undefined) e._text = text; else e.appendChild(new Element('h2'));
    byId[id] = e;
  }
  const document = {
    getElementById: id => byId[id] || null,
    createElement: t => new Element(t),
    createElementNS: (ns, t) => new Element(t),
    createTextNode: t => new Text(t),
    querySelectorAll: () => [],
    documentElement: { scrollHeight: 0 },
  };
  return { document, Node, byId };
}

test('the page script renders every committed golden without errors', () => {
  const script = template.slice(template.lastIndexOf('<script>') + 8, template.lastIndexOf('</script>'));
  const tokens = fs.readFileSync(
    path.join(__dirname, '../lib/src/ext/KHR_character/semantics/debug-tokens.json'), 'utf8');
  const goldens = path.join(__dirname, '../test/semantics/goldens');
  const sections = ['summary', 'designation', 'animations', 'expressions', 'suppression', 'mapping',
    'skeleton', 'poses', 'hints', 'issues', 'notes', 'footer'];
  let graphs = 0;
  const longName = 'jaw_open_'.repeat(21);
  for (const name of fs.readdirSync(goldens)) {
    const semantics = JSON.parse(fs.readFileSync(path.join(goldens, name), 'utf8'));
    const messages = [
      { code: 'KHR_CHARACTER_LEGACY_OBJECT', severity: 0, pointer: '/extensions/KHR_character', message: 'm', specRef: 'KHR_character:39' },
      { code: 'IO_ERROR', severity: 0, pointer: '/buffers/0/uri', message: 'Resource not found (missing.bin).' },
      { code: 'NODE_EMPTY', severity: 0, defaultSeverity: 2, pointer: '/nodes/0', message: 'Empty node encountered.' },
      { code: 'NODE_EMPTY', severity: 2, pointer: '', message: 'Root.' },
      { code: 'NODE_EMPTY', severity: 2, pointer: '/meshes/0/extras/', message: 'Trailing slash.' },
      { code: 'NODE_EMPTY', severity: 2, pointer: `/meshes/0/extras/${longName}/0`, message: 'Long name.' },
    ];
    const data = { file: semantics.file.name, semantics, toolIssueCodes: ['IO_ERROR'], specQuotes: {},
      report: { validatorVersion: 'test', issues: { messages } } };
    const ids = { 'khr-debug-tokens': tokens, 'khr-semantic-report': JSON.stringify(data), 'khr-token-vars': '' };
    for (const s of sections) ids[s] = undefined;
    const { document, Node, byId } = fakeDocument(ids);
    vm.runInNewContext(script, { document, Node, window: {}, Date, JSON, Math, Object, Array, String, RegExp });
    assert.match(byId.summary.textContent, /1 error/, name);
    assert.match(byId.issues.textContent, /VALIDATOR/, name);
    assert.match(byId.footer.textContent, /three\.js viewer's Debug mode/, name);
    assert.match(byId['khr-token-vars'].textContent, /--tk-bg:#15171C;/, name);
    const ptrs = byId.issues.all().filter(e => e.attrs.class === 'ptr');
    assert.deepEqual(ptrs.map(e => e.textContent), messages.map(m => m.pointer), name);
    for (const [k, ptr] of ptrs.entries()) {
      const pointer = messages[k].pointer;
      // Parts and <wbr> alternate, and every part but the last ends in "/".
      ptr.children.forEach((c, k) => assert.equal(c instanceof Node && c.tagName === 'WBR', k % 2 === 1, name));
      const parts = ptr.children.filter((c, k) => k % 2 === 0);
      const texts = parts.map(c => c.textContent);
      assert(texts.slice(0, -1).every(t => t.endsWith('/')), name);
      assert.equal(texts.join(''), pointer, name);
      assert.equal(texts.length, L.pointerParts(pointer).length, name);
      // Only a part with a long unbroken run sits in a span that may break anywhere.
      parts.forEach(c => assert.equal(c.tagName === 'SPAN' && c.attrs.class === 'longseg', L.longRun(c.textContent), name));
    }
    assert(ptrs.some(p => p.children.some(c => c.attrs && c.attrs.class === 'longseg')), name);
    const nodes = byId.suppression.all().filter(e => e.attrs.class === 'node');
    // A nested svg clips the name to its box, whatever the glyph widths.
    assert(nodes.every(n => n.children.some(c => c.tagName === 'SVG')), name);
    graphs += nodes.length ? 1 : 0;
  }
  assert(graphs > 0, 'some golden draws a suppression graph');
});
