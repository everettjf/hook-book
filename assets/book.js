function matches(text, query) {
  return query.toLowerCase().trim().split(/\s+/).every(term => text.toLowerCase().includes(term));
}

function startBook(data) {
  const sidebar = document.querySelector('.sidebar');
  const wide = matchMedia('(min-width: 820px)');
  const sizeNavigation = () => { sidebar.open = wide.matches; };
  sizeNavigation();
  wide.addEventListener('change', sizeNavigation);

  const queryInput = document.querySelector('#site-query');
  const results = document.querySelector('#search-results');
  if (results) {
    const query = new URLSearchParams(location.search).get('q') || '';
    queryInput.value = query;
    const found = query.trim() ? data.pages.filter(page => matches(page.text, query)) : [];
    if (query.trim()) {
      document.querySelector('#search-count').textContent =
        `${found.length} matching ${found.length === 1 ? 'page' : 'pages'}`;
    }
    for (const page of found) {
      const item = document.createElement('li');
      const link = document.createElement('a');
      link.href = page.href;
      link.textContent = page.title;
      const snippet = document.createElement('p');
      const term = query.trim().toLowerCase().split(/\s+/)[0];
      const position = page.text.toLowerCase().indexOf(term);
      const first = Math.max(0, position - 55);
      snippet.textContent = (first ? '…' : '') + page.text.slice(first, first + 155) +
        (first + 155 < page.text.length ? '…' : '');
      item.append(link, snippet);
      results.append(item);
    }
  }

  const filters = document.querySelector('#atlas-controls');
  if (!filters) return;
  filters.hidden = false;
  const cards = [...document.querySelectorAll('[data-technique]')];
  const selectFields = [...filters.querySelectorAll('select')];
  const count = document.querySelector('#atlas-count');
  const query = document.querySelector('#atlas-query');
  const entries = new Map(data.techniques.map(entry => [entry.id, entry]));
  const refresh = () => {
    let visible = 0;
    for (const card of cards) {
      const entry = entries.get(card.dataset.technique);
      card.hidden = !matches(Object.values(entry).flat().join(' '), query.value) ||
        selectFields.some(field => field.value && entry[field.dataset.field] !== field.value);
      if (!card.hidden) visible++;
    }
    count.textContent = `${visible} ${visible === 1 ? 'technique' : 'techniques'}`;
  };
  filters.addEventListener('input', refresh);
  filters.addEventListener('reset', () => setTimeout(refresh));
  filters.addEventListener('submit', event => { event.preventDefault(); refresh(); });
  refresh();
}
