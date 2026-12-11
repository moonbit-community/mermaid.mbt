///|
/// Cross-target E2E regression tests (run on `wasm-gc`, `native`, AND `js`).
///
/// `tests/` runs the 2,536 byte-for-byte fixtures on `native` only (via `@fs`).
/// These tests exercise every diagram family migrated off `internal/jsregex`
/// across all three targets, asserting concrete outputs for `<br>` splitting,
/// HTML entity encoding/sanitization, URL blocking, multiline `accDescr`,
/// JS whitespace handling, gantt date/tick/tag parsing, and KaTeX refusal.

///|
test "cross-target e2e: gantt, treeview, sequence, cynefin edge cases" {
  let gantt_svg = @mermaid.render(
    (
      #|gantt
      #|    dateFormat YYYY-MM-DD
      #|    todayMarker off
      #|    excludes weekends, 2024-01-08
      #|    tickInterval 1day
      #|    title A < B & C &copy;
      #|    accTitle:  Gantt   Title
      #|    accDescr {
      #|        Line one
      #|          Line two
      #|    }
      #|    section One<BR/>Two
      #|    First :done, crit, a, 2024-01-05, 3d
      #|    Second :active, after a, 12h
      #|    Third :milestone, m, after a, 0d
      #|
    ),
    now=1700000000000.0,
  )
  assert_true(gantt_svg.has_prefix("<svg"))
  assert_true(gantt_svg.contains(">Gantt   Title</title>"))
  assert_true(gantt_svg.contains(">Line one\nLine two</desc>"))
  // `<BR/>` in section name must split into separate `<tspan>`s, not stay literal.
  assert_false(gantt_svg.contains("<BR"))
  assert_true(gantt_svg.contains(">One</tspan>"))
  assert_true(gantt_svg.contains(">Two</tspan>"))
  // `&copy;` in title is resolved by sanitize_text, not left raw.
  assert_true(gantt_svg.contains("©"))
  assert_false(gantt_svg.contains("&copy;"))

  let treeview_box = @mermaid.render(
    (
      #|treeView-beta
      #|  accTitle:  Tree   Title
      #|  accDescr:  Single   line
      #|├── src/
      #|│   ├── index.ts   ## entry
      #|│
      #|│   └── utils.ts
      #|┗━━ docs/
      #|    ┗━━ guide.md
      #|
    ),
  )
  assert_true(treeview_box.has_prefix("<svg"))
  assert_true(treeview_box.contains(">Tree Title</title>"))
  assert_true(treeview_box.contains(">Single line</desc>"))
  assert_true(treeview_box.contains("index.ts"))
  assert_true(treeview_box.contains("guide.md"))
  assert_false(treeview_box.contains("## entry"))

  let treeview_gm = @mermaid.render(
    "treeView-beta\n  accDescr {\r\n\r\n  first  line  \r\n\r\n  second\t\tline  \u{2028}  third  \n  }\n    root/\n",
  )
  assert_true(treeview_gm.has_prefix("<svg"))
  assert_true(treeview_gm.contains("first line"))
  assert_true(treeview_gm.contains("second line\u{2028}third"))

  let sequence_svg = @mermaid.render(
    (
      #|sequenceDiagram
      #|    accTitle:  Seq   Title
      #|    accDescr {
      #|        First
      #|          Second
      #|    }
      #|    box rgb(33,66,99) Group One
      #|    participant Alice
      #|    participant Bob
      #|    end
      #|    Alice->>Bob: a < 1 & b </br > c > 2
      #|
    ),
  )
  assert_true(sequence_svg.has_prefix("<svg"))
  assert_true(sequence_svg.contains(">Seq   Title</title>"))
  assert_true(sequence_svg.contains(">First\nSecond</desc>"))
  assert_true(sequence_svg.contains("Group One"))
  assert_true(sequence_svg.contains("a &lt; 1 &amp; b"))
  assert_true(sequence_svg.contains("c &gt; 2"))
  assert_false(sequence_svg.contains("</br"))

  // KaTeX single-line must raise the specific unsupported KaTeX error.
  let katex_err = try {
    @mermaid.render("sequenceDiagram\n    Alice->>Bob: $$x+y$$\n") |> ignore
    ""
  } catch {
    err => "\{err}"
  }
  assert_true(katex_err.contains("KaTeX"))

  let cynefin_svg = @mermaid.render(
    "cynefin-beta:\n  title  Cynefin   Title\n  accDescr {\r\n\r\n  alpha  \r\n\r\n  beta  \n  }\n  complex \"item\"\n  complex --> clear : \"move\"\n",
  )
  assert_true(cynefin_svg.has_prefix("<svg"))
  assert_true(cynefin_svg.contains("Cynefin Title"))
  assert_true(cynefin_svg.contains(">alpha\nbeta</desc>"))
}

///|
test "cross-target e2e: entities, links, line breaks, and acc whitespace" {
  // Flowchart: entity `#123;` -> `{`, `style` trailing `;` stripped so `#f9f`
  // is not turned into an entity, safe click keeps xlink:href, dangerous click
  // marks node clickable but omits/blocks `javascript:`.
  let flow_svg = @mermaid.render(
    (
      #|flowchart LR
      #|    A["Line 1<BR />Line 2 #123;"] --> B
      #|    style A fill:#f9f;
      #|    click A "https://example.com"
      #|    click B "javascript:alert(1)"
      #|
    ),
  )
  assert_true(flow_svg.has_prefix("<svg"))
  assert_true(flow_svg.contains("Line 2 {"))
  assert_true(flow_svg.contains("fill:#f9f"))
  assert_true(flow_svg.contains("xlink:href=\"https://example.com/\""))
  assert_true(
    flow_svg.contains(
      "class=\"node default clickable\" id=\"mermaid-svg-flowchart-B-1\"",
    ),
  )
  assert_false(flow_svg.contains("javascript:alert"))

  // U+2028 multiline scripting URL in click directive is also blocked.
  let flow_u2028 = @mermaid.render(
    "flowchart LR\n    A --> B\n    click A \"foo\u{2028}javascript:alert(1)\"\n    click B \"java&NewLine;script&COLON;alert(1)\"\n",
  )
  assert_true(
    flow_u2028.contains(
      "class=\"node default clickable\" id=\"mermaid-svg-flowchart-A-0\"",
    ),
  )
  assert_true(
    flow_u2028.contains(
      "class=\"node default clickable\" id=\"mermaid-svg-flowchart-B-1\"",
    ),
  )
  assert_false(flow_u2028.contains("javascript:alert"))
  assert_false(flow_u2028.contains("java&NewLine;script"))

  // Remaining migrated diagram families: verify rendering & `<br>` / acc handling.
  let diagrams : Array[(String, Array[String], Array[String])] = [
    (
      (
        #|classDiagram
        #|    class Animal {
        #|        +String name
        #|        +eat()
        #|    }
        #|
      ),
      ["Animal", "+String name"],
      [],
    ),
    (
      (
        #|C4Context
        #|    Person(u, "User", "Line1<br/>Line2")
        #|
      ),
      ["User", "Line1", "Line2"],
      ["<br/>", "&lt;br"],
    ),
    (
      (
        #|block-beta
        #|    a["One<br>Two"] --> b["Three"]
        #|
      ),
      ["One", "Two", "Three"],
      ["&lt;br"],
    ),
    (
      (
        #|stateDiagram-v2
        #|    [*] --> Active
        #|    Active : line1<br/>line2
        #|
      ),
      ["Active", "line1", "line2"],
      ["&lt;br"],
    ),
    (
      (
        #|erDiagram
        #|    accTitle:  ER   Title
        #|    accDescr {
        #|        One
        #|          Two
        #|    }
        #|    CUSTOMER ||--o{ ORDER : places
        #|
      ),
      [">ER   Title</title>", ">One\nTwo</desc>"],
      [],
    ),
    (
      (
        #|requirementDiagram
        #|    accTitle:  Req   Title
        #|    requirement test_req {
        #|        id: 1
        #|        text: some text
        #|        risk: high
        #|        verifymethod: test
        #|    }
        #|
      ),
      [">Req   Title</title>", "test_req"],
      [],
    ),
    (
      (
        #|journey
        #|    title My Day
        #|    section Morning
        #|      Make tea<br/>fast: 5: Me
        #|
      ),
      ["My Day", "Make tea", "fast"],
      ["<br/>"],
    ),
    (
      (
        #|timeline
        #|    title History
        #|    2024 : Event<br/>One
        #|
      ),
      ["History", "Event", "One"],
      ["<br/>"],
    ),
    (
      (
        #|quadrantChart
        #|    title Reach and engagement
        #|    x-axis Low Reach --> High Reach
        #|    y-axis Low Engagement --> High Engagement
        #|    Campaign A: [0.3, 0.6]
        #|
      ),
      ["Campaign A", "Reach and engagement"],
      [],
    ),
    (
      (
        #|kanban
        #|    Todo
        #|      id1[Task One]
        #|
      ),
      ["Todo", "Task One"],
      [],
    ),
    (
      (
        #|treemap-beta
        #|    "Root"
        #|        "Leaf": 10
        #|
      ),
      ["Root", "Leaf"],
      [],
    ),
    (
      (
        #|railroad-abnf-beta
        #|a = b ;
        #|
      ),
      ["<svg", "a"],
      [],
    ),
  ]
  for item in diagrams {
    let (source, must_have, must_not_have) = item
    let svg = @mermaid.render(source)
    assert_true(svg.has_prefix("<svg"))
    for needle in must_have {
      assert_true(svg.contains(needle))
    }
    for forbidden in must_not_have {
      assert_false(svg.contains(forbidden))
    }
  }
}
