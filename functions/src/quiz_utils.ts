export interface QuizBankQuestion {
  prompt: string;
  options: string[];
  correctOption: number;
  explanation: string;
}

export function normalizeQuizKey(value: string): string {
  const trimmed = value.trim();
  if (trimmed.startsWith("_") || trimmed.startsWith("1")) {
    return trimmed.slice(1);
  }
  return trimmed;
}

export function spreadsheetIdFromQuizKey(value: string): string {
  const trimmed = value.trim();
  if (!trimmed) return "";
  if (trimmed.startsWith("_")) return `1${trimmed.slice(1)}`;
  if (trimmed.startsWith("1")) return trimmed;
  return `1${trimmed}`;
}

export function quizBankCandidates(value: string): string[] {
  const trimmed = value.trim();
  if (!trimmed) return [];
  const candidates = [trimmed, normalizeQuizKey(trimmed)];
  if (trimmed.startsWith("1")) candidates.push(trimmed.slice(1));
  if (trimmed.startsWith("_")) candidates.push(trimmed.slice(1));
  return Array.from(new Set(candidates.filter(Boolean)));
}

export async function fetchQuizQuestions(quizKey: string): Promise<QuizBankQuestion[]> {
  const spreadsheetId = spreadsheetIdFromQuizKey(quizKey);
  if (!spreadsheetId) return [];
  const url = new URL(`https://docs.google.com/spreadsheets/d/${spreadsheetId}/export`);
  url.searchParams.set("format", "csv");
  url.searchParams.set("sheet", "Quiz");

  const response = await fetch(url.toString(), {redirect: "follow"});
  if (!response.ok) {
    throw new Error(`Sheet returned ${response.status}`);
  }
  const csv = await response.text();
  return parseQuizCsv(csv);
}

function parseQuizCsv(csv: string): QuizBankQuestion[] {
  const rows = [] as string[][];
  let row: string[] = [];
  let cell = "";
  let inQuotes = false;

  for (let index = 0; index < csv.length; index += 1) {
    const char = csv[index];
    if (char === '"') {
      const nextIsQuote = index + 1 < csv.length && csv[index + 1] === '"';
      if (inQuotes && nextIsQuote) {
        cell += '"';
        index += 1;
      } else {
        inQuotes = !inQuotes;
      }
    } else if (char === "," && !inQuotes) {
      row.push(cell);
      cell = "";
    } else if ((char === "\n" || char === "\r") && !inQuotes) {
      if (char === "\r" && index + 1 < csv.length && csv[index + 1] === "\n") {
        index += 1;
      }
      row.push(cell);
      if (row.some((value) => value.trim())) rows.push(row);
      row = [];
      cell = "";
    } else {
      cell += char;
    }
  }

  row.push(cell);
  if (row.some((value) => value.trim())) rows.push(row);
  if (rows.length < 2) return [];

  const headers = new Map<string, number>();
  rows[0].forEach((header, index) => headers.set(normalizeHeader(header), index));

  return rows.slice(1).map((values) => questionFromRow(values, headers)).filter(Boolean) as QuizBankQuestion[];
}

function questionFromRow(row: string[], headers: Map<string, number>): QuizBankQuestion | null {
  const prompt = cell(row, headers, ["question", "prompt"]);
  if (!prompt) return null;

  const options = [
    cell(row, headers, ["optiona", "option1", "a"]),
    cell(row, headers, ["optionb", "option2", "b"]),
    cell(row, headers, ["optionc", "option3", "c"]),
    cell(row, headers, ["optiond", "option4", "d"]),
  ].filter(Boolean);
  if (options.length < 2) return null;

  const answer = cell(row, headers, ["correctoption", "correctanswer", "answer", "correct"]);
  const correctOption = correctIndex(answer, options);
  if (correctOption < 0) return null;

  return {
    prompt,
    options,
    correctOption,
    explanation: cell(row, headers, ["explanation", "feedback"]),
  };
}

function cell(row: string[], headers: Map<string, number>, names: string[]): string {
  for (const name of names) {
    const index = headers.get(normalizeHeader(name));
    if (index !== undefined && index < row.length) return row[index].trim();
  }
  return "";
}

function normalizeHeader(value: string): string {
  return value.toLowerCase().replace(/[^a-z0-9]+/g, "");
}

function normalizedAnswer(value: string): string {
  return value
    .replace(/<[^>]+>/g, "")
    .replace(/&nbsp;/g, " ")
    .replace(/&amp;/g, "&")
    .replace(/\s+/g, " ")
    .trim()
    .toLowerCase();
}

function correctIndex(value: string, options: string[]): number {
  const answer = normalizedAnswer(value);
  if (!answer) return -1;
  if (/^[a-d]$/i.test(answer)) {
    const index = answer.toUpperCase().charCodeAt(0) - 65;
    if (index >= 0 && index < options.length) return index;
  }

  const exact = options.findIndex((option) => normalizedAnswer(option) === answer);
  if (exact >= 0) return exact;

  const numeric = Number(answer);
  if (!Number.isNaN(numeric)) {
    const numericOption = options.findIndex(
      (option) => Number(normalizedAnswer(option)) === numeric,
    );
    if (numericOption >= 0) return numericOption;
    if (Number.isInteger(numeric) && numeric >= 1 && numeric <= options.length) {
      return numeric - 1;
    }
  }

  return -1;
}
