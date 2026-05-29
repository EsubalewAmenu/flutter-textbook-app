import fs from 'node:fs/promises';

const outputPath = new URL('../assets/data/local_catalog.json', import.meta.url);
const base = '/publicdomain/browse/top.atom';
const pdf = 'asset://assets/books/sample.pdf';

const clean = (value) =>
  value
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/(^-|-$)/g, '');

const urlFor = (code) => `${base}?cat=${code}`;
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

const collectionEntry = ({
  title,
  subtitle,
  code,
  cover,
  summary,
  categories = [],
}) => ({
  title: {'$t': title},
  id: {'$t': `collection-${code}`},
  author: author(subtitle),
  summary: {'$t': summary},
  category: [{label: 'Collection'}, ...categories.map((label) => ({label}))],
  link: [
    {href: `/collections/${code}`},
    {href: `local-cover:${cover ?? code}`},
    {href: urlFor(code)},
    {href: urlFor(code)},
  ],
});

const bookEntry = ({
  title,
  owner,
  code,
  cover,
  summary,
  categories = [],
}) => ({
  title: {'$t': title},
  id: {'$t': `pdf-${code}`},
  author: author(owner),
  summary: {'$t': summary},
  category: [{label: 'PDF'}, ...categories.map((label) => ({label}))],
  link: [
    {href: `/books/${code}`},
    {href: `local-cover:${cover ?? code}`},
    {href: pdf},
    {href: pdf},
  ],
});

const parents = [
  ['University', 'University Courses', 'Courses', 'university'],
  ['High School', 'Grade 9-12', 'Grade Levels', 'high-school'],
  ['Entrance', 'Grade 12 EUEE', 'Exams', 'entrance'],
  ['Ministry', 'Addis Ababa', 'Exams', 'ministry'],
  ['Addis Ababa City', 'Grade 1-8', 'Grade Levels', 'addis-ababa-city'],
  ['Dire Dawa', 'Grade 1-8', 'Grade Levels', 'dire-dawa'],
  ['Oromia Region', 'Grade 1-8', 'Grade Levels', 'oromia-region'],
  ['Amhara Region', 'Grade 1-8', 'Grade Levels', 'amhara-region'],
  ['Tigray Region', 'Grade 1-8', 'Grade Levels', 'tigray-region'],
  ['Harari Region', 'Grade 1-8', 'Grade Levels', 'harari-region'],
  ['Old Books', 'Archive', 'Books', 'old-books'],
  ['Grammar', 'English Practice', 'Books', 'grammar'],
].map(([title, subtitle, button, code]) => ({title, subtitle, button, code}));

const lowerSubjects = [
  ['Mathematics', ['Textbook', 'Guidebook']],
  ['General Science', ['Textbook', 'Guidebook']],
  ['Social Studies', ['Textbook', 'Guidebook']],
  ['English', ['Textbook', 'Guidebook']],
  ['Amharic', ['Textbook']],
  ['Environmental Science', ['Textbook']],
];

const highSchoolSubjects = [
  ['Mathematics', ['Textbook', 'Guidebook']],
  ['Physics', ['Textbook', 'Guidebook']],
  ['Chemistry', ['Textbook', 'Guidebook']],
  ['Biology', ['Textbook', 'Guidebook']],
  ['English', ['Textbook']],
  ['Civics', ['Textbook']],
];

const universitySubjects = [
  ['Communicative English', ['Course Module']],
  ['Applied Mathematics', ['Course Module']],
  ['General Physics', ['Course Module']],
  ['Entrepreneurship', ['Course Module']],
  ['Computer Skills', ['Course Module']],
];

const examSubjects = [
  ['Mathematics', ['Exam Booklet', 'Answer Key']],
  ['English', ['Exam Booklet']],
  ['Natural Science', ['Exam Booklet']],
  ['Social Science', ['Exam Booklet']],
];

const grammarSubjects = [
  ['English Grammar', ['Practice Book']],
  ['Vocabulary Builder', ['Practice Book']],
  ['Reading Comprehension', ['Practice Book']],
  ['Writing Skills', ['Practice Book']],
];

const curriculumEntries = ({ownerTitle, ownerCode, grades, oldGrades = []}) =>
  grades.flatMap((grade) =>
    ['new', 'old']
      .filter((curriculum) => curriculum === 'new' || oldGrades.includes(grade))
      .map((curriculum) => {
        const label = curriculum === 'new' ? 'New Curriculum' : 'Old Curriculum';
        const code = `${ownerCode}-grade-${grade}-${curriculum}`;
        return collectionEntry({
          title: `Grade ${grade}`,
          subtitle: label,
          code,
          cover: `grade-${grade}-${curriculum}`,
          summary: `${ownerTitle} Grade ${grade} ${label.toLowerCase()} subjects, textbooks, and teacher guides.`,
          categories: [label, `Grade ${grade}`],
        });
      }),
  );

const subjectEntries = ({owner, ownerCode, grade, curriculum, subjects}) => {
  const level = grade ? `Grade ${grade}` : owner;
  const curriculumText = curriculum
    ? `${curriculum === 'new' ? 'New' : 'Old'} Curriculum`
    : '';

  return subjects.flatMap(([subject, types]) =>
    types.map((type) =>
      bookEntry({
        title: `${subject} ${type}`,
        owner,
        code: clean(
          [ownerCode, level, curriculumText, subject, type]
            .filter(Boolean)
            .join(' '),
        ),
        cover: `${clean(subject)}-${clean(type)}`,
        summary: `${level} ${subject} ${type.toLowerCase()} sample PDF for offline download and reading.`,
        categories: [level, subject, type, curriculumText].filter(Boolean),
      }),
    ),
  );
};

const feeds = {};
const hiddenLinks = [
  ['Self', base],
  ['Start', base],
  ['Recent', '/publicdomain/browse/recent.atom'],
  ['Popular', base],
  ['Featured', '/publicdomain/browse/homepage_selection.atom'],
  ['PDF Books', base],
  ['Textbooks', `${base}?cat=library-textbooks`],
  ['Reference', `${base}?cat=library-reference`],
  ['Courses', base],
  ['Library', base],
];

feeds[base] = feed(
  'Ethio Digital Library',
  parents.map((parent) =>
    collectionEntry({
      title: parent.title,
      subtitle: parent.subtitle,
      code: parent.code,
      summary: `${parent.title} section with ${parent.subtitle.toLowerCase()} PDF materials.`,
      categories: [parent.button],
    }),
  ),
  hiddenLinks
    .map(([title, href]) => ({title, href}))
    .concat(parents.map((parent) => ({title: parent.title, href: urlFor(parent.code)}))),
);
feeds['/publicdomain/browse/homepage_selection.atom'] = feeds[base];
feeds['/publicdomain/browse/recent.atom'] = feed('Recently Added PDFs', [
  bookEntry({
    title: 'Grade 8 Mathematics Textbook',
    owner: 'Addis Ababa Education Bureau',
    code: 'recent-grade-8-math-textbook',
    cover: 'math-textbook',
    summary: 'New curriculum mathematics sample PDF for Grade 8.',
    categories: ['Grade 8', 'Mathematics', 'Textbook'],
  }),
  bookEntry({
    title: 'Grade 12 Physics Guidebook',
    owner: 'Ministry of Education',
    code: 'recent-grade-12-physics-guidebook',
    cover: 'physics-guidebook',
    summary: 'Teacher guide sample PDF for Grade 12 Physics.',
    categories: ['Grade 12', 'Physics', 'Guidebook'],
  }),
  bookEntry({
    title: 'English Grammar Practice Book',
    owner: 'Ethio Digital Library',
    code: 'recent-grammar-practice',
    cover: 'grammar-practice',
    summary: 'English grammar practice PDF sample for offline reading.',
    categories: ['Grammar', 'Practice'],
  }),
]);

feeds[urlFor('high-school')] = feed(
  'High School',
  curriculumEntries({
    ownerTitle: 'High School',
    ownerCode: 'high-school',
    grades: [12, 11, 10, 9],
    oldGrades: [12, 11, 10],
  }),
);

for (const grade of [12, 11, 10, 9]) {
  for (const curriculum of ['new', 'old']) {
    if (curriculum === 'old' && grade === 9) continue;
    feeds[urlFor(`high-school-grade-${grade}-${curriculum}`)] = feed(
      `Grade ${grade}`,
      subjectEntries({
        owner: 'Ministry of Education',
        ownerCode: 'high-school',
        grade,
        curriculum,
        subjects: highSchoolSubjects,
      }),
    );
  }
}

const regionalParents = parents.filter((parent) =>
  [
    'addis-ababa-city',
    'dire-dawa',
    'oromia-region',
    'amhara-region',
    'tigray-region',
    'harari-region',
  ].includes(parent.code),
);

for (const region of regionalParents) {
  const oldGrades = region.code === 'harari-region' ? [8, 7] : [8, 7, 6, 5];
  feeds[urlFor(region.code)] = feed(
    region.title,
    curriculumEntries({
      ownerTitle: region.title,
      ownerCode: region.code,
      grades: [8, 7, 6, 5, 4, 3, 2, 1],
      oldGrades,
    }),
  );

  for (const grade of [8, 7, 6, 5, 4, 3, 2, 1]) {
    for (const curriculum of ['new', 'old']) {
      if (curriculum === 'old' && !oldGrades.includes(grade)) continue;
      feeds[urlFor(`${region.code}-grade-${grade}-${curriculum}`)] = feed(
        `Grade ${grade}`,
        subjectEntries({
          owner: region.title,
          ownerCode: region.code,
          grade,
          curriculum,
          subjects: lowerSubjects,
        }),
      );
    }
  }
}

feeds[urlFor('university')] = feed('University', [
  collectionEntry({
    title: 'Freshman Courses',
    subtitle: 'Common Courses',
    code: 'university-freshman',
    summary: 'Freshman course modules and guides.',
    categories: ['Courses'],
  }),
  collectionEntry({
    title: 'Engineering',
    subtitle: 'Course Modules',
    code: 'university-engineering',
    summary: 'Engineering course PDF modules.',
    categories: ['Courses'],
  }),
  collectionEntry({
    title: 'Health Science',
    subtitle: 'Course Modules',
    code: 'university-health-science',
    summary: 'Health science course PDF modules.',
    categories: ['Courses'],
  }),
]);

for (const code of [
  'university-freshman',
  'university-engineering',
  'university-health-science',
]) {
  feeds[urlFor(code)] = feed(
    'University Courses',
    subjectEntries({
      owner: 'University Courses',
      ownerCode: code,
      subjects: universitySubjects,
    }),
  );
}

feeds[urlFor('entrance')] = feed('Entrance', [
  collectionEntry({
    title: 'Grade 12',
    subtitle: 'New Curriculum',
    code: 'entrance-grade-12-new',
    summary: 'Grade 12 entrance exam PDFs for the new curriculum.',
    categories: ['Entrance', 'New Curriculum'],
  }),
  collectionEntry({
    title: 'Grade 12',
    subtitle: 'Old Curriculum',
    code: 'entrance-grade-12-old',
    summary: 'Grade 12 entrance exam archive PDFs for the old curriculum.',
    categories: ['Entrance', 'Old Curriculum'],
  }),
]);
feeds[urlFor('entrance-grade-12-new')] = feed(
  'Grade 12 Entrance',
  subjectEntries({
    owner: 'Entrance Exam Board',
    ownerCode: 'entrance-new',
    grade: 12,
    curriculum: 'new',
    subjects: examSubjects,
  }),
);
feeds[urlFor('entrance-grade-12-old')] = feed(
  'Grade 12 Entrance',
  subjectEntries({
    owner: 'Entrance Exam Board',
    ownerCode: 'entrance-old',
    grade: 12,
    curriculum: 'old',
    subjects: examSubjects,
  }),
);

feeds[urlFor('ministry')] = feed('Ministry', [
  collectionEntry({
    title: 'Grade 12 National Exams',
    subtitle: 'New Curriculum',
    code: 'ministry-grade-12-new',
    summary: 'National exam PDFs and answer keys.',
    categories: ['Exams'],
  }),
  collectionEntry({
    title: 'Grade 8 Regional Exams',
    subtitle: 'New Curriculum',
    code: 'ministry-grade-8-new',
    summary: 'Regional exam PDFs and answer keys.',
    categories: ['Exams'],
  }),
]);
feeds[urlFor('ministry-grade-12-new')] = feed(
  'Grade 12 National Exams',
  subjectEntries({
    owner: 'Ministry of Education',
    ownerCode: 'ministry-grade-12',
    grade: 12,
    curriculum: 'new',
    subjects: examSubjects,
  }),
);
feeds[urlFor('ministry-grade-8-new')] = feed(
  'Grade 8 Regional Exams',
  subjectEntries({
    owner: 'Ministry of Education',
    ownerCode: 'ministry-grade-8',
    grade: 8,
    curriculum: 'new',
    subjects: examSubjects,
  }),
);

feeds[urlFor('old-books')] = feed('Old Books', [
  collectionEntry({
    title: 'Primary Old Curriculum',
    subtitle: 'Grade 1-8',
    code: 'old-books-primary',
    summary: 'Archived primary school books.',
    categories: ['Archive'],
  }),
  collectionEntry({
    title: 'Secondary Old Curriculum',
    subtitle: 'Grade 9-12',
    code: 'old-books-secondary',
    summary: 'Archived secondary school books.',
    categories: ['Archive'],
  }),
]);
feeds[urlFor('old-books-primary')] = feed(
  'Primary Old Curriculum',
  subjectEntries({
    owner: 'Ethio Digital Library Archive',
    ownerCode: 'old-primary',
    grade: 8,
    curriculum: 'old',
    subjects: lowerSubjects,
  }),
);
feeds[urlFor('old-books-secondary')] = feed(
  'Secondary Old Curriculum',
  subjectEntries({
    owner: 'Ethio Digital Library Archive',
    ownerCode: 'old-secondary',
    grade: 12,
    curriculum: 'old',
    subjects: highSchoolSubjects,
  }),
);

feeds[urlFor('grammar')] = feed(
  'Grammar',
  subjectEntries({
    owner: 'Ethio Digital Library',
    ownerCode: 'grammar',
    subjects: grammarSubjects,
  }),
);

for (const name of [
  'Ministry of Education',
  'OpenLeaf Library',
  'Ethio Digital Library',
  'Ethio Digital Library Archive',
  'University Courses',
  'Entrance Exam Board',
  'Addis Ababa Education Bureau',
  ...parents.map((parent) => parent.title),
]) {
  feeds[`/authors/${clean(name)}.atom`] = feed(name, []);
}

await fs.writeFile(outputPath, `${JSON.stringify({feeds}, null, 2)}\n`);
console.log(`Wrote ${Object.keys(feeds).length} feeds to ${outputPath.pathname}`);
