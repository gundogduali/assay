# Harness test fixture — not the corpus

This directory is a test fixture of the corpus harness. It has the layout of the corpus so that the harness's own tests can run the validator and one measurement over it.

Nothing in it is a corpus sample. The one "sample" was written by hand, with defects put in on purpose, by nobody's coding agent. It must never be copied into `corpus/`, and no table made from it says anything about a rule: `corpus/` holds only what coding agents wrote for a corpus task, unedited.

The tests copy this directory to a temporary place before they measure, so no measurement table is ever written here.
