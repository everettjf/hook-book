function searchBook(pages, query, results) {
  const normalized = query.toLowerCase().trim().replace(/\s+/g, ' ');
  if (!normalized) return;
  const terms = normalized.split(' ');
  const found = [];

  for (const page of pages) {
    const title = page.title.toLowerCase();
    const sections = page.sections.map(section => ({
      ...section,
      headingText: section.heading.toLowerCase(),
      bodyText: section.text.toLowerCase(),
    }));
    const fullText = [title, ...sections.flatMap(section => [section.headingText, section.bodyText])].join(' ');
    if (!terms.every(term => fullText.includes(term))) continue;

    let bestSection;
    let bestScore = 0;
    for (const section of sections) {
      const sectionText = section.headingText + ' ' + section.bodyText;
      const matchedTerms = terms.filter(term => sectionText.includes(term)).length;
      const score = matchedTerms + 4 * Number(matchedTerms === terms.length) +
        3 * Number(section.headingText.includes(normalized)) + 2 * Number(section.bodyText.includes(normalized));
      if (score > bestScore) {
        bestSection = section;
        bestScore = score;
      }
    }
    found.push({ page, section: bestSection, score: bestScore + 12 * Number(title.includes(normalized)) });
  }
  found.sort((first, second) => second.score - first.score);

  document.querySelector('#search-count').textContent =
    `${found.length} matching ${found.length === 1 ? 'page' : 'pages'}`;
  for (const { page, section } of found) {
    const item = document.createElement('li');
    const link = document.createElement('a');
    link.href = page.href + (section?.anchor ? '#' + section.anchor : '');
    link.textContent = page.title;
    item.append(link);

    if (section?.heading) {
      const heading = document.createElement('p');
      heading.className = 'search-section';
      heading.textContent = section.heading;
      item.append(heading);
    }
    if (section?.text) {
      const snippet = document.createElement('p');
      const phrasePosition = section.bodyText.indexOf(normalized);
      const termPositions = terms.map(term => section.bodyText.indexOf(term)).filter(position => position >= 0);
      const position = phrasePosition >= 0 ? phrasePosition : Math.min(...termPositions);
      const first = Number.isFinite(position) ? Math.max(0, position - 55) : 0;
      const last = Math.max(first + 155, first + normalized.length + 55);
      snippet.textContent = (first ? '…' : '') + section.text.slice(first, last) +
        (last < section.text.length ? '…' : '');
      item.append(snippet);
    }
    results.append(item);
  }
}

function startBook() {
  const sidebar = document.querySelector('.sidebar');
  const wide = matchMedia('(min-width: 820px)');
  const sizeNavigation = () => { sidebar.open = wide.matches; };
  sizeNavigation();
  wide.addEventListener('change', sizeNavigation);

  const results = document.querySelector('#search-results');
  if (results) {
    const query = new URLSearchParams(location.search).get('q') || '';
    document.querySelector('#site-query').value = query;
    searchBook(bookSearchPages, query, results);
  }

  const filters = document.querySelector('#atlas-controls');
  if (filters) startAtlas(filters);
}

function startAtlas(filters) {
  const entries = new Map(bookAtlasEntries.map(entry => [entry.id, entry]));
  const cards = [...document.querySelectorAll('[data-technique]')].map(card => {
    const entry = entries.get(card.dataset.technique);
    return { card, entry, text: Object.values(entry).flat().join(' ').toLowerCase() };
  });
  const fields = [...filters.querySelectorAll('select[data-field]')];
  const count = document.querySelector('#atlas-count');
  const query = document.querySelector('#atlas-query');

  function refresh() {
    const terms = query.value.toLowerCase().trim().split(/\s+/);
    const counts = new Map(fields.map(field => [field, new Map()]));
    let visible = 0;
    for (const { card, entry, text } of cards) {
      const passesQuery = terms.every(term => text.includes(term));
      const mismatches = fields.filter(field => field.value && entry[field.name] !== field.value);
      card.hidden = !passesQuery || mismatches.length > 0;
      if (!card.hidden) visible++;

      if (!passesQuery || mismatches.length > 1) continue;
      // Count the options available if the user changes just this filter.
      for (const field of mismatches.length ? mismatches : fields) {
        const options = counts.get(field);
        const value = entry[field.name];
        options.set(value, (options.get(value) || 0) + 1);
        options.set('', (options.get('') || 0) + 1);
      }
    }
    for (const field of fields) {
      const options = counts.get(field);
      for (const option of field.options) {
        option.textContent = `${option.value || 'Any'} (${options.get(option.value) || 0})`;
      }
    }
    count.textContent = `${visible} ${visible === 1 ? 'technique' : 'techniques'}`;
  }

  function readFilters() {
    const params = new URLSearchParams(location.search);
    query.value = params.get(query.name) || '';
    for (const field of fields) {
      field.value = params.get(field.name) || '';
      if (field.selectedIndex < 0) field.value = '';
    }
    refresh();
  }

  function updateFilters() {
    const url = new URL(location.href);
    for (const control of [query, ...fields]) {
      const value = control.value.trim();
      if (value) {
        url.searchParams.set(control.name, value);
      } else {
        url.searchParams.delete(control.name);
      }
    }
    if (url.href !== location.href) history.replaceState(history.state, '', url);
    refresh();
  }

  filters.addEventListener('input', updateFilters);
  filters.addEventListener('reset', event => {
    event.preventDefault();
    query.value = '';
    for (const field of fields) field.value = '';
    updateFilters();
  });
  filters.addEventListener('submit', event => {
    event.preventDefault();
    updateFilters();
  });
  window.addEventListener('popstate', readFilters);
  filters.hidden = false;
  readFilters();
}

startBook();
