/// The style sheet of the HTML metric report: its whole look, in the page
/// itself.
///
/// It uses the fonts of the system and no other file. Two colour schemes,
/// light and dark, follow the setting of the reader's system. A table
/// scrolls inside its own box, so that a narrow window scrolls no page
/// sideways, and a value over its limit carries a mark and its limit as
/// text, so that its colour is never the only sign of it.
library;

/// The rules of the style sheet: the colours and fonts of [htmlColourTokens]
/// and the rules that use them.
const htmlStyle = '$htmlColourTokens$_rules';

/// The colours and the fonts of assay's pages, as custom properties of the
/// root, in a light scheme and in a dark one that follows the setting of
/// the reader's system. The trend page takes them as well, so that the two
/// pages look alike.
const htmlColourTokens = '''
:root {
  color-scheme: light dark;
  --bg: #f6f6f3;
  --surface: #ffffff;
  --raised: #f0f0ec;
  --text: #1b1d1f;
  --muted: #5b6066;
  --line: #e3e3de;
  --strong: #c9c9c2;
  --accent: #1c5aa3;
  --over-bg: #fde6cf;
  --over-text: #7a2e00;
  --quiet-bg: #ebebe7;
  --quiet-text: #464b51;
  --sans: system-ui, -apple-system, "Segoe UI", Roboto, "Helvetica Neue",
    Arial, sans-serif;
  --mono: ui-monospace, SFMono-Regular, Menlo, Consolas, "Liberation Mono",
    monospace;
}
@media (prefers-color-scheme: dark) {
  :root {
    --bg: #121416;
    --surface: #1a1d20;
    --raised: #22262a;
    --text: #e4e6e8;
    --muted: #a0a6ad;
    --line: #2b2f34;
    --strong: #3d434a;
    --accent: #8cb9f2;
    --over-bg: #4b2b10;
    --over-text: #ffcc9e;
    --quiet-bg: #2c3136;
    --quiet-text: #c6cbd1;
  }
}
''';

/// The rules of the metric report that use [htmlColourTokens].
const _rules = r'''
* { box-sizing: border-box; }
html { -webkit-text-size-adjust: 100%; text-size-adjust: 100%; }
body {
  margin: 0;
  background: var(--bg);
  color: var(--text);
  font: 15px/1.5 var(--sans);
}
main { max-width: 1240px; margin: 0 auto; padding: 32px 20px 56px; }
h1, h2, h3 { line-height: 1.25; margin: 0; }
h1 { font-size: 26px; font-weight: 650; letter-spacing: -0.01em; }
h2 { font-size: 19px; font-weight: 650; }
h3 {
  font-size: 12px;
  font-weight: 600;
  letter-spacing: 0.04em;
  text-transform: uppercase;
  color: var(--muted);
}
a { color: var(--accent); }
code, .path { font-family: var(--mono); font-size: 0.87em; }
.meta {
  display: flex;
  flex-wrap: wrap;
  gap: 4px 20px;
  margin: 8px 0 0;
  padding: 0;
  list-style: none;
  color: var(--muted);
}
.meta b { color: var(--text); font-weight: 600; }
.errors {
  margin: 24px 0 0;
  padding: 14px 18px;
  border: 1px solid var(--over-text);
  border-radius: 8px;
  background: var(--over-bg);
  color: var(--over-text);
}
.errors ul { margin: 8px 0 0; padding-left: 20px; }
.errors li { overflow-wrap: anywhere; }
.cards {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(min(300px, 100%), 1fr));
  gap: 14px;
  margin: 28px 0 0;
}
.card {
  display: flex;
  flex-direction: column;
  gap: 6px;
  min-width: 0;
  padding: 16px 18px;
  background: var(--surface);
  border: 1px solid var(--line);
  border-radius: 10px;
}
.card .title {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  gap: 8px;
}
.card .limit-of {
  flex: none;
  font-size: 12px;
  color: var(--muted);
  font-variant-numeric: tabular-nums;
}
.card .top { display: flex; align-items: baseline; gap: 8px; }
.card .value {
  font-size: 30px;
  font-weight: 650;
  line-height: 1.1;
  font-variant-numeric: tabular-nums;
}
.card .of, .card .label { color: var(--muted); font-size: 13px; }
.card .where { margin: 0; font-size: 14px; overflow-wrap: break-word; }
.card .where .path { display: block; color: var(--muted); }
.card dl {
  display: flex;
  flex-wrap: wrap;
  gap: 4px 18px;
  margin: auto 0 0;
  padding-top: 10px;
  border-top: 1px solid var(--line);
  font-size: 13px;
}
.card dt { color: var(--muted); }
.card dd { margin: 0; font-weight: 600; font-variant-numeric: tabular-nums; }
.card .excluded { margin: 0; font-size: 12px; color: var(--muted); }
.card .excluded code { white-space: nowrap; }
nav.jump {
  position: sticky;
  top: 0;
  z-index: 2;
  display: flex;
  gap: 6px;
  margin: 32px -20px 0;
  padding: 10px 20px;
  overflow-x: auto;
  background: var(--bg);
  border-bottom: 1px solid var(--line);
}
nav.jump a {
  flex: none;
  padding: 4px 12px;
  border: 1px solid var(--strong);
  border-radius: 999px;
  color: var(--text);
  text-decoration: none;
  font-size: 14px;
}
nav.jump a:hover, nav.jump a:focus-visible { border-color: var(--accent); }
nav.jump span { color: var(--muted); font-variant-numeric: tabular-nums; }
.legend {
  display: flex;
  flex-wrap: wrap;
  gap: 6px 22px;
  margin: 16px 0 0;
  font-size: 13px;
  color: var(--muted);
}
.legend > span { display: inline-flex; align-items: baseline; gap: 8px; }
section.table { margin: 36px 0 0; scroll-margin-top: 64px; }
.bar {
  display: flex;
  flex-wrap: wrap;
  align-items: baseline;
  justify-content: space-between;
  gap: 8px 16px;
  margin: 0 0 12px;
}
.bar p { margin: 0; color: var(--muted); font-size: 13px; }
.tools { display: flex; flex-wrap: wrap; align-items: center; gap: 8px 14px; }
[hidden] { display: none !important; }
.tools input {
  width: 260px;
  max-width: 100%;
  padding: 6px 10px;
  font: inherit;
  font-size: 14px;
  color: var(--text);
  background: var(--surface);
  border: 1px solid var(--strong);
  border-radius: 6px;
}
.tools input:focus { outline: 2px solid var(--accent); outline-offset: 1px; }
.tools output { color: var(--muted); font-size: 13px; }
.box {
  max-height: 75vh;
  overflow: auto;
  background: var(--surface);
  border: 1px solid var(--line);
  border-radius: 8px;
}
table { width: 100%; border-collapse: separate; border-spacing: 0; }
th, td { padding: 7px 14px; text-align: left; white-space: nowrap; }
th {
  position: sticky;
  top: 0;
  z-index: 1;
  background: var(--raised);
  border-bottom: 1px solid var(--strong);
  font-size: 13px;
  font-weight: 600;
  vertical-align: bottom;
}
th small { display: block; font-weight: 400; color: var(--muted); }
th button {
  all: unset;
  cursor: pointer;
}
th button:focus-visible {
  outline: 2px solid var(--accent);
  outline-offset: 3px;
}
th button::after { content: " \2195"; color: var(--strong); }
th[aria-sort] button::after { color: var(--accent); }
th[aria-sort="ascending"] button::after { content: " \2191"; }
th[aria-sort="descending"] button::after { content: " \2193"; }
td { border-bottom: 1px solid var(--line); font-size: 14px; }
td:first-child {
  min-width: 12em;
  max-width: 26em;
  white-space: normal;
  overflow-wrap: break-word;
}
tbody tr:last-child td { border-bottom: 0; }
tbody tr:hover td { background: var(--raised); }
.n { text-align: right; font-variant-numeric: tabular-nums; }
td.path .line { color: var(--muted); }
td.over { background: var(--over-bg); color: var(--over-text); font-weight: 600; }
td.quiet { background: var(--quiet-bg); color: var(--quiet-text); }
.mark { margin-right: 4px; }
.sample {
  padding: 1px 8px;
  border-radius: 4px;
  font-weight: 600;
  font-variant-numeric: tabular-nums;
  white-space: nowrap;
}
.sample.over { background: var(--over-bg); color: var(--over-text); }
.sample.quiet { background: var(--quiet-bg); color: var(--quiet-text); }
.sample .tag { color: inherit; }
.limit { font-weight: 400; }
.tag {
  display: inline-block;
  margin-left: 6px;
  padding: 0 6px;
  border: 1px solid currentColor;
  border-radius: 4px;
  font-size: 11px;
  font-weight: 500;
  line-height: 1.5;
  color: var(--muted);
}
td.over .tag, td.quiet .tag { color: inherit; }
.empty { margin: 0; color: var(--muted); }
.unmeasured { margin: 12px 0 0; padding-left: 20px; }
.unmeasured li { margin: 6px 0; overflow-wrap: anywhere; }
.unmeasured ul { margin: 4px 0 0; padding-left: 18px; color: var(--muted); }
footer {
  margin: 48px 0 0;
  padding-top: 20px;
  border-top: 1px solid var(--line);
  color: var(--muted);
  font-size: 14px;
}
footer dl { display: grid; gap: 10px; margin: 14px 0 0; }
footer dt { color: var(--text); font-weight: 600; }
footer dd { margin: 2px 0 0; }
footer p { margin: 16px 0 0; }
.hidden-text {
  position: absolute;
  width: 1px;
  height: 1px;
  overflow: hidden;
  clip: rect(0 0 0 0);
  white-space: nowrap;
}
@media (max-width: 600px) {
  main { padding: 20px 16px 40px; }
  nav.jump { margin: 24px -16px 0; padding: 8px 16px; }
  h1 { font-size: 22px; }
  th, td { padding: 6px 10px; }
  td:first-child { min-width: 9em; max-width: 13em; }
}
''';
