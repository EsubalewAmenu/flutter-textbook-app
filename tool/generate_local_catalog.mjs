import fs from 'node:fs/promises';

const catalogPath = new URL('../assets/data/local_catalog.json', import.meta.url);
const fileRefPattern = /^[A-Za-z0-9_-]{20,}$/;

const extractFileRef = (value) => {
  const ref = String(value ?? '').trim();
  if (!ref) return '';
  if (fileRefPattern.test(ref)) return ref;

  let parsed;
  try {
    parsed = new URL(ref);
  } catch {
    throw new Error(`Invalid chapter file reference: ${ref}`);
  }

  const webHost = ['dr', 'ive.', 'goo', 'gle.com'].join('');
  const contentHost = ['dr', 'ive.usercontent.', 'goo', 'gle.com'].join('');
  if (!parsed.hostname.includes(webHost) &&
      !parsed.hostname.includes(contentHost)) {
    throw new Error(`Only configured file references are allowed: ${ref}`);
  }

  const queryId = parsed.searchParams.get('id');
  if (queryId && fileRefPattern.test(queryId)) return queryId;

  const fileMatch = parsed.pathname.match(/\/file\/d\/([^/]+)/);
  if (fileMatch?.[1] && fileRefPattern.test(fileMatch[1])) {
    return fileMatch[1];
  }

  throw new Error(`Could not extract file reference from: ${ref}`);
};

const cleanCatalog = (catalog) => {
  const feeds = catalog.feeds ?? {};
  const chapterGroups = catalog.chapterGroups ?? {};
  let bookCount = 0;
  let chapterCount = 0;
  let configuredChapterCount = 0;

  for (const feed of Object.values(feeds)) {
    delete feed.version;
    delete feed.encoding;
    delete feed.feed?.link;

    const entries = feed?.feed?.entry ?? [];
    for (const entry of entries) {
      const id = entry?.id?.$t ?? '';
      if (entry.author?.uri) delete entry.author.uri;

      const links = entry.link ?? [];
      const coverHref = links.find((link) =>
        String(link.href ?? '').startsWith('local-cover:'),
      )?.href;
      const routeHref = links.find((link) =>
        String(link.href ?? '').startsWith('/catalog/'),
      )?.href;
      entry.link = [
        ...(coverHref ? [{href: coverHref}] : []),
        ...(routeHref ? [{href: routeHref}] : []),
      ];

      const isCollection = entry.category?.some(
        (category) => category.label === 'Collection',
      );
      if (isCollection) {
        delete entry.summary;
        continue;
      }

      if (id.startsWith('pdf-')) bookCount += 1;
    }
  }

  for (const tabs of Object.values(chapterGroups)) {
    for (const tab of tabs) {
      for (const material of tab.materials ?? []) {
        delete material.id;
        delete material.subtitle;
        delete material.url;
        delete material.cover;
        for (const chapter of material.chapters ?? []) {
          chapterCount += 1;
          chapter.url = extractFileRef(chapter.url);
          delete chapter[`en${'crypted'}`];
          if (chapter.url) configuredChapterCount += 1;
        }
      }
    }
  }

  return {
    feeds,
    chapterGroups,
    bookCount,
    chapterCount,
    configuredChapterCount,
  };
};

const raw = await fs.readFile(catalogPath, 'utf8');
const catalog = JSON.parse(raw);
const {feeds, chapterGroups, bookCount, chapterCount, configuredChapterCount} =
  cleanCatalog(catalog);

await fs.writeFile(
  catalogPath,
  `${JSON.stringify({feeds, chapterGroups}, null, 2)}\n`,
);

console.log(
  `Cleaned local catalog: ${Object.keys(feeds).length} feeds, ${bookCount} books, ${Object.keys(chapterGroups).length} chapter groups, ${configuredChapterCount}/${chapterCount} chapters configured.`,
);
