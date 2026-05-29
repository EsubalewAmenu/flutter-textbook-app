import fs from 'node:fs/promises';

const urlsPath = new URL('./book_urls.txt', import.meta.url);
const outputPath = new URL('../assets/data/local_catalog.json', import.meta.url);
const base = '/publicdomain/browse/top.atom';
const remoteRoot = 'https://educationperry.com/documents/digitalLibrary/';

const clean = (value) =>
  value
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/(^-|-$)/g, '');

const urlFor = (code) => `${base}?cat=${code}`;
const titleCase = (value) =>
  value
    .replace(/[_-]+/g, ' ')
    .replace(/\s+/g, ' ')
    .trim()
    .replace(/\b\w/g, (char) => char.toUpperCase());

const subjectNames = new Map(
  Object.entries({
    am_atekalay_sayins: 'General Science',
    am_atekalay_science: 'General Science',
    am_hpe: 'Health and Physical Education',
    am_math: 'Mathematics',
    am_sinetibebat: 'Performing and Visual Arts',
    amharic: 'Amharic',
    amharic_oromia: 'Amharic Oromia',
    amharic_oromifa: 'Amharic Oromifa',
    antropoloy: 'Anthropology',
    baayoloojii: 'Biology',
    biology: 'Biology',
    biology_lab: 'Biology Lab',
    business: 'Business',
    chemistry: 'Chemistry',
    chemistry_lab: 'Chemistry Lab',
    citizenship: 'Citizenship',
    civic: 'Civics',
    civics: 'Civics',
    cte: 'Career and Technical Education',
    economics: 'Economics',
    english: 'English',
    english_1: 'English Book 1',
    english_2: 'English Book 2',
    enterprenourship: 'Entrepreneurship',
    entrepreneurship: 'Entrepreneurship',
    envt: 'Environmental Science',
    fjq: 'FJQ',
    gada: 'Gada',
    geography: 'Geography',
    gibregeb: 'Gibregeb',
    gs: 'General Science',
    hawaasaa: 'Social Studies',
    hibreteseb: 'Social Studies',
    history: 'History',
    hpe: 'Health and Physical Education',
    ict: 'ICT',
    inclusiveness: 'Inclusiveness',
    integratedscience: 'Integrated Science',
    int_science: 'Integrated Science',
    it: 'Information Technology',
    keemistirii: 'Chemistry',
    lammummaa: 'Lammummaa',
    lammummmaa: 'Lammummaa',
    math: 'Mathematics',
    maths: 'Mathematics',
    moral_civic: 'Moral and Civic Education',
    og_aartiiwwan: 'Performing and Visual Arts',
    oromo: 'Afaan Oromo',
    oromifa: 'Afaan Oromo',
    oromifa2: 'Afaan Oromo Book 2',
    oromifa_new: 'Afaan Oromo',
    physics: 'Physics',
    physical_fitness: 'Physical Fitness',
    pva: 'Performing and Visual Arts',
    safuu: 'Safuu',
    saayinsii: 'Science',
    saayinssii: 'Science',
    social: 'Social Studies',
    somali: 'Somali',
    sport: 'Sport',
    td: 'Technical Drawing',
    tigrgna: 'Tigrigna',
    walsimataa: 'Walsimataa',
  }),
);

const parentConfigs = [
  ['University', 'University Courses', 'Courses', 'university'],
  ['High School', 'Grade 9-12', 'Grade Levels', 'high-school'],
  ['Entrance', 'EUEE Exams', 'Exams', 'entrance'],
  ['Ministry', 'Addis Ababa Exams', 'Exams', 'ministry'],
  ['Addis Ababa City', 'Grade 1-8', 'Grade Levels', 'addis-ababa-city'],
  ['Dire Dawa', 'Grade 1-8', 'Grade Levels', 'dire-dawa'],
  ['Oromia Region', 'Grade 1-8', 'Grade Levels', 'oromia-region'],
  ['Amhara Region', 'Grade 1-8', 'Grade Levels', 'amhara-region'],
  ['Tigray Region', 'Grade 1-8', 'Grade Levels', 'tigray-region'],
  ['Harari Region', 'Grade 1-8', 'Grade Levels', 'harari-region'],
  ['Old Books', 'Archive', 'Books', 'old-books'],
].map(([title, subtitle, button, code]) => ({title, subtitle, button, code}));

const parentAliases = new Map(
  Object.entries({
    addisAbeba: 'addis-ababa-city',
    amhara: 'amhara-region',
    dire: 'dire-dawa',
    EUEE: 'entrance',
    harari: 'harari-region',
    highSchool: 'high-school',
    kgAddis: 'addis-ababa-city',
    ministry: 'ministry',
    MoeOld: 'old-books',
    oromia: 'oromia-region',
    tigray: 'tigray-region',
    university: 'university',
  }),
);

class Node {
  constructor({title, code, subtitle = '', summary = '', cover = ''}) {
    this.title = title;
    this.code = code;
    this.subtitle = subtitle;
    this.summary = summary;
    this.cover = cover;
    this.children = new Map();
    this.books = new Map();
  }

  child({title, code, subtitle = '', summary = '', cover = ''}) {
    if (!this.children.has(code)) {
      this.children.set(
        code,
        new Node({title, code, subtitle, summary, cover}),
      );
    }
    return this.children.get(code);
  }
}

const root = new Node({
  title: 'Ethio Digital Library',
  code: 'root',
  subtitle: 'All in One',
});

const parents = new Map();
for (const config of parentConfigs) {
  parents.set(
    config.code,
    root.child({
      title: config.title,
      code: config.code,
      subtitle: config.subtitle,
      summary: `${config.title} section with ${config.subtitle.toLowerCase()} materials.`,
      cover: config.code,
    }),
  );
}

const author = (name) => ({
  name: {'$t': name},
  uri: {'$t': `/authors/${clean(name)}.atom`},
});

const feed = (title, entry = [], link = []) => ({
  version: '1.0',
  encoding: 'utf-8',
  feed: {
    title: {'$t': title},
    ...(link.length ? {link} : {}),
    entry,
  },
});

const collectionEntry = (node) => ({
  title: {'$t': node.title},
  id: {'$t': `collection-${node.code}`},
  author: author(node.subtitle || 'Digital Library'),
  summary: {'$t': node.summary || `${node.title} materials.`},
  category: [{label: 'Collection'}],
  link: [
    {href: `/collections/${node.code}`},
    {href: `local-cover:${node.cover || node.code}`},
    {href: urlFor(node.code)},
    {href: urlFor(node.code)},
  ],
});

const bookEntry = (book) => ({
  title: {'$t': book.title},
  id: {'$t': book.id},
  author: author(book.owner),
  summary: {'$t': book.summary},
  category: book.categories.map((label) => ({label})),
  link: [
    {href: `/books/${book.code}`},
    {href: `local-cover:${book.cover}`},
    {href: book.defaultUrl},
    {href: book.defaultUrl},
  ],
});

const normalizeUrl = (line) => {
  const start = line.indexOf(remoteRoot);
  if (start === -1) return null;
  let url = line.slice(start).trim();
  const pdfIndex = url.toLowerCase().lastIndexOf('.pdf');
  if (pdfIndex === -1) return null;
  url = url.slice(0, pdfIndex + 4);
  return encodeURI(url);
};

const gradeInfo = (segment) => {
  const match = segment.match(/^grade(\d+)(NC|OC)$/i);
  if (!match) return null;
  const grade = Number(match[1]);
  const curriculum = match[2].toUpperCase() === 'NC' ? 'Current' : 'Old';
  return {
    grade,
    curriculum,
    gradeTitle: `Grade ${grade}`,
    gradeCode: `grade-${grade}`,
    curriculumLabel: `${curriculum} Curriculum`,
  };
};

const subjectTitle = (fileName) => {
  const baseName = fileName.replace(/\.pdf$/i, '');
  const isGuide = baseName.startsWith('z_');
  const subjectKey = isGuide ? baseName.slice(2) : baseName;
  const subject = subjectNames.get(subjectKey) ?? titleCase(subjectKey);
  return {
    subject,
    type: isGuide ? 'Guidebook' : 'Textbook',
    raw: subjectKey,
  };
};

const tabTitleFor = ({curriculum, type}) => {
  const typeLabel = type === 'Guidebook' ? "Teacher's Guide" : 'Textbooks';
  if (curriculum === 'Current') return typeLabel;
  return `${curriculum} Curriculum ${typeLabel}`;
};

const chapterListFor = ({materialId, materialTitle, subject, url}) => {
  const count = subject === 'Civics' ? 8 : 6;
  return Array.from({length: count}, (_, index) => {
    const number = index + 1;
    return {
      id: `${materialId}-chapter-${number}`,
      title: `Chapter ${number}`,
      subtitle: `${materialTitle} chapter ${number}`,
      url,
    };
  });
};

const addGroupedBook = ({
  node,
  owner,
  url,
  pathParts,
  subject,
  gradeTitle,
  curriculum,
  type,
  cover,
}) => {
  const groupCode = clean([node.code, subject.raw].join('-'));
  const id = `pdf-${groupCode}`;
  const title = subject.subject;
  if (!node.books.has(id)) {
    node.books.set(id, {
      id,
      code: groupCode,
      title,
      owner,
      cover: subject.raw,
      defaultUrl: url,
      summary: `${title} materials from ${owner}. Choose the curriculum and book type, then download only the chapter you need.`,
      categories: [gradeTitle, subject.subject],
      tabs: new Map(),
    });
  }

  const book = node.books.get(id);
  if (book.defaultUrl == null) book.defaultUrl = url;

  const tabTitle = tabTitleFor({curriculum, type});
  if (!book.tabs.has(tabTitle)) {
    book.tabs.set(tabTitle, {
      title: tabTitle,
      materials: [],
    });
  }

  const materialCode = clean(pathParts.join('-'));
  const materialId = `pdf-${materialCode}`;
  const materialTitle = `${subject.subject} ${type}`;
  book.tabs.get(tabTitle).materials.push({
    id: materialId,
    title: materialTitle,
    subtitle: `${gradeTitle} ${curriculum} Curriculum`,
    url,
    cover,
    type,
    curriculum,
    chapters: chapterListFor({
      materialId,
      materialTitle,
      subject: subject.subject,
      url,
    }),
  });
};

const addFlatBook = ({node, owner, url, pathParts, title, categories, cover}) => {
  const groupCode = clean(pathParts.join('-'));
  const id = `pdf-${groupCode}`;
  const titleIncludesCivics = title.includes('Civics');
  node.books.set(id, {
    id,
    code: groupCode,
    title,
    owner,
    cover,
    defaultUrl: url,
    summary: `${title} from ${owner}. Download only the chapter you need.`,
    categories,
    tabs: new Map([
      [
        'Book',
        {
          title: 'Book',
          materials: [
            {
              id,
              title,
              subtitle: categories.join(' - '),
              url,
              cover,
              type: 'Book',
              curriculum: '',
              chapters: chapterListFor({
                materialId: id,
                materialTitle: title,
                subject: titleIncludesCivics ? 'Civics' : title,
                url,
              }),
            },
          ],
        },
      ],
    ]),
  });
};

const addGradeBook = ({parent, owner, url, parts, includeKindergarten = false}) => {
  const [gradeSegment, fileName] = parts;
  if (includeKindergarten) {
    const kgTitle = gradeSegment.toUpperCase().replace('KG', 'KG ');
    const kgNode = parent.child({
      title: 'Kindergarten',
      code: `${parent.code}-kindergarten`,
      subtitle: 'KG Books',
      summary: 'Kindergarten books.',
      cover: 'kindergarten',
    });
    const levelNode = kgNode.child({
      title: kgTitle,
      code: `${parent.code}-${clean(gradeSegment)}`,
      subtitle: 'KG',
      summary: `${kgTitle} subjects.`,
      cover: gradeSegment,
    });
    const subject = subjectTitle(fileName);
    addGroupedBook({
      node: levelNode,
      owner,
      url,
      pathParts: [parent.code, gradeSegment, fileName],
      subject,
      gradeTitle: kgTitle,
      curriculum: 'Current',
      type: subject.type,
      cover: `${subject.raw}-${subject.type.toLowerCase()}`,
    });
    return;
  }

  const info = gradeInfo(gradeSegment);
  if (!info) return;
  const gradeNode = parent.child({
    title: info.gradeTitle,
    code: `${parent.code}-${info.gradeCode}`,
    subtitle: 'Grade Level',
    summary: `${owner} ${info.gradeTitle} subjects.`,
    cover: info.gradeCode,
  });
  const subject = subjectTitle(fileName);
  addGroupedBook({
    node: gradeNode,
    owner,
    url,
    pathParts: [parent.code, gradeSegment, fileName],
    subject,
    gradeTitle: info.gradeTitle,
    curriculum: info.curriculum,
    type: subject.type,
    cover: `${subject.raw}-${subject.type.toLowerCase()}`,
  });
};

const examTitle = (fileName) =>
  titleCase(fileName.replace(/\.pdf$/i, '').replace(/_Compressed$/i, ''));

const routeBook = (url) => {
  const rawPath = decodeURI(url.slice(remoteRoot.length));
  const parts = rawPath.split('/').filter(Boolean);
  const [section] = parts;
  const parentCode = parentAliases.get(section);
  if (!parentCode) return false;
  const parent = parents.get(parentCode);

  if (section === 'EUEE') {
    const isRegional = parts.length === 3;
    const fileName = parts.at(-1);
    const groupTitle = isRegional
      ? `${titleCase(parts[1])} Entrance Exams`
      : 'National Entrance Exams';
    const groupCode = isRegional ? `entrance-${clean(parts[1])}` : 'entrance-national';
    const group = parent.child({
      title: groupTitle,
      code: groupCode,
      subtitle: 'EUEE',
      summary: `${groupTitle} collection.`,
      cover: groupCode,
    });
    const yearMatch = fileName.match(/(?:^|_)(20\d{2}|1\d{3})(?:_|$)/);
    const year = yearMatch?.[1] ?? 'Workbooks';
    const yearNode = group.child({
      title: year,
      code: `${groupCode}-${clean(year)}`,
      subtitle: 'Exam Year',
      summary: `${year} entrance exams.`,
      cover: `exam-${year}`,
    });
    addFlatBook({
      node: yearNode,
      owner: groupTitle,
      url,
      pathParts: parts,
      title: examTitle(fileName),
      categories: ['Entrance', year],
      cover: clean(fileName.replace(/\.pdf$/i, '')),
    });
    return true;
  }

  if (section === 'ministry') {
    const [, area = 'aa', year = 'Exams', fileName] = parts;
    const areaTitle = area === 'aa' ? 'Addis Ababa' : titleCase(area);
    const areaNode = parent.child({
      title: areaTitle,
      code: `ministry-${clean(area)}`,
      subtitle: 'Ministry Exams',
      summary: `${areaTitle} ministry exams.`,
      cover: `ministry-${clean(area)}`,
    });
    const yearNode = areaNode.child({
      title: year,
      code: `ministry-${clean(area)}-${clean(year)}`,
      subtitle: 'Exam Year',
      summary: `${year} ${areaTitle} exams.`,
      cover: `exam-${year}`,
    });
    const subject = subjectTitle(fileName);
    addFlatBook({
      node: yearNode,
      owner: 'Ministry of Education',
      url,
      pathParts: parts,
      title: `${subject.subject} Exam Booklet`,
      categories: ['Ministry', areaTitle, year, subject.subject],
      cover: `${subject.raw}-exam`,
    });
    return true;
  }

  if (section === 'university') {
    const [, stream = 'courses', fileName] = parts;
    const streamTitle =
      stream === 'freshman' ? 'Freshman Courses' : `${titleCase(stream)} Courses`;
    const streamNode = parent.child({
      title: streamTitle,
      code: `university-${clean(stream)}`,
      subtitle: 'University',
      summary: `${streamTitle} course modules.`,
      cover: `university-${clean(stream)}`,
    });
    const subject = subjectTitle(fileName);
    addFlatBook({
      node: streamNode,
      owner: 'University Courses',
      url,
      pathParts: parts,
      title: `${subject.subject} Course Module`,
      categories: ['University', streamTitle, subject.subject],
      cover: `${subject.raw}-course`,
    });
    return true;
  }

  if (section === 'kgAddis') {
    addGradeBook({
      parent,
      owner: 'Addis Ababa Education Bureau',
      url,
      parts: parts.slice(1),
      includeKindergarten: true,
    });
    return true;
  }

  addGradeBook({
    parent,
    owner: parent.title,
    url,
    parts: parts.slice(1),
  });
  return true;
};

const orderNodes = (nodes) =>
  [...nodes].sort((a, b) => {
    const gradeA = a.title.match(/^Grade (\d+)$/)?.[1];
    const gradeB = b.title.match(/^Grade (\d+)$/)?.[1];
    if (gradeA && gradeB) return Number(gradeB) - Number(gradeA);
    return a.title.localeCompare(b.title);
  });

const orderBooks = (books) =>
  [...books].sort((a, b) => a.title.localeCompare(b.title));

const tabOrder = new Map(
  [
    'Textbooks',
    "Teacher's Guide",
    'Old Curriculum Textbooks',
    "Old Curriculum Teacher's Guide",
    'Book',
  ].map((title, index) => [title, index]),
);

const orderTabs = (tabs) =>
  [...tabs].sort((a, b) => {
    const orderA = tabOrder.get(a[0]) ?? tabOrder.size;
    const orderB = tabOrder.get(b[0]) ?? tabOrder.size;
    if (orderA !== orderB) return orderA - orderB;
    return a[0].localeCompare(b[0]);
  });

const chapterGroups = {};

const materialToJson = (material) => ({
  id: material.id,
  title: material.title,
  subtitle: material.subtitle,
  url: material.url,
  cover: material.cover,
  chapters: material.chapters,
});

const tabToJson = ([, tab]) => ({
  title: tab.title,
  materials: tab.materials
    .sort((a, b) => a.title.localeCompare(b.title))
    .map(materialToJson),
});

const collectFeeds = (node, feeds) => {
  if (node !== root) {
    const books = orderBooks(node.books.values());
    feeds[urlFor(node.code)] = feed(node.title, [
      ...orderNodes(node.children.values()).map(collectionEntry),
      ...books.map(bookEntry),
    ]);

    for (const book of books) {
      chapterGroups[book.id] = orderTabs(book.tabs.entries()).map(tabToJson);
    }
  }
  for (const child of node.children.values()) collectFeeds(child, feeds);
};

const raw = await fs.readFile(urlsPath, 'utf8');
const urls = [...new Set(raw.split(/\r?\n/).map(normalizeUrl).filter(Boolean))];
let routed = 0;
for (const url of urls) {
  if (routeBook(url)) routed += 1;
}

const hiddenLinks = [
  ['Self', base],
  ['Start', base],
  ['Recent', '/publicdomain/browse/recent.atom'],
  ['Popular', base],
  ['Featured', '/publicdomain/browse/homepage_selection.atom'],
  ['Books', base],
  ['Textbooks', `${base}?cat=library-textbooks`],
  ['Reference', `${base}?cat=library-reference`],
  ['Courses', base],
  ['Library', base],
];

const activeParents = parentConfigs
  .map((config) => parents.get(config.code))
  .filter((node) => node.children.size || node.books.size);

const feeds = {
  [base]: feed(
    'Ethio Digital Library',
    activeParents.map(collectionEntry),
    hiddenLinks
      .map(([title, href]) => ({title, href}))
      .concat(activeParents.map((node) => ({title: node.title, href: urlFor(node.code)}))),
  ),
};

feeds['/publicdomain/browse/homepage_selection.atom'] = feeds[base];
feeds['/publicdomain/browse/recent.atom'] = feed(
  'Recently Added',
  [...urls].slice(-20).map((url) => {
    const rawPath = decodeURI(url.slice(remoteRoot.length));
    const parts = rawPath.split('/').filter(Boolean);
    const fileName = parts.at(-1);
    const subject = subjectTitle(fileName);
    return bookEntry({
      id: `pdf-${clean(`recent-${rawPath}`)}`,
      title: subject.subject,
      code: clean(`recent-${rawPath}`),
      owner: 'Ethio Digital Library',
      defaultUrl: url,
      cover: subject.raw,
      summary: `${subject.subject} from the latest catalog import.`,
      categories: ['Recently Added', subject.subject],
    });
  }),
);

collectFeeds(root, feeds);

for (const name of [
  'Addis Ababa Education Bureau',
  'Digital Library',
  'Ethio Digital Library',
  'Ministry of Education',
  'University Courses',
  ...parentConfigs.map((config) => config.title),
  ...parentConfigs.map((config) => config.subtitle),
]) {
  feeds[`/authors/${clean(name)}.atom`] = feed(name, []);
}

await fs.writeFile(
  outputPath,
  `${JSON.stringify({feeds, chapterGroups}, null, 2)}\n`,
);
console.log(
  `Read ${urls.length} URLs, routed ${routed}, wrote ${Object.keys(feeds).length} feeds and ${Object.keys(chapterGroups).length} chapter groups.`,
);
