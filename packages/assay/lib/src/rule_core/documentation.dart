/// The one base address of the rule documentation pages: the rule pages of
/// assay's documentation site, where every rule has a page of its own.
///
/// This is the only place that holds it.
final Uri ruleDocumentationBase = Uri.parse(
  'https://assay-docs.vercel.app/rules/',
);

/// The address of the documentation page of the rule named [ruleName].
Uri ruleDocumentationAddress(String ruleName) =>
    ruleDocumentationBase.resolve(ruleName);
