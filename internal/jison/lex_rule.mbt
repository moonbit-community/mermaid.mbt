// Typed lexer rule representations for jison grammars, replacing runtime
// `@jsregex.Regex` compilation with anchored `@string.Regex`, literal/word
// matchers, and custom `StringView` matchers.

///|
/// How a jison lexer rule matches at the start of the remaining input.
pub(all) enum LexRule {
  /// Exact literal string match at the current position.
  Literal(String)
  /// Case-insensitive ASCII literal match (ECMAScript `/i` without `/u`).
  /// Target must be ASCII; non-ASCII characters are compared verbatim.
  LiteralCI(String)
  /// Exact literal match followed by an ECMAScript `\b` word boundary.
  Word(String)
  /// Case-insensitive ASCII literal match followed by `\b`.
  /// Target must be ASCII; non-ASCII characters are compared verbatim.
  WordCI(String)
  /// Anchored `@string.Regex` (`re"^..."`).
  /// Callers should anchor with `^` so failed attempts short-circuit in O(1);
  /// the lexer also guards with `before().is_empty()`.
  /// Note: `@string.Regex` uses leftmost-first alternation, matches Unicode
  /// scalars for `.` (including `\n`), and does not support JS `\s`/`\w`/`\d`
  /// shorthands — expand those explicitly when translating JS patterns.
  Regex(@string.Regex)
  /// Anchored `@string.Regex` followed by an ECMAScript `\b` check at the end
  /// of the match. Only use when the regex cannot backtrack into a shorter
  /// match that satisfies `\b`.
  RegexWord(@string.Regex)
  /// Custom matcher taking the remaining input `StringView` and returning the
  /// matched length in UTF-16 code units (`0 <= len <= rest.length()`;
  /// `Some(0)` is a valid empty match). Out-of-range lengths abort.
  Matcher((StringView) -> Int32?)
  /// End-of-input zero-width match (`^(?:$)`).
  Eof
  /// Legacy `@jsregex.Regex` rule (TODO: remove once all 19 grammars migrate).
  Legacy(@jsregex.Regex)
}

///|
/// Whether `c` is an ECMAScript `\w` ASCII word code unit (`[0-9A-Za-z_]`).
fn is_word_unit(c : Int32) -> Bool {
  (c >= 'a'.to_int() && c <= 'z'.to_int()) ||
  (c >= 'A'.to_int() && c <= 'Z'.to_int()) ||
  (c >= '0'.to_int() && c <= '9'.to_int()) ||
  c == '_'.to_int()
}

///|
fn to_ascii_lower(c : Int32) -> Int32 {
  if c >= 'A'.to_int() && c <= 'Z'.to_int() {
    c + 32
  } else {
    c
  }
}

///|
/// Case-insensitive ASCII prefix match (ECMAScript `/i` without `/u` on ASCII
/// targets, which never folds non-ASCII characters such as U+212A or U+017F to
/// ASCII).
fn has_prefix_ci(rest : StringView, target : String) -> Bool {
  let len = target.length()
  if rest.length() < len {
    return false
  }
  for i in 0..<len {
    if to_ascii_lower(rest.code_unit_at(i).to_int()) !=
      to_ascii_lower(target.code_unit_at(i).to_int()) {
      return false
    }
  }
  true
}

///|
/// ECMAScript `\b` word boundary at UTF-16 offset `len` within `rest`
/// (treating offset 0 of `rest` as start-of-input, matching `match_prefix`).
fn word_boundary_after(rest : StringView, len : Int32) -> Bool {
  let prev = len > 0 && is_word_unit(rest.code_unit_at(len - 1).to_int())
  let next = len < rest.length() &&
    is_word_unit(rest.code_unit_at(len).to_int())
  prev != next
}

///|
/// Match an anchored `@string.Regex` at offset 0 of `rest`, returning the
/// matched length in UTF-16 code units.
fn match_regex_len(regex : @string.Regex, rest : StringView) -> Int32? {
  match regex.execute(rest) {
    Some(found) if found.before().is_empty() => Some(found.content().length())
    _ => None
  }
}

///|
/// Match `self` only when immediately followed by `lookahead` (positive
/// lookahead `(?=...)`). Only use when `self` cannot backtrack into a shorter
/// match that satisfies `lookahead`, and `lookahead` does not depend on a
/// leading zero-width `\b` against the preceding character. Neither operand
/// may be `Legacy`.
pub fn LexRule::followed_by(self : LexRule, lookahead : LexRule) -> LexRule {
  match (self, lookahead) {
    (Legacy(_), _) | (_, Legacy(_)) =>
      abort("LexRule::followed_by does not support Legacy rules")
    _ =>
      Matcher(rest => {
        guard self.match_view(rest) is Some(len) else { return None }
        if lookahead.match_view(rest.unsafe_view(start=len, end=rest.length()))
          is Some(_) {
          Some(len)
        } else {
          None
        }
      })
  }
}

///|
/// Match `self` only when NOT immediately followed by `lookahead` (negative
/// lookahead `(?!...)`). Only use when `self` cannot backtrack into a shorter
/// match that avoids `lookahead`. Neither operand may be `Legacy`.
pub fn LexRule::not_followed_by(self : LexRule, lookahead : LexRule) -> LexRule {
  match (self, lookahead) {
    (Legacy(_), _) | (_, Legacy(_)) =>
      abort("LexRule::not_followed_by does not support Legacy rules")
    _ =>
      Matcher(rest => {
        guard self.match_view(rest) is Some(len) else { return None }
        if lookahead.match_view(rest.unsafe_view(start=len, end=rest.length()))
          is None {
          Some(len)
        } else {
          None
        }
      })
  }
}

///|
/// Match a non-legacy `LexRule` against `rest`, returning its matched length in
/// UTF-16 code units (guaranteed `0 <= len <= rest.length()`).
fn LexRule::match_view(self : LexRule, rest : StringView) -> Int32? {
  match self {
    Literal(text) =>
      if rest.has_prefix(text) {
        Some(text.length())
      } else {
        None
      }
    LiteralCI(text) =>
      if has_prefix_ci(rest, text) {
        Some(text.length())
      } else {
        None
      }
    Word(text) =>
      if rest.has_prefix(text) && word_boundary_after(rest, text.length()) {
        Some(text.length())
      } else {
        None
      }
    WordCI(text) =>
      if has_prefix_ci(rest, text) && word_boundary_after(rest, text.length()) {
        Some(text.length())
      } else {
        None
      }
    Regex(regex) => match_regex_len(regex, rest)
    RegexWord(regex) =>
      match match_regex_len(regex, rest) {
        Some(len) if word_boundary_after(rest, len) => Some(len)
        _ => None
      }
    Matcher(f) =>
      match f(rest) {
        Some(len) =>
          if len < 0 || len > rest.length() {
            abort(
              "LexRule::Matcher returned out-of-bounds length \{len} for remaining length \{rest.length()}",
            )
          } else {
            Some(len)
          }
        None => None
      }
    Eof => if rest.is_empty() { Some(0) } else { None }
    Legacy(_) => abort("LexRule::match_view called on Legacy rule")
  }
}

///|
/// Match any `LexRule` (including temporary `Legacy` rules) at UTF-16 offset
/// `at` in `input`, returning the matched length in UTF-16 code units.
fn LexRule::match_len(self : LexRule, input : String, at : Int32) -> Int32? {
  match self {
    Legacy(regex) =>
      regex.match_prefix(input, from=at).map(found => found.end - at)
    _ => self.match_view(input.unsafe_view(start=at, end=input.length()))
  }
}
