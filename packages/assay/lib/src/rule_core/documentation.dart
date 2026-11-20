/// The one base address of the rule documentation pages.
///
/// A placeholder until assay has a repository or a site: the `.invalid` name
/// is reserved and resolves nowhere. This is the only place that holds it.
final Uri ruleDocumentationBase = Uri.parse('https://assay.invalid/rules/');

/// The address of the documentation page of the rule named [ruleName].
Uri ruleDocumentationAddress(String ruleName) =>
    ruleDocumentationBase.resolve(ruleName);
