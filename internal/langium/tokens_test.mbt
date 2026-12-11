///|
test "the first token type that matches wins, unless a longer alternative does" {
  let types = [
    @langium.keyword_token("axis", longer_alt=["ID"]),
    @langium.keyword_token(","),
    @langium.terminal_token("NUMBER", "[0-9]+"),
    @langium.terminal_token("ID", "\\w+"),
    @langium.terminal_token("WS", "\\s+", hidden=true),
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
fn gen_tokens(
  parts : Array[String],
  max_len : Int32,
) -> @quickcheck.Generator[String] {
  @quickcheck.int_range(0, max_len, inclusive=true).flat_map(n => {
    @quickcheck.elements(parts).array_with_size(n).map(xs => xs.join(""))
  })
}

///|
fn tokenize_all(
  token_type : @langium.TokenType,
  input : String,
) -> Array[(String, String)] raise @langium.ParseError {
  // Catch-all 1-scalar fallback guaranteed to match any Unicode character
  // (including newlines and surrogate pairs), so tokenize never silently fails.
  let visible : @langium.TokenType = { ..token_type, hidden: false, }
  let fallback = @langium.matcher_token("OTHER", rest => {
    match rest {
      [c, ..] => Some(c.utf16_len())
      _ => None
    }
  })
  @langium.tokenize(input, [visible, fallback]).map(tok => (tok.kind, tok.text))
}

///|
test "quickcheck differential: shared langium token helpers match JS regexes" {
  let pairs : Array[
    (
      String,
      @langium.TokenType,
      @langium.TokenType,
      Array[String],
      Array[String],
    ),
  ] = [
    (
      "diagram_keyword",
      @langium.diagram_keyword_token("radar-beta"),
      @langium.terminal_token("radar-beta", "radar-beta(?:(?=%%)|(?!\\S))"),
      [
        "radar-beta", "%%", "%", " ", "\t", "\n", "\r", "\u{a0}", "\u{1680}", "\u{2000}",
        "\u{200a}", "\u{3000}", "\u{feff}", "\u{85}", "\u{180e}", "x", "",
      ],
      [
        "radar-beta", "radar-beta%%", "radar-beta%x", "radar-beta\u{1680}x", "radar-beta\u{180e}",
        "radar-beta\u{85}", "x radar-beta ",
      ],
    ),
    (
      "title_ws",
      @langium.title_token(),
      @langium.terminal_token(
        "TITLE", "[\\t ]*title(?:[\\t ][^\\n\\r]*?(?=%%)|[\\t ][^\\n\\r]*|)",
      ),
      [" ", "\t", "title", "hello", "%%", "%", "\n", "\r", "x", ""],
      ["title", "title %%", "title%%", "  title a %% b\nc", "x title y"],
    ),
    (
      "title_no_ws",
      @langium.title_token(leading_ws=false),
      @langium.terminal_token(
        "TITLE", "title(?:[\\t ][^\\n\\r]*?(?=%%)|[\\t ][^\\n\\r]*|)",
      ),
      [" ", "\t", "title", "hello", "%%", "%", "\n", "\r", "x", ""],
      ["title", "  title x", "title %%", "title%%", "title a %% b"],
    ),
    (
      "acc_title_ws",
      @langium.acc_title_token(),
      @langium.terminal_token(
        "ACC_TITLE", "[\\t ]*accTitle[\\t ]*:(?:[^\\n\\r]*?(?=%%)|[^\\n\\r]*)",
      ),
      [" ", "\t", "accTitle", ":", "foo", "%%", "%", "\n", "\r", ""],
      ["  accTitle : hi %% c", "accTitle:foo", "accTitle\n:foo"],
    ),
    (
      "acc_title_no_ws",
      @langium.acc_title_token(leading_ws=false),
      @langium.terminal_token(
        "ACC_TITLE", "accTitle[\\t ]*:(?:[^\\n\\r]*?(?=%%)|[^\\n\\r]*)",
      ),
      [" ", "\t", "accTitle", ":", "foo", "%%", "%", "\n", "\r", ""],
      ["accTitle : hi %% c", "  accTitle:foo"],
    ),
    (
      "acc_descr_ws",
      @langium.acc_descr_token(),
      @langium.terminal_token(
        "ACC_DESCR", "[\\t ]*accDescr(?:[\\t ]*:([^\\n\\r]*?(?=%%)|[^\\n\\r]*)|\\s*{([^}]*)})",
      ),
      [
        " ", "\t", "accDescr", ":", "{", "}", "abc", "%%", "%", "\n", "\r", "\u{a0}",
        "\u{2028}", "\u{feff}", "\u{180e}", "",
      ],
      [
        "accDescr: a %% b", "accDescr \n{line1\nline2}", "accDescr\u{a0}{x}", "accDescr\u{180e}{x}",
        "  accDescr : {not block}",
      ],
    ),
    (
      "acc_descr_no_ws",
      @langium.acc_descr_token(leading_ws=false),
      @langium.terminal_token(
        "ACC_DESCR", "accDescr(?:[\\t ]*:([^\\n\\r]*?(?=%%)|[^\\n\\r]*)|\\s*{([^}]*)})",
      ),
      [
        " ", "\t", "accDescr", ":", "{", "}", "abc", "%%", "%", "\n", "\r", "\u{a0}",
        "",
      ],
      ["accDescr: a %% b", "  accDescr: a", "accDescr\n{ok}"],
    ),
    (
      "yaml",
      @langium.yaml_token(),
      @langium.terminal_token(
        "YAML",
        "---[\\t ]*\\r?\\n(?:[\\S\\s]*?\\r?\\n)?---(?:\\r?\\n|(?!\\S))",
        hidden=true,
      ),
      ["---", " ", "\t", "\n", "\r\n", "\r", "foo", "\u{a0}", "a: 1", ""],
      [
        "---\n---\n", "---\n---\n---\n", "---\n---\n---", "---\n---foo\n---\n", "---\r\na: 1\r\n---\r\nx",
        "x---\n---\n",
      ],
    ),
    (
      "directive",
      @langium.directive_token(),
      @langium.terminal_token(
        "DIRECTIVE",
        "[\\t ]*%%{[\\S\\s]*?}%%(?:\\r?\\n|(?!\\S))",
        hidden=true,
      ),
      [" ", "\t", "%%{", "}%%", "}", "%", "x", "\n", "\r\n", "\r", "\u{a0}", ""],
      ["%%{ a }%%x }%%\n", "  %%{ a\nb }%% ", "%%{}%%", "%%{ a }%%foo"],
    ),
    (
      "single_line_comment",
      @langium.single_line_comment_token(),
      @langium.terminal_token(
        "SINGLE_LINE_COMMENT",
        "[\\t ]*%%[^\\n\\r]*",
        hidden=true,
      ),
      [" ", "\t", "%%", "%", "abc", "\n", "\r", "\u{2028}", ""],
      ["  %% comment\nnext", "x%%c"],
    ),
    (
      "quoted_string",
      @langium.quoted_string_token(),
      @langium.terminal_token(
        "STRING", "\"([^\"\\\\]|\\\\.)*\"|'([^'\\\\]|\\\\.)*'",
      ),
      [
        "\"", "'", "\\", "u", "2", "0", "8", "a", "\n", "\r", "\u{2028}", "\u{2029}",
        "😀", "",
      ],
      [
        "\"\\u2028\"", "\"\\2\"", "\"a\\\nb\"", "\"a\nb\"", "'a\\\u{2028}b'", "'a\u{2028}b'",
      ],
    ),
  ]
  for i, pair in pairs {
    let (name, fast_tok, js_tok, vocab, fixed_cases) = pair
    for s in fixed_cases {
      let got = tokenize_all(fast_tok, s)
      let want = tokenize_all(js_tok, s)
      assert_eq(got, want, msg="\{name} fixed case: \{s.escape()}")
    }
    for
      s in gen_tokens(vocab, 10).samples(
        count=300,
        size=14,
        seed=(300 + i).to_uint64(),
      ) {
      let got = tokenize_all(fast_tok, s)
      let want = tokenize_all(js_tok, s)
      assert_eq(got, want, msg="\{name} qc case: \{s.escape()}")
    }
  }
}
