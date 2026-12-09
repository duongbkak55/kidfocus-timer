'use strict';

const assert = require('node:assert/strict');
const test = require('node:test');
const questions = require('../../shared/learning/www/interview-questions.json');

test('interview question bank has 100 unique questions across five levels', () => {
  assert.equal(questions.length, 100);
  assert.equal(new Set(questions.map(({ id }) => id)).size, questions.length);
  for (let level = 1; level <= 5; level++) {
    assert.equal(questions.filter(question => question.level === level).length, 20);
  }
});

test('each interview question can be displayed and read in Vietnamese and English', () => {
  for (const { id, vi, en } of questions) {
    assert.match(id, /^interview-\d{3}$/u);
    for (const [locale, item] of Object.entries({ vi, en })) {
      for (const field of ['question', 'answer']) {
        assert.equal(typeof item[field], 'string', `${id} ${locale} ${field}`);
        assert(item[field].trim().length > 0, `${id} ${locale} ${field}`);
        assert(item[field].length <= 1_000, `${id} ${locale} ${field} exceeds the TTS limit`);
      }
    }
    assert.notEqual(vi.question, en.question, id);
    assert.notEqual(vi.answer, en.answer, id);
  }
});
