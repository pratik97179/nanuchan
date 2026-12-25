/* The pages: the book of what you did together. */
const BOOK = (() => {
const { G, E, S, P, R, B, solid, lin, radi, grain, r, oval, many, clip, NIGHT } = KIT, { HAND: T, slab, W, H } = HOUSE, w = WID, WINE = '#8E2C48', L = 'start';
const paper = (x, y, ww, h, c = '#F8ECD4') => B(8, R(x + 8, y + 12, ww, h, '#1E1330', 'opacity=".6"')) + solid(slab(x, y, ww, h, 16, 3), c, { line: DK, w: 3.4, blur: 10, dark: .22 }), dim = R(0, 0, W, H, '#1E1440', 'opacity=".72"');
/* An open notebook: today on the left, the drawings you made on the right. */
const album = () => { const B0 = NOW.book ?? { title: '', lines: [], drawings: [] }; let a = dim + paper(40, 22, 806, 736) + paper(842, 22, 806, 736, '#FBF1DC') + many(9, i => S(`M832 ${70 + i * 80}q12 -12 24 0`, DK, 9) + S(`M832 ${70 + i * 80}q12 -12 24 0`, '#E0B355', 4));
  a += T(90, 104, B0.title, 58, WINE, L) + B0.lines.slice(-9).map(([time, text, me], i) => E(106, 164 + i * 62, 9, 9, me === null ? '#C9A574' : me ? w.CORAL : w.TEAL, `stroke="${DK}" stroke-width="2.6"`) + T(132, 176 + i * 62, time, 28, '#A07A5E', L) + T(248, 176 + i * 62, text, 36, DK, L)).join('') + (B0.lines.length ? '' : T(443, 400, 'Nothing yet today.', 40, '#A07A5E'));
  a += T(892, 104, 'What we made', 58, '#2F6480', L) + B0.drawings.slice(-4).map((n, i) => G(`translate(${1050 + (i % 2) * 372} ${270 + Math.floor(i / 2) * 270}) rotate(${[-3, 2, 2.5, -2][i]}) scale(.62)`, use('motif:' + n))).join('') + (B0.drawings.length ? '' : T(1245, 400, 'The easel is waiting.', 40, '#A07A5E')); return a; };
return { book: album };
})();
const PAGE = { was: '', art: '' };
Object.assign(ART, { 'page:book': () => BOOK.book() });
const openPage = name => { S.page = { name, from: CLOCK.t }; PAGE.n = (PAGE.n ?? 0) + 1; ART['page:' + PAGE.n] = () => BOOK[name](); }, closePage = () => { if (S.page && !S.page.till) S.page.till = CLOCK.t; };
const pageArt = t => { const p = S.page; if (!p) return ''; const u = EASE.o(cl((t - p.from) / .3)) * (p.till ? 1 - EASE.i(cl((t - p.till) / .2)) : 1); if (p.till && t > p.till + .2) { S.page = null; return ''; } return `<g opacity="${r2(u)}">${use('page:' + PAGE.n, 0, (1 - u) * 60)}</g>`; }, pageFinger = (x, y, down) => { if (!down && CLOCK.t - S.page.from > .35) closePage(); };
