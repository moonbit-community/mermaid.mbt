///|
test "the first token type that matches wins, unless a longer alternative does" {
  let types = [
    @langium.keyword_token("axis", longer_alt=["ID"]),
    @langium.keyword_token(","),
    @langium.regex_token("NUMBER", re"^[0-9]+"),
    @langium.regex_token("ID", re"^[0-9A-Za-z_]+"),
    @langium.regex_token("WS", re"^[ \t\n\r]+", hidden=true),
  ]
  let kinds = (input : String) => {
    @langium.tokenize(input, types).map(token => "\{token.kind}:\{token.text}")
  }
  json_inspect(kinds("axis a, axisb"), content=[
    "axis:axis", "ID:a", ",:,", "ID:axisb",
  ])
  // `1a` is a number and an identifier: NUMBER comes first.
  json_inspect(kinds("1a"), content=["NUMBER:1", "ID:a"])
  let message = try {
    kinds("a ? b") |> ignore
    ""
  } catch {
    @langium.ParseError(message~, ..) => message
  }
  inspect(
    message,
    content=(
      #|unexpected character: ->?<- at offset: 2
    ),
  )
}

///|
fn tokenize_all(
  token_type : @langium.TokenType,
  input : String,
) -> Array[String] raise @langium.ParseError {
  let visible : @langium.TokenType = { ..token_type, hidden: false, }
  let fallback = @langium.matcher_token("OTHER", rest => {
    match rest {
      [c, ..] => Some(c.utf16_len())
      _ => None
    }
  })
  @langium.tokenize(input, [visible, fallback]).map(tok => {
    "\{tok.kind}:\{tok.text}"
  })
}

///|
test "shared langium token helpers handle YAML, directive, title, acc, comment, and string edge cases" {
  // diagram_keyword_token: JS \s, %%, EOF, mid-stream match, and non-JS-ws (\u0085, \u180e).
  let kw = @langium.diagram_keyword_token("radar-beta")
  json_inspect(tokenize_all(kw, "radar-beta"), content=["radar-beta:radar-beta"])
  json_inspect(tokenize_all(kw, "radar-beta%%"), content=[
    "radar-beta:radar-beta", "OTHER:%", "OTHER:%",
  ])
  json_inspect(tokenize_all(kw, "radar-beta\u{1680}x"), content=[
    "radar-beta:radar-beta", "OTHER:\u{1680}", "OTHER:x",
  ])
  json_inspect(tokenize_all(kw, "x radar-beta "), content=[
    "OTHER:x", "OTHER: ", "radar-beta:radar-beta", "OTHER: ",
  ])
  json_inspect(tokenize_all(kw, "radar-beta%x"), content=[
    "OTHER:r", "OTHER:a", "OTHER:d", "OTHER:a", "OTHER:r", "OTHER:-", "OTHER:b",
    "OTHER:e", "OTHER:t", "OTHER:a", "OTHER:%", "OTHER:x",
  ])
  assert_eq(tokenize_all(kw, "radar-beta\u{85}")[0], "OTHER:r")
  assert_eq(tokenize_all(kw, "radar-beta\u{180e}")[0], "OTHER:r")
  assert_eq(tokenize_all(kw, "radar-beta\u{feff}x")[0], "radar-beta:radar-beta")
  assert_eq(tokenize_all(kw, "radar-beta\u{3000}x")[0], "radar-beta:radar-beta")

  // yaml_token: greedy-optional outer `(?:...)?` order, CRLF, and mid-stream match.
  let yaml = @langium.yaml_token()
  json_inspect(tokenize_all(yaml, "---\n---\n"), content=["YAML:---\n---\n"])
  json_inspect(tokenize_all(yaml, "---\n---\n---\n"), content=[
    "YAML:---\n---\n---\n",
  ])
  json_inspect(tokenize_all(yaml, "---\n---\n---"), content=[
    "YAML:---\n---\n---",
  ])
  json_inspect(tokenize_all(yaml, "---\n---foo\n---\n"), content=[
    "YAML:---\n---foo\n---\n",
  ])
  json_inspect(tokenize_all(yaml, "---\r\na: 1\r\n---\r\nx"), content=[
    "YAML:---\r\na: 1\r\n---\r\n", "OTHER:x",
  ])
  json_inspect(tokenize_all(yaml, "x---\n---\n"), content=[
    "OTHER:x", "YAML:---\n---\n",
  ])
  // Lone `\r` does not match `\r?\n` in YAML.
  assert_eq(tokenize_all(yaml, "---\r---\n")[0], "OTHER:-")

  // directive_token: skips closing `}%%` followed by non-whitespace, multi-line, trailing ws.
  let dir = @langium.directive_token()
  json_inspect(tokenize_all(dir, "%%{ a }%%x }%%\n"), content=[
    "DIRECTIVE:%%{ a }%%x }%%\n",
  ])
  json_inspect(tokenize_all(dir, "  %%{ a\nb }%% "), content=[
    "DIRECTIVE:  %%{ a\nb }%%", "OTHER: ",
  ])
  assert_eq(tokenize_all(dir, "%%{ a }%%foo")[0], "OTHER:%")
  json_inspect(tokenize_all(dir, "%%{}%%"), content=["DIRECTIVE:%%{}%%"])

  // single_line_comment_token: leading ws, stops at newline, mid-stream match.
  let comment = @langium.single_line_comment_token()
  json_inspect(tokenize_all(comment, "  %% comment\nnext"), content=[
    "SINGLE_LINE_COMMENT:  %% comment", "OTHER:\n", "OTHER:n", "OTHER:e", "OTHER:x",
    "OTHER:t",
  ])
  json_inspect(tokenize_all(comment, "x%%c"), content=[
    "OTHER:x", "SINGLE_LINE_COMMENT:%%c",
  ])
  json_inspect(
    tokenize_all(comment, "%%c\rnext")[0],
    content="SINGLE_LINE_COMMENT:%%c",
  )

  // title_token with and without leading_ws, plus mid-stream match.
  let title = @langium.title_token()
  json_inspect(tokenize_all(title, "  title a %% b\nc"), content=[
    "TITLE:  title a ", "OTHER:%", "OTHER:%", "OTHER: ", "OTHER:b", "OTHER:\n", "OTHER:c",
  ])
  json_inspect(tokenize_all(title, "title%%"), content=[
    "TITLE:title", "OTHER:%", "OTHER:%",
  ])
  json_inspect(tokenize_all(title, "title %%"), content=[
    "TITLE:title ", "OTHER:%", "OTHER:%",
  ])
  json_inspect(tokenize_all(title, "title"), content=["TITLE:title"])
  json_inspect(tokenize_all(title, "x title y"), content=[
    "OTHER:x", "TITLE: title y",
  ])
  let title_no_ws = @langium.title_token(leading_ws=false)
  json_inspect(tokenize_all(title_no_ws, "  title a"), content=[
    "OTHER: ", "OTHER: ", "TITLE:title a",
  ])
  json_inspect(tokenize_all(title_no_ws, "title a %% b"), content=[
    "TITLE:title a ", "OTHER:%", "OTHER:%", "OTHER: ", "OTHER:b",
  ])
  json_inspect(tokenize_all(title_no_ws, "title %%"), content=[
    "TITLE:title ", "OTHER:%", "OTHER:%",
  ])
  json_inspect(tokenize_all(title_no_ws, "title%%"), content=[
    "TITLE:title", "OTHER:%", "OTHER:%",
  ])

  // acc_title_token with and without leading_ws, plus newline before `:`.
  let acc_title = @langium.acc_title_token()
  json_inspect(tokenize_all(acc_title, "  accTitle : hi %% c"), content=[
    "ACC_TITLE:  accTitle : hi ", "OTHER:%", "OTHER:%", "OTHER: ", "OTHER:c",
  ])
  json_inspect(tokenize_all(acc_title, "accTitle:foo"), content=[
    "ACC_TITLE:accTitle:foo",
  ])
  // `accTitle\n:foo` does not match because only `[\t ]*` is allowed before `:`.
  assert_eq(tokenize_all(acc_title, "accTitle\n:foo")[0], "OTHER:a")
  let acc_title_no_ws = @langium.acc_title_token(leading_ws=false)
  json_inspect(tokenize_all(acc_title_no_ws, "  accTitle: hi"), content=[
    "OTHER: ", "OTHER: ", "ACC_TITLE:accTitle: hi",
  ])
  json_inspect(tokenize_all(acc_title_no_ws, "accTitle : hi %% c"), content=[
    "ACC_TITLE:accTitle : hi ", "OTHER:%", "OTHER:%", "OTHER: ", "OTHER:c",
  ])

  // acc_descr_token with and without leading_ws, unicode ws, colon vs block.
  let acc_descr = @langium.acc_descr_token()
  json_inspect(tokenize_all(acc_descr, "accDescr \n{line1\nline2}"), content=[
    "ACC_DESCR:accDescr \n{line1\nline2}",
  ])
  json_inspect(tokenize_all(acc_descr, "accDescr\u{a0}{x}"), content=[
    "ACC_DESCR:accDescr\u{a0}{x}",
  ])
  json_inspect(tokenize_all(acc_descr, "  accDescr : {not block}"), content=[
    "ACC_DESCR:  accDescr : {not block}",
  ])
  json_inspect(tokenize_all(acc_descr, "accDescr: a %% b"), content=[
    "ACC_DESCR:accDescr: a ", "OTHER:%", "OTHER:%", "OTHER: ", "OTHER:b",
  ])
  assert_eq(tokenize_all(acc_descr, "accDescr\u{180e}{x}")[0], "OTHER:a")
  let acc_descr_no_ws = @langium.acc_descr_token(leading_ws=false)
  json_inspect(tokenize_all(acc_descr_no_ws, "  accDescr: hi"), content=[
    "OTHER: ", "OTHER: ", "ACC_DESCR:accDescr: hi",
  ])
  json_inspect(tokenize_all(acc_descr_no_ws, "accDescr {hi\nthere}"), content=[
    "ACC_DESCR:accDescr {hi\nthere}",
  ])
  json_inspect(tokenize_all(acc_descr_no_ws, "accDescr\n{ok}"), content=[
    "ACC_DESCR:accDescr\n{ok}",
  ])
  json_inspect(tokenize_all(acc_descr_no_ws, "accDescr: a %% b"), content=[
    "ACC_DESCR:accDescr: a ", "OTHER:%", "OTHER:%", "OTHER: ", "OTHER:b",
  ])

  // quoted_string_token: escapes reject line terminators; literal newlines allowed.
  let q = @langium.quoted_string_token()
  json_inspect(tokenize_all(q, "\"\\u2028\""), content=["STRING:\"\\u2028\""])
  json_inspect(tokenize_all(q, "\"\\2\""), content=["STRING:\"\\2\""])
  json_inspect(tokenize_all(q, "\"a\nb\""), content=["STRING:\"a\nb\""])
  assert_eq(tokenize_all(q, "\"a\\\nb\"")[0], "OTHER:\"")
  assert_eq(tokenize_all(q, "'a\\\u{2028}b'")[0], "OTHER:'")
  json_inspect(tokenize_all(q, "'a\u{2028}b'"), content=["STRING:'a\u{2028}b'"])
}
