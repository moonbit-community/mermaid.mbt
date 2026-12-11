///|
/// A small language: `let x = 1`, keywords taking precedence over names
/// unless the name is longer, with `NUMBER` and `NAME` both words.
let tiny : @chevrotain.Grammar = @chevrotain.Grammar::new(
  tokens=[
    @chevrotain.TokenType::new("WORD", Category, matched_by=["NAME", "LET"]),
    @chevrotain.TokenType::new("WS", Regex(re"^[ ]+"), skipped=true),
    @chevrotain.TokenType::new("LET", Literal("let"), longer_alt=["NAME"]),
    @chevrotain.TokenType::new("NAME", Regex(re"^[a-z]+")),
    @chevrotain.TokenType::new("EQ", Literal("=")),
    @chevrotain.TokenType::new("NUMBER", Regex(re"^[0-9]+")),
  ],
  modes={ "main": ["WS", "LET", "NAME", "EQ", "NUMBER"] },
  default_mode="main",
  rules=[
    (
      "start",
      [
        Terminal("LET"),
        Terminal("NAME"),
        Option(0, [["EQ"]], [Terminal("EQ"), NonTerminal("value")]),
      ],
    ),
    (
      "value",
      [
        Alternation(0, [
          ([["NUMBER"]], [Terminal("NUMBER")]),
          ([["NAME"], ["LET"]], [Terminal("WORD")]),
        ]),
      ],
    ),
  ],
)

///|
test "longer alternatives and skipped tokens" {
  let tokens = tiny.tokenize("let letter = 12")
  inspect(
    tokens.map(token => "\{token.name}:\{token.image}@\{token.start}").join(" "),
    content="LET:let@0 NAME:letter@4 EQ:=@11 NUMBER:12@13",
  )
}

///|
test "tokens are filed under the type asked for" {
  let tree = tiny.parse(tiny.tokenize("let x = let"))
  let value = tree.nodes("value")[0]
  inspect(
    value.tokens("WORD").map(token => token.image).join(","),
    content="let",
  )
  inspect(tree.all_tokens().length(), content="4")
}

///|
test "left-over input and gates are errors" {
  let failed = (text : String, gate : (String, @chevrotain.Parser) -> Bool) => {
    try {
      tiny.parse(tiny.tokenize(text), gate~) |> ignore
      false
    } catch {
      _ => true
    }
  }
  inspect(failed("let x 1", (_, _) => true), content="true")
  inspect(failed("let x = 1", (_, _) => true), content="false")
  inspect(
    failed("let x = 1", (key, _) => key != "start:Option0"),
    content="true",
  )
}

///|
test "Literal, Matcher lookahead, and unanchored Regex only match at current offset" {
  let decl_re : @string.Regex = re"^json[\t ]+[0-9A-Za-z_]+[\t ]*@[\t ]*"
  let g = @chevrotain.Grammar::new(
    tokens=[
      @chevrotain.TokenType::new("WS", Regex(re"^[ ]+"), skipped=true),
      @chevrotain.TokenType::new(
        "JSON_START",
        Matcher(rest => {
          guard decl_re.execute(rest) is Some(m) else { return None }
          if m.after().has_prefix("{") {
            Some(m.content().length())
          } else {
            None
          }
        }),
      ),
      @chevrotain.TokenType::new("UNANCHORED", Regex(re"bar")),
      @chevrotain.TokenType::new("LBRACE", Literal("{")),
      @chevrotain.TokenType::new("RBRACE", Literal("}")),
      @chevrotain.TokenType::new("WORD", Regex(re"^[a-z@]+")),
    ],
    modes={
      "main": ["WS", "JSON_START", "UNANCHORED", "LBRACE", "RBRACE", "WORD"],
    },
    default_mode="main",
    rules=[("start", [])],
  )
  // Lookahead matcher succeeds before `{` and falls through otherwise.
  let t1 = g.tokenize("json cfg @ {}")
  inspect(
    t1.map(t => "\{t.name}:\{t.image}").join("|"),
    content="JSON_START:json cfg @ |LBRACE:{|RBRACE:}",
  )
  let t2 = g.tokenize("json cfg @ bar")
  inspect(
    t2.map(t => "\{t.name}:\{t.image}").join("|"),
    content="WORD:json|WORD:cfg|WORD:@|UNANCHORED:bar",
  )
}
