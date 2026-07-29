const test = require('node:test');
const assert = require('node:assert/strict');
const { normalizeQuizKey, spreadsheetIdFromQuizKey } = require('../lib/quiz_utils.js');

test('normalizeQuizKey strips leading underscore or 1 prefix', () => {
  assert.equal(normalizeQuizKey('_abc123'), 'abc123');
  assert.equal(normalizeQuizKey('1abc123'), 'abc123');
  assert.equal(normalizeQuizKey('abc123'), 'abc123');
});

test('spreadsheetIdFromQuizKey produces a full Google Sheets id', () => {
  assert.equal(spreadsheetIdFromQuizKey('_abc123'), '1abc123');
  assert.equal(spreadsheetIdFromQuizKey('1abc123'), '1abc123');
  assert.equal(spreadsheetIdFromQuizKey('abc123'), '1abc123');
});
