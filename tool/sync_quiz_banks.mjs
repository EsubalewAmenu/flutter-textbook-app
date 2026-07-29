import fs from 'node:fs/promises';

const catalogPath = argument('--catalog') ?? '/private/tmp/textbooks_catalog.json';
const secretPath = argument('--secret') ?? 'tool/quiz_sync_key.local';
const endpoint = argument('--endpoint') ??
  'https://europe-west1-textbooks-12d4c.cloudfunctions.net/syncQuizBank';

const [catalogJson, secret] = await Promise.all([
  fs.readFile(catalogPath, 'utf8'),
  fs.readFile(secretPath, 'utf8'),
]);
const catalog = JSON.parse(catalogJson);
const sources = quizSources(catalog);

let nextIndex = 0;
const failures = [];
const workers = Array.from({length: Math.min(3, sources.length)}, async () => {
  while (nextIndex < sources.length) {
    const source = sources[nextIndex++];
    try {
      const questions = await loadQuestions(source.quizKey);
      if (!questions.length) throw new Error('No valid questions');
      const response = await fetch(endpoint, {
        method: 'POST',
        headers: {
          'content-type': 'application/json',
          'x-quiz-sync-key': secret.trim(),
        },
        body: JSON.stringify({
          spreadsheetId: spreadsheetIdFromQuizKey(source.quizKey),
          title: source.title,
          questions,
        }),
      });
      if (!response.ok) throw new Error(`${response.status} ${await response.text()}`);
      process.stdout.write(`Synced ${source.title}: ${questions.length} questions\n`);
    } catch (error) {
      failures.push(`${source.title}: ${error.message}`);
    }
  }
});

await Promise.all(workers);
if (failures.length) {
  process.stderr.write(`\nFailed (${failures.length}/${sources.length}):\n`);
  for (const failure of failures) process.stderr.write(`- ${failure}\n`);
  process.exitCode = 1;
} else {
  process.stdout.write(`\nSynced all ${sources.length} quiz banks.\n`);
}

function argument(name) {
  const index = process.argv.indexOf(name);
  return index === -1 ? null : process.argv[index + 1];
}

function spreadsheetIdFromQuizKey(value) {
  const trimmed = String(value ?? '').trim();
  if (!trimmed) return '';
  if (trimmed.startsWith('_')) return `1${trimmed.slice(1)}`;
  if (trimmed.startsWith('1')) return trimmed;
  return `1${trimmed}`;
}

function quizSources(value) {
  const sources = [];
  for (const tabs of Object.values(value.chapterGroups ?? {})) {
    for (const tab of tabs) {
      for (const material of tab.materials ?? []) {
        for (const chapter of material.chapters ?? []) {
          if (!Array.isArray(chapter) || !chapter[5]) continue;
          const quizKey = chapter[5].startsWith('_') ? chapter[5].slice(1) : chapter[5];
          sources.push({
            quizKey,
            title: `${material.title} - ${chapter[1]}`,
          });
        }
      }
    }
  }
  return sources;
}

async function loadQuestions(quizKey) {
  const spreadsheetId = spreadsheetIdFromQuizKey(quizKey);
  const url = new URL(`https://docs.google.com/spreadsheets/d/${spreadsheetId}/export`);
  url.searchParams.set('format', 'csv');
  url.searchParams.set('sheet', 'Quiz');
  const response = await fetch(url, {redirect: 'follow'});
  if (!response.ok) throw new Error(`Sheet returned ${response.status}`);
  const rows = parseCsv(await response.text());
  if (rows.length < 2) return [];
  const headers = new Map();
  rows[0].forEach((header, index) => headers.set(normalizeHeader(header), index));
  return rows.slice(1).map((row) => questionFromRow(row, headers)).filter(Boolean);
}

function questionFromRow(row, headers) {
  const prompt = cell(row, headers, ['question', 'prompt']);
  if (!prompt) return null;
  const options = [
    cell(row, headers, ['optiona', 'option1', 'a']),
    cell(row, headers, ['optionb', 'option2', 'b']),
    cell(row, headers, ['optionc', 'option3', 'c']),
    cell(row, headers, ['optiond', 'option4', 'd']),
  ].filter(Boolean);
  if (options.length < 2) return null;
  const answer = cell(
    row,
    headers,
    ['correctoption', 'correctanswer', 'answer', 'correct'],
  );
  const correctOption = correctIndex(answer, options);
  if (correctOption < 0) return null;
  return {
    prompt,
    options,
    correctOption,
    explanation: cell(row, headers, ['explanation', 'feedback']),
  };
}

function cell(row, headers, names) {
  for (const name of names) {
    const index = headers.get(normalizeHeader(name));
    if (index !== undefined && index < row.length) return row[index].trim();
  }
  return '';
}

function normalizeHeader(value) {
  return value.toLowerCase().replace(/[^a-z0-9]+/g, '');
}

function normalizedAnswer(value) {
  return value
    .replace(/<[^>]+>/g, '')
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&')
    .replace(/\s+/g, ' ')
    .trim()
    .toLowerCase();
}

function correctIndex(value, options) {
  const answer = normalizedAnswer(value);
  if (/^[a-d]$/i.test(answer)) {
    const index = answer.toUpperCase().charCodeAt(0) - 65;
    if (index < options.length) return index;
  }
  const exact = options.findIndex((option) => normalizedAnswer(option) === answer);
  if (exact >= 0) return exact;
  const numeric = Number(answer);
  if (!Number.isNaN(numeric)) {
    const optionIndex = options.findIndex(
      (option) => Number(normalizedAnswer(option)) === numeric,
    );
    if (optionIndex >= 0) return optionIndex;
    if (Number.isInteger(numeric) && numeric >= 1 && numeric <= options.length) {
      return numeric - 1;
    }
  }
  return -1;
}

function parseCsv(csv) {
  const rows = [];
  let row = [];
  let cell = '';
  let quoted = false;
  for (let index = 0; index < csv.length; index += 1) {
    const char = csv[index];
    if (char === '"') {
      if (quoted && csv[index + 1] === '"') {
        cell += '"';
        index += 1;
      } else {
        quoted = !quoted;
      }
    } else if (char === ',' && !quoted) {
      row.push(cell);
      cell = '';
    } else if ((char === '\n' || char === '\r') && !quoted) {
      if (char === '\r' && csv[index + 1] === '\n') index += 1;
      row.push(cell);
      if (row.some((value) => value.trim())) rows.push(row);
      row = [];
      cell = '';
    } else {
      cell += char;
    }
  }
  row.push(cell);
  if (row.some((value) => value.trim())) rows.push(row);
  return rows;
}
