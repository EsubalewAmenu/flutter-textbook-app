/**
 * Bound Google Apps Script for syncing a spreadsheet's Quiz sheet to Firebase.
 * Set QUIZ_SYNC_URL and QUIZ_SYNC_KEY in Project Settings > Script properties.
 */
function syncQuizBank() {
  const properties = PropertiesService.getScriptProperties();
  const url = properties.getProperty('QUIZ_SYNC_URL');
  const key = properties.getProperty('QUIZ_SYNC_KEY');
  if (!url || !key) throw new Error('QUIZ_SYNC_URL and QUIZ_SYNC_KEY are required.');

  const spreadsheet = SpreadsheetApp.getActiveSpreadsheet();
  const sheet = spreadsheet.getSheetByName('Quiz');
  if (!sheet) throw new Error('Quiz sheet not found.');

  const rows = sheet.getDataRange().getDisplayValues();
  if (rows.length < 2) throw new Error('Quiz sheet has no questions.');
  const headers = {};
  rows[0].forEach((header, index) => headers[normalizeHeader_(header)] = index);
  const questions = rows.slice(1).map(row => questionFromRow_(row, headers)).filter(Boolean);
  if (!questions.length) throw new Error('No valid quiz questions were found.');

  const response = UrlFetchApp.fetch(url, {
    method: 'post',
    contentType: 'application/json',
    headers: {'x-quiz-sync-key': key},
    payload: JSON.stringify({
      spreadsheetId: spreadsheet.getId(),
      title: spreadsheet.getName(),
      questions: questions,
    }),
    muteHttpExceptions: true,
  });
  if (response.getResponseCode() >= 300) {
    throw new Error(response.getContentText());
  }
  SpreadsheetApp.getActive().toast('Multiplayer quiz synced successfully.');
}

function questionFromRow_(row, headers) {
  const prompt = cell_(row, headers, ['question', 'prompt']);
  if (!prompt) return null;
  const options = [
    cell_(row, headers, ['optiona', 'option1', 'a']),
    cell_(row, headers, ['optionb', 'option2', 'b']),
    cell_(row, headers, ['optionc', 'option3', 'c']),
    cell_(row, headers, ['optiond', 'option4', 'd']),
  ].filter(Boolean);
  if (options.length < 2) return null;
  const answer = cell_(row, headers, ['correctoption', 'correctanswer', 'answer', 'correct']);
  const correctOption = correctIndex_(answer, options);
  if (correctOption < 0) return null;
  return {
    prompt: prompt,
    options: options,
    correctOption: correctOption,
    explanation: cell_(row, headers, ['explanation', 'feedback']),
  };
}

function cell_(row, headers, names) {
  for (const name of names) {
    const index = headers[normalizeHeader_(name)];
    if (index !== undefined && index < row.length) return String(row[index]).trim();
  }
  return '';
}

function normalizeHeader_(value) {
  return String(value).toLowerCase().replace(/[^a-z0-9]+/g, '');
}

function normalizeAnswer_(value) {
  return String(value)
    .replace(/<[^>]+>/g, '')
    .replace(/&nbsp;/g, ' ')
    .replace(/&amp;/g, '&')
    .replace(/\s+/g, ' ')
    .trim()
    .toLowerCase();
}

function correctIndex_(answer, options) {
  const normalized = normalizeAnswer_(answer);
  if (!normalized) return -1;
  if (/^[a-d]$/i.test(normalized)) {
    const index = normalized.toUpperCase().charCodeAt(0) - 65;
    if (index < options.length) return index;
  }
  const exact = options.findIndex(option => normalizeAnswer_(option) === normalized);
  if (exact >= 0) return exact;
  const numeric = Number(normalized);
  if (!Number.isNaN(numeric)) {
    const numericOption = options.findIndex(option => Number(normalizeAnswer_(option)) === numeric);
    if (numericOption >= 0) return numericOption;
    if (Number.isInteger(numeric) && numeric >= 1 && numeric <= options.length) return numeric - 1;
  }
  return -1;
}
