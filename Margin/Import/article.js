// Finds the article on a page: the container holding the most real paragraph text.
(() => {
  const junk = /\b(comment|footer|sidebar|related|promo|advert|share|social|newsletter|subscribe|cookie|breadcrumb|recirc|caption|byline)/i;
  const skip = 'nav,aside,footer,header,form,button,figure,figcaption,script,style,noscript,iframe,svg,dialog,[aria-hidden="true"],[role="navigation"],[role="complementary"],[role="dialog"]';
  const clean = s => s.replace(/\s+/g, ' ').trim();
  const visible = e => e.getClientRects().length > 0;
  const textOf = e => {
    const c = e.cloneNode(true);
    c.querySelectorAll('script,style,sup.reference,.mw-editsection,button,svg').forEach(x => x.remove());
    return clean(c.textContent || '');
  };
  const linky = e => {
    const all = clean(e.textContent || '').length || 1;
    let n = 0;
    e.querySelectorAll('a').forEach(a => n += clean(a.textContent || '').length);
    return n / all;
  };
  const isJunk = (e, root) => {
    for (let n = e; n && n !== root; n = n.parentElement) {
      if (n.matches(skip) || junk.test((n.id || '') + ' ' + (typeof n.className === 'string' ? n.className : ''))) return true;
    }
    return false;
  };
  const scores = new Map();
  document.querySelectorAll('p').forEach(p => {
    if (!visible(p) || isJunk(p, document.body)) return;
    const n = clean(p.textContent || '').length;
    if (n < 40 || linky(p) > 0.6) return;
    let e = p.parentElement, w = 1;
    for (let i = 0; i < 4 && e && e !== document.documentElement; i++, e = e.parentElement, w *= 0.8) scores.set(e, (scores.get(e) || 0) + n * w);
  });
  let root = null, best = 0;
  scores.forEach((s, e) => { if (s > best) { best = s; root = e; } });
  // Some sites split one article over sibling blocks; climb while that adds real text.
  while (root && root.parentElement && (scores.get(root.parentElement) || 0) > best * 0.95) { root = root.parentElement; best = scores.get(root); }
  const out = [], seen = new Set();
  if (root) root.querySelectorAll('p,h2,h3,h4,li,blockquote').forEach(e => {
    if (!visible(e) || isJunk(e, root) || e.querySelector('p,li')) return;
    const heading = /^H/.test(e.tagName), text = textOf(e);
    if (!text || seen.has(text) || (!heading && linky(e) > 0.7)) return;
    if (e.tagName === 'LI' && text.length < 25) return;
    seen.add(text);
    out.push({ text, heading });
  });
  // Nobody wants a bibliography read aloud.
  const tail = /^(references|citations|notes|footnotes|see also|further reading|external links|bibliography|works cited|sources)$/i;
  const end = out.findIndex((b, i) => i > 3 && b.heading && tail.test(b.text.replace(/^[\d.\s]+/, '')));
  if (end > 0) out.length = end;
  while (out.length && out[out.length - 1].heading) out.pop();
  const meta = document.querySelector('meta[property="og:title"]');
  const h1 = [...document.querySelectorAll('h1')].find(visible);
  return { title: clean((h1 && h1.textContent) || (meta && meta.content) || document.title || ''), blocks: out };
})()
