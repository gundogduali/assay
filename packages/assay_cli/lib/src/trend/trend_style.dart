/// The style sheet of the trend page: its whole look, in the page itself.
///
/// It takes the colours and the fonts of the metric page, light and dark
/// as the reader's system is set, and no other file. The charts scale to
/// the width of their box, a table scrolls inside its own, so that a
/// narrow window scrolls no page sideways, and a line, a threshold and an
/// event are told apart by their strokes and their marks, so that colour
/// is never the only sign of one.
library;

import 'package:assay_cli/src/reporters/html_style.dart';

/// The rules of the style sheet: the colours and fonts of the metric page
/// and the rules of the trend page that use them.
const trendStyle = '$htmlColourTokens$_rules';

const _rules = '''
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
h2 { font-size: 19px; font-weight: 650; margin: 40px 0 14px; }
h3 {
  font-size: 12px;
  font-weight: 600;
  letter-spacing: 0.04em;
  text-transform: uppercase;
  color: var(--muted);
}
code { font-family: var(--mono); font-size: 0.87em; }
.meta {
  display: flex;
  flex-wrap: wrap;
  gap: 4px 20px;
  margin: 8px 0 0;
  padding: 0;
  list-style: none;
  color: var(--muted);
}
.meta b, .last b { color: var(--text); font-weight: 600; }
.last { margin: 6px 0 0; color: var(--muted); overflow-wrap: anywhere; }
.meta li { overflow-wrap: anywhere; }
.cards {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(min(220px, 100%), 1fr));
  gap: 12px;
  margin: 28px 0 0;
}
.card {
  display: flex;
  flex-direction: column;
  gap: 4px;
  min-width: 0;
  padding: 14px 16px;
  background: var(--surface);
  border: 1px solid var(--line);
  border-radius: 10px;
}
.card .top { display: flex; flex-wrap: wrap; align-items: baseline; gap: 4px 10px; }
.card .value {
  font-size: 26px;
  font-weight: 650;
  line-height: 1.15;
  font-variant-numeric: tabular-nums;
}
.card .change { font-size: 14px; font-weight: 600; color: var(--muted); }
.card .where { margin: 0; font-size: 13px; color: var(--muted); }
.legend {
  display: flex;
  flex-wrap: wrap;
  gap: 6px 22px;
  margin: 16px 0 0;
  font-size: 13px;
  color: var(--muted);
}
.legend > span { display: inline-flex; align-items: center; gap: 8px; }
.key { display: inline-block; width: 22px; border-top: 2px solid var(--accent); }
.key.threshold { border-top: 2px dashed var(--muted); }
.key.event { width: auto; border: 0; color: var(--over-text); }
.chart-grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(min(340px, 100%), 1fr));
  gap: 14px;
}
figure.chart {
  min-width: 0;
  margin: 0;
  padding: 14px 16px 10px;
  background: var(--surface);
  border: 1px solid var(--line);
  border-radius: 10px;
}
figure.chart figcaption { font-size: 14px; font-weight: 600; }
figure.chart figcaption small {
  display: block;
  font-size: 12px;
  font-weight: 400;
  color: var(--muted);
}
figure.chart svg { display: block; width: 100%; height: auto; margin: 8px 0 0; }
figure.chart .empty { margin: 8px 0 0; font-size: 14px; color: var(--muted); }
svg .grid { stroke: var(--line); stroke-width: 1; }
svg text { fill: var(--muted); font: 10px var(--sans); }
svg .tick { font-variant-numeric: tabular-nums; }
svg .line {
  fill: none;
  stroke: var(--accent);
  stroke-width: 2;
  stroke-linejoin: round;
  stroke-linecap: round;
}
svg .dot { fill: var(--accent); stroke: var(--surface); stroke-width: 1; }
svg .threshold {
  fill: none;
  stroke: var(--muted);
  stroke-width: 1.5;
  stroke-dasharray: 5 4;
}
svg .event line { stroke: var(--over-text); stroke-width: 1; stroke-dasharray: 2 3; }
svg .event path { fill: var(--over-text); }
section.table { margin: 0; }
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
  min-width: 6em;
  background: var(--raised);
  border-bottom: 1px solid var(--strong);
  font-size: 13px;
  font-weight: 600;
  vertical-align: bottom;
  white-space: normal;
}
td { border-bottom: 1px solid var(--line); font-size: 14px; }
td.sentence { min-width: 20em; white-space: normal; overflow-wrap: anywhere; }
tbody tr:last-child td { border-bottom: 0; }
tbody tr:hover td { background: var(--raised); }
.n { text-align: right; font-variant-numeric: tabular-nums; }
td.fail { background: var(--over-bg); color: var(--over-text); font-weight: 600; }
td.gap { color: var(--muted); }
.empty { margin: 0; color: var(--muted); }
footer {
  margin: 48px 0 0;
  padding-top: 20px;
  border-top: 1px solid var(--line);
  color: var(--muted);
  font-size: 14px;
}
footer h2 { margin: 24px 0 0; font-size: 16px; color: var(--text); }
footer h2:first-child { margin-top: 0; }
footer dl { display: grid; gap: 10px; margin: 14px 0 0; }
footer dt { color: var(--text); font-weight: 600; }
footer dd { margin: 2px 0 0; }
footer p { margin: 12px 0 0; }
@media (max-width: 600px) {
  main { padding: 20px 16px 40px; }
  h1 { font-size: 22px; }
  h2 { margin: 32px 0 12px; }
  .cards { grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 10px; }
  .card { padding: 12px; }
  .card .value { font-size: 22px; }
  th, td { padding: 6px 10px; }
  figure.chart { padding: 12px 12px 8px; }
}
''';
