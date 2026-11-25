/// The script of the HTML metric report: it sorts and filters the tables,
/// and does nothing else.
///
/// It reads the values from the block of data in the page, never from the
/// cells, and moves the rows the markup already holds: every row carries
/// the index of its function, class or file in that data (see the data of
/// the report, `htmlData`). Without it the
/// tables stand as written, the worst first, and only sorting and filtering
/// are lost: the field to filter with is hidden until the script shows it,
/// and the order the tables open in is named all the same.
library;

/// The text of the script.
const htmlScript = '''
(function () {
  "use strict";
  var source = document.getElementById("assay-data");
  if (!source) return;
  var data = JSON.parse(source.textContent);

  // The key of a row in the column [name] of [table]: the place of a
  // function or a class, and the path of a file, are in the order of the
  // rows of the data.
  function keysOf(table, name) {
    if (name === "place" || name === "path") {
      return table.rows.map(function (row, i) { return i; });
    }
    var column = table.columns.indexOf(name);
    return table.rows.map(function (row) { return row[column]; });
  }
  function compare(a, b) { return a < b ? -1 : a > b ? 1 : 0; }

  function setUp(section) {
    var table = section.querySelector("table");
    var input = section.querySelector(".tools input");
    if (!table || !input) return;
    var list = data[table.dataset.table];
    var body = table.tBodies[0];
    var rows = [];
    Array.prototype.forEach.call(body.rows, function (tr) {
      rows[Number(tr.dataset.i)] = tr;
    });
    var order = Array.prototype.map.call(body.rows, function (tr) {
      return Number(tr.dataset.i);
    });
    var file = list.columns.indexOf("file");
    var named = list.columns.indexOf("name");
    var texts = list.rows.map(function (row) {
      var name = named < 0 ? "" : " " + row[named];
      return (data.paths[row[file]] + name).toLowerCase();
    });
    var output = section.querySelector(".tools output");
    var state = output.querySelector(".state");
    var shown = output.querySelector(".shown");
    var heads = Array.prototype.slice.call(table.tHead.rows[0].cells);
    var cache = {};
    var current = null;
    var direction = 0;

    function sortBy(th) {
      var name = th.dataset.key;
      var numeric = th.dataset.type === "num";
      direction = current === th ? -direction : numeric ? -1 : 1;
      current = th;
      var values = cache[name] || (cache[name] = keysOf(list, name));
      // A missing value, of a file whose coverage is not measured or that
      // has no coverable line, comes after every other in either order.
      order.sort(function (a, b) {
        var missing = (values[a] === null) - (values[b] === null);
        return missing || compare(values[a], values[b]) * direction || a - b;
      });
      // The rows move in a body that is out of the page, which costs a
      // fraction of moving them inside it.
      var next = body.cloneNode(false);
      order.forEach(function (i) { next.appendChild(rows[i]); });
      table.replaceChild(next, body);
      body = next;
      heads.forEach(function (cell) { cell.removeAttribute("aria-sort"); });
      th.setAttribute("aria-sort", direction < 0 ? "descending" : "ascending");
      var words = numeric
        ? (direction < 0 ? "highest first" : "lowest first")
        : (direction < 0 ? "Z to A" : "A to Z");
      state.textContent = "Sorted by " + th.dataset.label + ", " + words;
    }

    function filter() {
      var query = input.value.trim().toLowerCase();
      var count = 0;
      texts.forEach(function (text, i) {
        var hide = query !== "" && text.indexOf(query) < 0;
        if (rows[i].hidden !== hide) rows[i].hidden = hide;
        if (!hide) count += 1;
      });
      shown.textContent = query === "" ? "" :
        " · " + count.toLocaleString("en") + " of " +
        list.rows.length.toLocaleString("en") + " shown";
    }

    heads.forEach(function (th) {
      if (!th.dataset.key) return;
      var button = document.createElement("button");
      button.type = "button";
      th.insertBefore(button, th.firstChild);
      button.appendChild(button.nextSibling);
      button.addEventListener("click", function () { sortBy(th); });
    });
    var pending = 0;
    input.addEventListener("input", function () {
      cancelAnimationFrame(pending);
      pending = requestAnimationFrame(filter);
    });
    input.hidden = false;
  }

  Array.prototype.forEach.call(
    document.querySelectorAll("section.table"), setUp);
})();
''';
