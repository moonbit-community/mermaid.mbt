///|
/// mermaid's `getEffectiveHtmlLabels`: the root `htmlLabels`, else the
/// deprecated flowchart one, else HTML.
pub fn effective_html_labels(config : @config.Config) -> Bool {
  match config.get("htmlLabels") {
    Null =>
      match config.get("flowchart.htmlLabels") {
        Null => true
        value => @config.evaluate(value)
      }
    value => @config.evaluate(value)
  }
}

///|
/// mermaid's `sanitizeText(text, config)`: DOMPurify as mermaid configures
/// it (`@dom.sanitize_label_text`). A `dompurifyConfig` of the site's
/// own is not modelled: text it would parse raises `Unmodelled`.
pub fn sanitize_text(
  text : String,
  config : @config.Config,
) -> String raise @dom.SanitizeError {
  let security_level = config.text("securityLevel")
  let html_labels = effective_html_labels(config)
  guard config.get("dompurifyConfig") is Null else {
    if text == "" {
      return text
    }
    let more = @dom.sanitize_more(text, security_level~, html_labels~)
    if more.contains("<") || !(config.get("dompurifyConfig") is Object(_)) {
      raise @dom.Unmodelled("text sanitized with a dompurifyConfig: \{text}")
    }
    for
      key in [
        "SAFE_FOR_TEMPLATES", "WHOLE_DOCUMENT", "RETURN_DOM", "RETURN_DOM_FRAGMENT",
      ] {
      if config.flag("dompurifyConfig.\{key}") {
        raise @dom.Unmodelled("text sanitized with a dompurifyConfig: \{text}")
      }
    }
    return more
  }
  @dom.sanitize_label_text(text, security_level~, html_labels~)
}
