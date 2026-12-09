'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const html = fs.readFileSync(path.join(__dirname, '../www/index.html'), 'utf8');

test('interview tile sits in the Ôn luyện · Luyện thi vào Lớp 1 section beside the mock exam', () => {
  const section = html.split('id="examSection"')[1].split('id="exploreSection"')[0];
  assert.match(section, /data-game="exam"/);
  assert.match(section, /data-game="interview" onclick="openInterview\(\)"/);
  assert.match(section, /Luyện phỏng vấn/);
  assert.match(section, /Cú hỏi – bé trả lời/);
  assert.match(section, /Owl asks – you answer/);
  assert.match(section, /id="interviewNotice"/);
});

test('interview tile is visible in every age band that shows the mock exam', () => {
  const visibleLists = html.match(/visible:\[[^\]]*\]/g) || [];
  const examBands = visibleLists.filter((l) => l.includes("'exam'"));
  assert.ok(examBands.length >= 4, 'expected exam bands');
  for (const list of examBands) assert.ok(list.includes("'interview'"), list);
  // Bands without the exam (e.g. 5-6) must not show interview either.
  for (const list of visibleLists.filter((l) => !l.includes("'exam'"))) {
    assert.ok(!list.includes("'interview'"), list);
  }
});

test('openInterview posts openInterview to the native bridge when embedded', () => {
  const posted = [];
  const sandbox = {
    window: { KidFocusNative: { postMessage: (msg) => posted.push(JSON.parse(msg)) } },
    document: { getElementById: () => null },
    sndTap: () => {},
    clearTimeout: () => {},
    setTimeout: () => 0,
  };
  vm.createContext(sandbox);
  vm.runInContext(html.match(/function nativePost[\s\S]*?\n}/)[0], sandbox);
  vm.runInContext(html.match(/function openInterview\(\)[\s\S]*?\n}/)[0], sandbox);
  vm.runInContext('openInterview()', sandbox);
  assert.deepEqual(posted, [{ type: 'openInterview', payload: {} }]);
});

test('openInterview shows the in-app notice in a plain browser without the bridge', () => {
  const notice = { hidden: true };
  const sandbox = {
    window: {},
    document: { getElementById: (id) => (id === 'interviewNotice' ? notice : null) },
    sndTap: () => {},
    clearTimeout: () => {},
    setTimeout: () => 0,
  };
  vm.createContext(sandbox);
  vm.runInContext(html.match(/function nativePost[\s\S]*?\n}/)[0], sandbox);
  vm.runInContext(html.match(/function openInterview\(\)[\s\S]*?\n}/)[0], sandbox);
  vm.runInContext('openInterview()', sandbox);
  assert.equal(notice.hidden, false);
});
